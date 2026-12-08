import AppKit
import BlurrCore

/// One click-through window per screen that hides what is behind it.
/// Windows are taken off screen when the view is clear, and reused rather than rebuilt.
@MainActor
final class OverlayController {
    private enum Mode { case darken, blur, basicBlur }

    private struct Overlay {
        let window: NSWindow
        let tint: NSView?
    }

    // Values proven in docs/probe-results.md.
    private static let maxRadius = 64.0
    private static let maxTint = 0.6
    private static let tintFrom = 0.7

    private(set) var isUsingFallback = !PrivateBlur.isAvailable

    private var overlays: [Overlay] = []
    private var mode = Mode.darken
    private var strength = 0.0
    private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild() }
        }
    }

    func render(strength newStrength: Double, style: Style) {
        let newMode: Mode = style == .darken ? .darken : (isUsingFallback ? .basicBlur : .blur)
        let value = min(1, max(0, newStrength))

        guard value > 0 else {
            if strength > 0 { overlays.forEach { $0.window.orderOut(nil) } }
            strength = 0
            return
        }
        let sameLook = newMode == mode && strength > 0
        let tooSmall = abs(value - strength) < 0.01 && value != 1
        if sameLook && (value == strength || tooSmall) { return }

        if newMode != mode { close() }
        mode = newMode
        strength = value
        if overlays.isEmpty {
            open()
        } else {
            overlays.forEach { $0.window.orderFrontRegardless() }
        }
        draw()
    }

    private func rebuild() {
        close()
        guard strength > 0 else { return }
        open()
        draw()
    }

    private func open() {
        overlays = NSScreen.screens.map(makeOverlay)
    }

    private func close() {
        overlays.forEach { $0.window.close() }
        overlays = []
    }

    private func draw() {
        let tintAlpha = max(0, (strength - Self.tintFrom) / (1 - Self.tintFrom)) * Self.maxTint
        // Never zero: a radius of 0 on a window that has just appeared shows one flat grey frame (seen in a recording).
        let radius = max(1, Int((strength * Self.maxRadius).rounded()))
        for overlay in overlays {
            switch mode {
            case .darken:
                overlay.window.alphaValue = strength
            case .blur:
                overlay.tint?.alphaValue = tintAlpha
                if !PrivateBlur.apply(radius: radius, to: overlay.window) {
                    isUsingFallback = true
                }
            case .basicBlur:
                overlay.tint?.alphaValue = tintAlpha
                overlay.window.alphaValue = strength
            }
        }
        if mode == .blur && isUsingFallback {
            close()
            mode = .basicBlur
            open()
            draw()
        }
    }

    private func makeOverlay(on screen: NSScreen) -> Overlay {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.hasShadow = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = mode == .darken ? .black : NSColor.black.withAlphaComponent(0.001)
        window.alphaValue = 0

        let bounds = NSRect(origin: .zero, size: screen.frame.size)
        var tint: NSView?
        if mode == .basicBlur {
            let effect = NSVisualEffectView(frame: bounds)
            effect.material = .fullScreenUI
            effect.blendingMode = .behindWindow
            effect.state = .active
            window.contentView?.addSubview(effect)
        }
        if mode != .darken {
            let view = NSView(frame: bounds)
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.black.cgColor
            view.alphaValue = 0
            window.contentView?.addSubview(view)
            tint = view
        }
        window.setFrame(screen.frame, display: true)
        if mode == .blur { window.alphaValue = 1 }
        window.orderFrontRegardless()
        return Overlay(window: window, tint: tint)
    }
}
