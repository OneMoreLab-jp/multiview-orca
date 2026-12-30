import AppKit
import MultiviewCore

/// 結果を1行、画面の下の中央に2秒出す。クリックは受けず、手前にもならない。
@MainActor
final class HUD {
    private var panel: NSPanel?
    private var dismissal: DispatchWorkItem?

    func show(_ message: String) {
        dismiss()
        guard let screen = targetScreen() else { return }
        let area = screen.visibleFrame

        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 18, weight: .medium)
        label.textColor = .white
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.sizeToFit()
        let textWidth = min(ceil(label.frame.width), area.width - 80)
        let size = NSSize(width: textWidth + 40, height: ceil(label.frame.height) + 24)
        label.frame = NSRect(x: 20, y: 12, width: textWidth, height: ceil(label.frame.height))

        let background = NSView(frame: NSRect(origin: .zero, size: size))
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        background.layer?.cornerRadius = 12
        background.addSubview(label)

        let panel = NSPanel(
            contentRect: NSRect(x: area.midX - size.width / 2, y: area.minY + 120,
                                width: size.width, height: size.height),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = background
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.orderFrontRegardless()
        self.panel = panel

        let dismissal = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.dismiss() }
        }
        self.dismissal = dismissal
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: dismissal)
    }

    private func dismiss() {
        dismissal?.cancel()
        dismissal = nil
        panel?.close()
        panel = nil
    }

    /// 49インチ(超横長)の画面。無ければ主画面。
    private func targetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        let infos = screens.map { ScreenInfo(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        guard let wide = ScreenPicker.pick49(infos) else { return NSScreen.main }
        return screens.first { $0.frame == wide.frame } ?? NSScreen.main
    }
}
