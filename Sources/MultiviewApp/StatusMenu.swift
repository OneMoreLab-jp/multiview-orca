import AppKit
import ServiceManagement

/// メニューバーのアイコンとメニュー。
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private static let settingsURL =
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let loginItem = NSMenuItem(title: "ログイン時に起動", action: nil, keyEquivalent: "")
    private let permissionItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let hud: HUD
    private let onOpen: () -> Void

    init(hud: HUD, onOpen: @escaping () -> Void) {
        self.hud = hud
        self.onOpen = onOpen
        super.init()

        item.button?.image = NSImage(systemSymbolName: "rectangle.split.3x1",
                                     accessibilityDescription: "Multiview")
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        loginItem.target = self
        loginItem.action = #selector(toggleLoginItem)
        menu.addItem(loginItem)

        permissionItem.target = self
        permissionItem.action = #selector(openAccessibilitySettings)
        menu.addItem(permissionItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Multiview を終了",
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        item.menu = menu
        refresh()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        onOpen()
        refresh()
    }

    private func refresh() {
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        let trusted = AXIsProcessTrusted()
        permissionItem.title = trusted
            ? "アクセシビリティ: 許可済み"
            : "アクセシビリティ: 未許可（クリックで設定を開く）"
        permissionItem.isEnabled = !trusted
    }

    @objc private func toggleLoginItem() {
        let service = SMAppService.mainApp
        let enabling = service.status != .enabled
        do {
            if enabling {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            hud.show("ログイン時の起動を変えられませんでした: \(error.localizedDescription)")
        }
        // 登録しても、システム設定で許可されるまでは起動しない
        if enabling && service.status == .requiresApproval {
            hud.show("システム設定のログイン項目で許可してください")
            SMAppService.openSystemSettingsLoginItems()
        }
        refresh()
    }

    @objc private func openAccessibilitySettings() {
        guard let url = URL(string: Self.settingsURL) else { return }
        NSWorkspace.shared.open(url)
    }
}
