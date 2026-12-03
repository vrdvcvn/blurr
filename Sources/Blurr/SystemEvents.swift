import AppKit
import BlurrCore

/// Reports sleep, display sleep, screen lock and fast user switching.
@MainActor
final class SystemEvents {
    private var observers: [NSObjectProtocol] = []

    init(onChange: @escaping @MainActor (Suspension, Bool) -> Void) {
        func watch(_ center: NotificationCenter, _ name: Notification.Name, _ reason: Suspension, _ active: Bool) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { onChange(reason, active) }
            })
        }
        let workspace = NSWorkspace.shared.notificationCenter
        watch(workspace, NSWorkspace.willSleepNotification, .systemSleep, true)
        watch(workspace, NSWorkspace.didWakeNotification, .systemSleep, false)
        watch(workspace, NSWorkspace.screensDidSleepNotification, .displaySleep, true)
        watch(workspace, NSWorkspace.screensDidWakeNotification, .displaySleep, false)
        watch(workspace, NSWorkspace.sessionDidResignActiveNotification, .userSwitched, true)
        watch(workspace, NSWorkspace.sessionDidBecomeActiveNotification, .userSwitched, false)
        let distributed = DistributedNotificationCenter.default()
        watch(distributed, Notification.Name("com.apple.screenIsLocked"), .screenLocked, true)
        watch(distributed, Notification.Name("com.apple.screenIsUnlocked"), .screenLocked, false)
    }
}
