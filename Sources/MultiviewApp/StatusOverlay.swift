import AppKit
import MultiviewCore

/// 49インチの Orca のウィンドウに、プロジェクト名と状態のマスを重ねる。
/// クリックは下のウィンドウへ通し、手前にもならない。
@MainActor
final class StatusOverlay {
    private var panels: [NSPanel] = []
    private var watch: Timer?

    /// - Parameters:
    ///   - cells: 手前のウィンドウから順
    ///   - onRelease: Command が離れているのに気づいたときに呼ぶ
    func show(_ cells: [StatusCell], onRelease: @escaping () -> Void) {
        hide()
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return }
        // 奥から順に出す。重なったとき、手前のウィンドウのマスが上に来る
        panels = cells.reversed().map { cell in
            Self.panel(for: cell, frame: AXCoordinates.toAppKit(cell.frame, primaryScreenHeight: primaryHeight))
        }
        panels.forEach { $0.orderFrontRegardless() }

        // Command を離したイベントは届かないことがある(パスワード欄・画面ロックなど)ので、自分でも見る
        let watch = Timer(timeInterval: 0.1, repeats: true) { _ in
            MainActor.assumeIsolated {
                if !NSEvent.modifierFlags.contains(.command) { onRelease() }
            }
        }
        RunLoop.main.add(watch, forMode: .common)
        self.watch = watch
    }

    func hide() {
        watch?.invalidate()
        watch = nil
        panels.forEach { $0.close() }
        panels = []
    }

    private static func panel(for cell: StatusCell, frame: NSRect) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = content(for: cell, size: frame.size)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }

    private static func content(for cell: StatusCell, size: NSSize) -> NSView {
        let background = NSView(frame: NSRect(origin: .zero, size: size))
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor(
            hue: CGFloat(cell.colorIndex) / CGFloat(ProjectColor.count),
            saturation: 0.7, brightness: 0.5, alpha: 0.75).cgColor
        background.layer?.cornerRadius = 12

        let widthAt100 = (cell.project as NSString)
            .size(withAttributes: [.font: NSFont.boldSystemFont(ofSize: 100)]).width
        let statusSize = OverlayText.statusFontSize(windowWidth: size.width)
        var labels = [label(cell.project, .boldSystemFont(
            ofSize: OverlayText.projectFontSize(windowWidth: size.width, widthAt100: widthAt100)))]
        if let detail = cell.detail {
            labels.append(label(detail, .systemFont(ofSize: statusSize * 0.6, weight: .medium)))
        }
        labels.append(label(cell.status, .systemFont(ofSize: statusSize, weight: .semibold)))

        let stack = NSStackView(views: labels)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: background.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: background.centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: background.widthAnchor, multiplier: 0.94)
        ])
        return background
    }

    private static func label(_ text: String, _ font: NSFont) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = font
        label.textColor = .white
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        // 入らないときは、マスを広げずに末尾を省く
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }
}
