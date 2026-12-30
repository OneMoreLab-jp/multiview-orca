import CoreGraphics
import Foundation
@testable import MultiviewCore

/// テスト用の偽のウィンドウ操作。本物の AX には触らない。
/// 呼ばれた内容を記録し、`orcaWindows()` は登録した順に答えを返す（最後の答えは何度でも返す）。
final class FakeDriver: WindowDriving {
    var trusted = true
    var screenList: [ScreenInfo] = []
    /// `focusedOrcaWindowFrame()` の答え
    var focusedFrame: CGRect?
    /// `orcaWindows()` が順に返す答え。1つ残ったらそれを返し続ける。
    var windowSnapshots: [[AXWindowInfo]?] = [[]]
    /// `pressClose` が false を返す handle
    var closeButtonFails: Set<WindowHandle> = []
    /// `place` が「着いた」と返さない handle
    var placeFails: Set<WindowHandle> = []
    /// `pressClose` が true を返したあとに呼ぶ（偽の `window list` を書き換えるのに使う）
    var onPressClose: (WindowHandle) -> Void = { _ in }
    /// `orcaWindows()` が答える直前に呼ぶ（呼ばれた回数は `orcaWindowsCalls` で分かる）
    var onOrcaWindows: () -> Void = {}

    private(set) var orcaWindowsCalls = 0
    private(set) var pressed: [WindowHandle] = []
    private(set) var unminimized: [WindowHandle] = []
    private(set) var placeCalls: [[WindowHandle: CGRect]] = []

    func isTrusted() -> Bool { trusted }

    func screens() -> [ScreenInfo] { screenList }

    func focusedOrcaWindowFrame() -> CGRect? { focusedFrame }

    func orcaWindows() -> [AXWindowInfo]? {
        orcaWindowsCalls += 1
        onOrcaWindows()
        if windowSnapshots.count > 1 { return windowSnapshots.removeFirst() }
        return windowSnapshots.first ?? nil
    }

    func pressClose(_ handle: WindowHandle) -> Bool {
        pressed.append(handle)
        guard !closeButtonFails.contains(handle) else { return false }
        onPressClose(handle)
        return true
    }

    func unminimize(_ handle: WindowHandle) {
        unminimized.append(handle)
    }

    func place(_ targets: [WindowHandle: CGRect]) -> Set<WindowHandle> {
        placeCalls.append(targets)
        return Set(targets.keys).subtracting(placeFails)
    }
}
