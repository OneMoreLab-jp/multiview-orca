import AppKit
import ApplicationServices

/// 本物の画面とウィンドウの読み書き。AX（アクセシビリティ）・CGWindowList・NSScreen を使う。
/// 画面の一覧は作るときに控える。`NSScreen` はメインスレッドで読むので、`init()` はメインスレッドで呼び、
/// ほかの操作は背中のキューで呼んでよい。
/// 自動テストはしない（手順の中身は `Open49`・`Placer` 側でテストしている）。
/// `place` はウィンドウごとに別のスレッドから `Placer` を回すので、handle の表は鍵をかけて触る。
/// `@unchecked Sendable` は、書き換わる状態(`seen`・`placingPID`)をすべて `lock` の内側で触るため。
public final class AXWindowDriver: WindowDriving, WindowGeometryIO, @unchecked Sendable {
    /// Orca の bundle id
    static let orcaBundleId = "com.stablyai.orca"
    /// 全画面かどうかの AX 属性（定数が用意されていない）
    static let fullScreenAttribute = "AXFullScreen"

    private let lock = NSLock()
    /// これまでに見た AX ウィンドウ。添字が `WindowHandle.id`。
    /// 消さずに増えるだけで、探すのは先頭から順に。
    /// そのためアプリは Shift 3回のたびに新しい `AXWindowDriver` を作り、使い回さない
    /// （使い回すと表が増え続け、探すのも遅くなる）
    private var seen: [AXUIElement] = []
    /// `place` の始めに1回だけ引いた Orca の pid。`drawnFrames` を 0.02 秒ごとに読むたびに引き直さないため
    private var placingPID: pid_t?

    /// 作ったときの画面(AX の座標)
    private let screenSnapshot: [ScreenInfo]

    public init() {
        screenSnapshot = Self.readScreens()
    }

    // MARK: WindowDriving

    public func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public func screens() -> [ScreenInfo] {
        screenSnapshot
    }

    private static func readScreens() -> [ScreenInfo] {
        let all = NSScreen.screens
        guard let primary = all.first else { return [] }
        let height = primary.frame.height
        return all.map {
            ScreenInfo(frame: AXCoordinates.fromAppKit($0.frame, primaryScreenHeight: height),
                       visibleFrame: AXCoordinates.fromAppKit($0.visibleFrame, primaryScreenHeight: height))
        }
    }

    public func orcaWindows() -> [AXWindowInfo]? {
        guard let app = Self.orcaApp() else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value)
        if error == .noValue { return [] }
        guard error == .success, let elements = value as? [AXUIElement] else { return nil }
        // 枠が読めないもの（閉じかけ・開きかけ）は一覧に入れない
        return elements.compactMap { element in
            guard let frame = Self.readFrame(element) else { return nil }
            return AXWindowInfo(handle: handle(for: element),
                                title: Self.string(element, kAXTitleAttribute) ?? "",
                                frame: frame,
                                isMinimized: Self.bool(element, kAXMinimizedAttribute),
                                isFullScreen: Self.bool(element, Self.fullScreenAttribute))
        }
    }

    public func focusedOrcaWindowFrame() -> CGRect? {
        guard let app = Self.orcaApp() else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let window = value, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        // 型は上で確かめた
        return Self.readFrame(window as! AXUIElement)
    }

    public func pressClose(_ handle: WindowHandle) -> Bool {
        guard let window = element(for: handle) else { return false }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &value) == .success,
              let button = value, CFGetTypeID(button) == AXUIElementGetTypeID() else { return false }
        // 型は上で確かめた
        return AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) == .success
    }

    public func unminimize(_ handle: WindowHandle) {
        guard let window = element(for: handle) else { return }
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
    }

    public func place(_ targets: [WindowHandle: CGRect]) -> Set<WindowHandle> {
        setPlacingPID(Self.orcaApp()?.processIdentifier)
        defer { setPlacingPID(nil) }
        // 動かさない Orca のウィンドウ（見分けられないもの・メインウィンドウなど）の枠。
        // 最後の確かめ直しで、目標と同じ位置にあっても自分の枠と取り違えないよう外す
        let others = (orcaWindows() ?? [])
            .filter { targets[$0.handle] == nil && !$0.isMinimized }
            .map(\.frame)
        let jobs = Array(targets)
        let placer = Placer(io: self, sleep: { Thread.sleep(forTimeInterval: $0) })
        let resultLock = NSLock()
        var arrived: Set<WindowHandle> = []
        // ウィンドウごとに同時に動かす（1枚あたり最大で数秒待つため、順番に回すと遅い）
        DispatchQueue.concurrentPerform(iterations: jobs.count) { index in
            let (handle, target) = jobs[index]
            guard placer.place(handle, to: target) else { return }
            resultLock.lock()
            arrived.insert(handle)
            resultLock.unlock()
        }
        // Placer の確認はどのウィンドウの枠でも通るので、全部が動き終えてから読み直して確かめ直す
        // （アニメーションの途中を読むことがあるので、そろうまで Placer と同じ長さだけ読み直す）
        return ArrivalCheck.waitArrived(targets: targets.filter { arrived.contains($0.key) }, others: others,
                                        read: { drawnFrames() }, sleep: { Thread.sleep(forTimeInterval: $0) })
    }

    // MARK: WindowGeometryIO

    public func frame(_ handle: WindowHandle) -> CGRect? {
        guard let window = element(for: handle) else { return nil }
        return Self.readFrame(window)
    }

    public func setSize(_ handle: WindowHandle, _ size: CGSize) {
        var size = size
        guard let window = element(for: handle), let value = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }

    public func setPosition(_ handle: WindowHandle, _ point: CGPoint) {
        var point = point
        guard let window = element(for: handle), let value = AXValueCreate(.cgPoint, &point) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    public func drawnFrames() -> [CGRect] {
        guard let pid = currentPlacingPID() ?? Self.orcaApp()?.processIdentifier,
              let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return infos.compactMap { info in
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid,
                  info[kCGWindowLayer as String] as? Int == 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary
            else { return nil }
            return CGRect(dictionaryRepresentation: bounds as CFDictionary)
        }
    }

    // MARK: handle の表と pid

    /// 見たことのある要素（`CFEqual`）なら同じ handle、新しければ次の番号を振る
    private func handle(for element: AXUIElement) -> WindowHandle {
        lock.lock()
        defer { lock.unlock() }
        if let index = seen.firstIndex(where: { CFEqual($0, element) }) {
            return WindowHandle(id: index)
        }
        seen.append(element)
        return WindowHandle(id: seen.count - 1)
    }

    private func setPlacingPID(_ pid: pid_t?) {
        lock.lock()
        placingPID = pid
        lock.unlock()
    }

    private func currentPlacingPID() -> pid_t? {
        lock.lock()
        defer { lock.unlock() }
        return placingPID
    }

    private func element(for handle: WindowHandle) -> AXUIElement? {
        lock.lock()
        defer { lock.unlock() }
        return seen.indices.contains(handle.id) ? seen[handle.id] : nil
    }

    // MARK: AX の読み取り

    private static func orcaApp() -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: orcaBundleId).first
    }

    private static func readFrame(_ element: AXUIElement) -> CGRect? {
        guard let position = axValue(element, kAXPositionAttribute),
              let size = axValue(element, kAXSizeAttribute) else { return nil }
        var point = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position, .cgPoint, &point),
              AXValueGetValue(size, .cgSize, &extent) else { return nil }
        return CGRect(origin: point, size: extent)
    }

    private static func axValue(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let raw = value, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        // 型は上で確かめた
        return (raw as! AXValue)
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func bool(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }
}
