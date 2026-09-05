import AppKit

/// 메뉴 바 상태 아이콘 및 Dock 아이콘 표시 관리.
@MainActor
final class MenuBarController: NSObject {
    static let shared = MenuBarController()

    private var statusItem: NSStatusItem?

    /// 설정값에 맞춰 메뉴 바 아이콘과 Dock 정책을 반영.
    func apply() {
        let settings = SettingsStore.shared
        setMenuBarIcon(settings.showMenuBarIcon)
        setDockHidden(settings.hideDockIcon)
    }

    func setMenuBarIcon(_ visible: Bool) {
        if visible {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let button = item.button {
                let icon = NSApp.applicationIconImage.copy() as? NSImage ?? NSImage()
                icon.size = NSSize(width: 18, height: 18)
                button.image = icon
            }
            let menu = NSMenu()
            menu.addItem(withTitle: L("Show MExplorer"),
                         action: #selector(showMainWindow), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: L("Quit"),
                         action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            item.menu = menu
            statusItem = item
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    func setDockHidden(_ hidden: Bool) {
        // 메뉴 바 아이콘이 없으면 Dock까지 숨기지 않음(접근 수단 상실 방지)
        let effective = hidden && SettingsStore.shared.showMenuBarIcon
        NSApp.setActivationPolicy(effective ? .accessory : .regular)
        if !effective {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc private func showMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    }
}
