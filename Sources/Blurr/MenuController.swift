import AppKit
import BlurrCore

/// The menu bar icon and its menus.
@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private unowned let controller: AppController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private weak var statusLine: NSMenuItem?
    private weak var setBaseItem: NSMenuItem?
    private weak var onItem: NSMenuItem?

    private static let sides: [(String, WritableKeyPath<AngleSettings, AngleRange>)] =
        [("Left", \.left), ("Right", \.right), ("Up", \.up), ("Down", \.down)]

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
        let symbol = switch state {
        case .off: "eye"
        case .tracking: "eye.fill"
        case .waitingForAirPods, .findingBase, .accessDenied: "eye.trianglebadge.exclamationmark"
        }
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Blurr: \(state.statusLine)")
        onItem?.state = controller.isOn ? .on : .off
        statusLine?.title = state.statusLine
        statusLine?.isEnabled = state == .accessDenied
        setBaseItem?.isEnabled = state == .findingBase || state == .tracking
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
        addSubmenu(to: menu, "Angles", anglesMenu())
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
        sub.addItem(.separator())
        let basic = add(to: sub, "Use basic blur") { [unowned self] in
            controller.setBasicBlur(!controller.currentPreferences.useBasicBlur)
        }
        basic.state = preferences.useBasicBlur || controller.isUsingFallback ? .on : .off
        basic.isEnabled = !controller.isUsingFallback
        return sub
    }

    private func anglesMenu() -> NSMenu {
        let sub = newMenu()
        let angles = controller.currentPreferences.angles
        for (name, path) in Self.sides {
            let range = angles[keyPath: path]
            let side = newMenu()
            addSubmenu(to: side, "Starts at", valuesMenu(0...60, current: range.start, minimum: 0) { [unowned self] value in
                change(path) { $0.setStart(value) }
            })
            addSubmenu(to: side, "Full at", valuesMenu(10...120, current: range.full, minimum: range.start + 10) { [unowned self] value in
                change(path) { $0.setFull(value) }
            })
            addSubmenu(to: sub, "\(name)   \(Int(range.start))° – \(Int(range.full))°", side)
        }
        sub.addItem(.separator())
        add(to: sub, "Reset to Defaults") { [unowned self] in controller.setAngles(.defaults) }
        return sub
    }

    private func valuesMenu(_ values: ClosedRange<Int>, current: Double, minimum: Double,
                            choose: @escaping (Double) -> Void) -> NSMenu {
        let sub = newMenu()
        for value in stride(from: values.lowerBound, through: values.upperBound, by: 5) {
            let entry = add(to: sub, "\(value)°") { choose(Double(value)) }
            entry.state = Double(value) == current ? .on : .off
            entry.isEnabled = Double(value) >= minimum
        }
        return sub
    }

    private func change(_ path: WritableKeyPath<AngleSettings, AngleRange>, _ edit: (inout AngleRange) -> Void) {
        var angles = controller.currentPreferences.angles
        edit(&angles[keyPath: path])
        controller.setAngles(angles)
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
