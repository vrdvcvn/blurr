import AppKit
import BlurrCore
import ServiceManagement
import SwiftUI

/// The menu bar icon and its menus.
@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private unowned let controller: AppController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let anglesMenu = NSMenu()
    private weak var statusLine: NSMenuItem?
    private weak var setBaseItem: NSMenuItem?
    private weak var onItem: NSMenuItem?

    private let icon = Bundle.main.image(forResource: "MenuIcon")

    init(controller: AppController) {
        self.controller = controller
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        anglesMenu.delegate = self
        item.menu = menu
        build()
        refresh()
    }

    func close() { menu.cancelTracking() }

    /// Where the icon is on screen, for placing the bubble beneath it.
    var iconFrame: NSRect? { item.button?.window?.frame }

    /// Updates the icon, and the live parts of the menu if it is open.
    func refresh() {
        let state = controller.state
        // Dim when off, brighter while waiting, solid while tracking.
        let opacity: CGFloat = switch state {
        case .off: 0.35
        case .waitingForAirPods, .findingBase, .accessDenied: 0.65
        case .tracking: 1
        }
        item.button?.image = state == .findingBase
            ? targetImage(progress: controller.baseProgress, description: "Blurr: \(state.statusLine)")
            : statusImage(opacity: opacity, description: "Blurr: \(state.statusLine)")
        item.button?.toolTip = "Blurr: \(state.statusLine)"
        onItem?.state = controller.isOn ? .on : .off
        statusLine?.title = state.statusLine
        statusLine?.isEnabled = state == .accessDenied
        // The tick says on or off; the line appears only when something is in the way.
        statusLine?.isHidden = state != .waitingForAirPods && state != .accessDenied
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

    /// A target whose ring fills while the head is held still.
    private func targetImage(progress: Double, description: String) -> NSImage {
        let image = NSImage(size: NSSize(width: 26, height: 18), flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)).fill()
            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: 7, startAngle: 0, endAngle: 360)
            track.lineWidth = 2
            NSColor.black.withAlphaComponent(0.3).setStroke()
            track.stroke()
            if progress > 0 {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: center, radius: 7, startAngle: 90,
                              endAngle: 90 - 360 * min(1, progress), clockwise: true)
                arc.lineWidth = 2
                NSColor.black.setStroke()
                arc.stroke()
            }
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

    func menuWillOpen(_ opened: NSMenu) {
        if opened === anglesMenu { controller.setAnglesShowing(true) }
    }

    func menuDidClose(_ closed: NSMenu) {
        if closed === anglesMenu || closed === menu { controller.setAnglesShowing(false) }
    }

    func menuNeedsUpdate(_ updated: NSMenu) {
        guard updated === menu else { return }
        controller.menuOpened()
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
        buildAnglesMenu()
        addSubmenu(to: menu, "Angles", anglesMenu)
        let shake = add(to: menu, "Shake Mouse to Unblur") { [unowned self] in
            controller.setShakeToUnblur(!controller.currentPreferences.shakeToUnblur)
        }
        shake.state = controller.currentPreferences.shakeToUnblur ? .on : .off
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

    /// The angle controls live in a side menu, as a single custom view.
    private func buildAnglesMenu() {
        anglesMenu.removeAllItems()
        let view = NSHostingView(rootView: AnglesView(model: controller.anglesModel, controller: controller))
        view.frame.size = view.fittingSize
        let entry = NSMenuItem()
        entry.view = view
        anglesMenu.addItem(entry)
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
