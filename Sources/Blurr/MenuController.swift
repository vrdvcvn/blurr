import AppKit
import BlurrCore
import ServiceManagement

/// The menu bar icon and its menus.
@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private unowned let controller: AppController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private weak var statusLine: NSMenuItem?
    private weak var setBaseItem: NSMenuItem?
    private weak var onItem: NSMenuItem?

    private let icon = Bundle.main.image(forResource: "MenuIcon")

    init(controller: AppController) {
        self.controller = controller
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        build()
        refresh()
    }

    /// Updates the icon, and the live parts of the menu if it is open.
    func refresh() {
        let state = controller.state
        // Dim when off, brighter while waiting, solid while tracking.
        let opacity: CGFloat = switch state {
        case .off: 0.35
        case .waitingForAirPods, .findingBase, .accessDenied: 0.65
        case .tracking: 1
        }
        item.button?.image = statusImage(opacity: opacity, description: "Blurr: \(state.statusLine)")
        item.button?.toolTip = "Blurr: \(state.statusLine)"
        onItem?.state = controller.isOn ? .on : .off
        statusLine?.title = state.statusLine
        statusLine?.isEnabled = state == .accessDenied
        setBaseItem?.isEnabled = state == .findingBase || state == .tracking
    }

    private func statusImage(opacity: CGFloat, description: String) -> NSImage {
        guard let icon else {
            return NSImage(systemSymbolName: "eye", accessibilityDescription: description) ?? NSImage()
        }
        let image = NSImage(size: icon.size, flipped: false) { rect in
            icon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("Blurr: launch at login failed: %@", error.localizedDescription)
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        controller.refreshAccess()
        build()
        refresh()
    }

    private func build() {
        menu.removeAllItems()
        onItem = add(to: menu, "Blurr", key: "o") { [unowned self] in controller.toggle() }
        statusLine = add(to: menu, controller.state.statusLine) {
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Motion")!
            NSWorkspace.shared.open(url)
        }
        if !controller.shortcutsWork {
            add(to: menu, "Shortcut unavailable").isEnabled = false
        }
        menu.addItem(.separator())
        setBaseItem = add(to: menu, "Set as Base", key: "b") { [unowned self] in controller.setBase() }
        addSubmenu(to: menu, "Style", styleMenu())
        add(to: menu, "Adjust Angles…") { [unowned self] in controller.showAngles() }
        add(to: menu, "Launch at Login") { [unowned self] in toggleLaunchAtLogin() }
            .state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        add(to: menu, "Quit") { NSApp.terminate(nil) }
    }

    private func styleMenu() -> NSMenu {
        let sub = newMenu()
        let preferences = controller.currentPreferences
        for (title, style) in [("Blur", Style.blur), ("Darken", Style.darken)] {
            add(to: sub, title) { [unowned self] in controller.setStyle(style) }
                .state = preferences.style == style ? .on : .off
        }
        return sub
    }

    private func newMenu() -> NSMenu {
        let sub = NSMenu()
        sub.autoenablesItems = false
        return sub
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, key: String = "", action: (() -> Void)? = nil) -> NSMenuItem {
        let entry = ActionItem(title: title, key: key, run: action)
        if !key.isEmpty { entry.keyEquivalentModifierMask = [.control, .option, .command] }
        menu.addItem(entry)
        return entry
    }

    private func addSubmenu(to menu: NSMenu, _ title: String, _ sub: NSMenu) {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.submenu = sub
        menu.addItem(entry)
    }
}

private final class ActionItem: NSMenuItem {
    private var run: (() -> Void)?

    init(title: String, key: String, run: (() -> Void)?) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func fire() { run?() }
}
