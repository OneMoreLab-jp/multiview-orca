import AppKit
import MultiviewCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let orcaBundleID = "com.stablyai.orca"

    private let gate = RunGate()
    private let hud = HUD()
    private let queue = DispatchQueue(label: "multiview.run")
    private var statusMenu: StatusMenu?
    private var monitor: TripleShiftMonitor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if SingleInstance.shouldTerminateForRunningApplications() {
            NSApp.terminate(nil)
            return
        }
        let monitor = TripleShiftMonitor { [weak self] in self?.tripleShift() }
        statusMenu = StatusMenu(hud: hud) { [weak monitor] in monitor?.recheckPermission() }
        _ = AccessibilityPermission.isTrusted(promptIfNeeded: true)
        monitor.start()
        self.monitor = monitor
    }

    private func tripleShift() {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.orcaBundleID,
              gate.tryBegin() else { return }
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

    private func finish(_ message: String) {
        hud.show(message)
        gate.end()
    }
}
