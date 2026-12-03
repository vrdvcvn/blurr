import AppKit
import BlurrCore

/// Watches the pointer for a shake. It listens only while the screen is hidden.
@MainActor
final class MouseShake {
    private let onShake: () -> Void
    private var detector = ShakeDetector()
    private var monitors: [Any] = []

    init(onShake: @escaping () -> Void) { self.onShake = onShake }

    func setActive(_ active: Bool) {
        guard active != !monitors.isEmpty else { return }
        guard active else {
            monitors.forEach(NSEvent.removeMonitor)
            monitors = []
            return
        }
        detector = ShakeDetector()
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        // Global sees events going to other apps, local those coming to Blurr. Neither needs permission for the mouse.
        let global = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
            MainActor.assumeIsolated { self?.moved(at: event.timestamp) }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            MainActor.assumeIsolated { self?.moved(at: event.timestamp) }
            return event
        }
        monitors = [global, local].compactMap { $0 }
    }

    private func moved(at time: TimeInterval) {
        if detector.update(x: NSEvent.mouseLocation.x, at: time) { onShake() }
    }
}
