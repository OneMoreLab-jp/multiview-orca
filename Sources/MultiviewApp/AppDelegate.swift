import AppKit
import MultiviewCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let orcaBundleID = "com.stablyai.orca"

    private let gate = RunGate()
    private let hud = HUD()
    private let hold = HoldSession()
    private let overlay = StatusOverlay()
    private let queue = DispatchQueue(label: "multiview.run")
    private var statusMenu: StatusMenu?
    private var monitor: TripleShiftMonitor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if SingleInstance.shouldTerminateForRunningApplications() {
            NSApp.terminate(nil)
            return
        }
        let monitor = TripleShiftMonitor(
            onTripleShift: { [weak self] in self?.tripleShift() },
            onCommandTripleShift: { [weak self] in self?.commandTripleShift() },
            onCommandUp: { [weak self] in self?.commandUp() })
        statusMenu = StatusMenu(hud: hud) { [weak monitor] in monitor?.recheckPermission() }
        _ = AccessibilityPermission.isTrusted(promptIfNeeded: true)
        monitor.start()
        self.monitor = monitor
    }

    private var isOrcaFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.orcaBundleID
    }

    private func tripleShift() {
        guard isOrcaFrontmost, gate.tryBegin() else { return }
        // driver は毎回新しく作る(ウィンドウの控えが増え続けるため)。
        // 作るときに画面を読むので、背中のキューに渡す前にメインスレッドで作る
        let driver = AXWindowDriver()
        queue.async {
            let outcome = MultiviewAction(
                cli: Open49CLI(runner: ProcessOrcaRunner()),
                driver: driver,
                openFolder: { FinderController.raiseOrOpen(folderPath: $0) },
                now: Date.init,
                sleep: { Thread.sleep(forTimeInterval: $0) }
            ).run()
            ActivityLog.append(outcome.message, at: Date(), to: ActivityLog.defaultURL)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.finish(outcome.message) }
            }
        }
    }

    /// 状態のマスを出す。Command を離すまで出したままにする。
    private func commandTripleShift() {
        guard isOrcaFrontmost, gate.tryBegin() else { return }
        let token = hold.begin()
        let driver = AXWindowDriver()
        queue.async {
            let result = StatusBoard(cli: Open49CLI(runner: ProcessOrcaRunner()), driver: driver).read()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.showStatus(result, token: token) }
            }
        }
    }

    private func showStatus(_ result: StatusBoardResult, token: Int) {
        gate.end()
        switch result {
        case .cells(let cells):
            // 読んでいる間に Command を離していたら出さない
            guard hold.isHeld(token), NSEvent.modifierFlags.contains(.command) else { return }
            overlay.show(cells) { [weak self] in self?.commandUp() }
        case .stop(let message):
            hud.show(message)
        }
    }

    private func commandUp() {
        hold.release()
        overlay.hide()
    }

    private func finish(_ message: String) {
        hud.show(message)
        gate.end()
    }
}
