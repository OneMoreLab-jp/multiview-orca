import AppKit
import MultiviewCore

/// Shift 3回と、Command を押したままの Shift 3回を NSEvent のモニタで見張る。イベントは横取りしない。
/// グローバルモニタが他のアプリのキーを受け取るには、アクセシビリティの許可が要る。
@MainActor
final class TripleShiftMonitor {
    private let onTripleShift: () -> Void
    private let onCommandTripleShift: () -> Void
    private let onCommandUp: () -> Void
    private var plain = ShiftTapSequence()
    private var withCommand = ShiftTapSequence(holding: .command)
    private var monitors: [Any] = []
    private var timer: Timer?
    private var wasTrusted = false

    /// - Parameter onCommandUp: Command が押されていない間、修飾キーが動くたびに呼ぶ(何度も呼ばれる)
    init(onTripleShift: @escaping () -> Void, onCommandTripleShift: @escaping () -> Void,
         onCommandUp: @escaping () -> Void) {
        self.onTripleShift = onTripleShift
        self.onCommandTripleShift = onCommandTripleShift
        self.onCommandUp = onCommandUp
    }

    func start() {
        wasTrusted = AXIsProcessTrusted()
        attach()
        // 許可は起動の後で付くことがあるので、見直し続ける
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.recheckPermission() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// 未許可から許可に変わっていたら、モニタを付け直す。
    func recheckPermission() {
        let trusted = AXIsProcessTrusted()
        if trusted && !wasTrusted { attach() }
        wasTrusted = trusted
    }

    private func attach() {
        monitors.forEach(NSEvent.removeMonitor)
        plain = ShiftTapSequence()
        withCommand = ShiftTapSequence(holding: .command)
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
                self?.process(event)
            },
            NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                self?.process(event)
                return event
            }
        ].compactMap { $0 }
    }

    private func process(_ event: NSEvent) {
        let kind: KeyEventKind = event.type == .keyDown ? .keyDown : .flagsChanged
        let modifiers = event.modifierFlags
        let now = Date()
        // どちらの数え方にも、すべてのイベントを渡す
        let plainFired = plain.handle(kind: kind, keyCode: event.keyCode, modifiers: modifiers, at: now)
        let commandFired = withCommand.handle(kind: kind, keyCode: event.keyCode, modifiers: modifiers, at: now)
        if kind == .flagsChanged && !modifiers.contains(.command) { onCommandUp() }
        if plainFired { onTripleShift() }
        if commandFired { onCommandTripleShift() }
    }
}
