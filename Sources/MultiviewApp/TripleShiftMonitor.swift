import AppKit
import MultiviewCore

/// Shift 3回を NSEvent のモニタで見張る。イベントは横取りしない。
/// グローバルモニタが他のアプリのキーを受け取るには、アクセシビリティの許可が要る。
@MainActor
final class TripleShiftMonitor {
    private let handler: () -> Void
    private var sequence = ShiftTapSequence()
    private var monitors: [Any] = []
    private var timer: Timer?
    private var wasTrusted = false

    init(handler: @escaping () -> Void) {
        self.handler = handler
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
        sequence = ShiftTapSequence()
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
        if sequence.handle(kind: kind, keyCode: event.keyCode,
                           modifiers: event.modifierFlags, at: Date()) {
            handler()
        }
    }
}
