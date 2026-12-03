import AppKit
import BlurrCore

/// Connects motion, state, screen and menu. Every event ends in `apply()`.
@MainActor
final class AppController {
    private struct MenuSnapshot: Equatable {
        let state: SessionState
        let preferences: Preferences
        let fallback: Bool
    }

    private let store = PreferencesStore(defaults: .standard)
    private let motion = MotionSource()
    private let overlay = OverlayController()
    private var preferences: Preferences
    private var savedPreferences: Preferences
    private var session: Session
    private var smoother = StrengthSmoother()
    private var lastStep = ProcessInfo.processInfo.systemUptime
    private var staleTimer: Timer?
    private var activity: NSObjectProtocol?
    private var menuSnapshot: MenuSnapshot?
    private var menu: MenuController?
    private var hotKeys: HotKeys?

    var state: SessionState { session.state }
    var isOn: Bool { session.isOn }
    var currentPreferences: Preferences { preferences }
    var isUsingFallback: Bool { overlay.isUsingFallback }
    var shortcutsWork: Bool { hotKeys?.allRegistered ?? false }

    init() {
        preferences = store.load()
        savedPreferences = preferences
        session = Session(isOn: preferences.isOn, angles: preferences.angles)

        motion.onSample = { [weak self] quaternion, time in
            self?.session.sample(quaternion, at: time)
            self?.apply()
        }
        motion.onConnection = { [weak self] connected in
            self?.session.setConnected(connected)
            self?.apply()
        }
        motion.onError = { [weak self] in self?.refreshAccess() }

        hotKeys = HotKeys(onSetBase: { [weak self] in self?.setBase() },
                          onToggle: { [weak self] in self?.toggle() })
        menu = MenuController(controller: self)
        refreshAccess()
    }

    func toggle() {
        session.setOn(!session.isOn)
        refreshAccess()
    }

    func setBase() {
        session.setBaseNow()
        smoother.reset()
        apply()
    }

    func setStyle(_ style: Style) {
        preferences.style = style
        apply()
    }

    func setBasicBlur(_ basic: Bool) {
        preferences.useBasicBlur = basic
        apply()
    }

    func setAngles(_ angles: AngleSettings) {
        preferences.angles = angles
        session.angles = angles
        apply()
    }

    func setSuspended(_ reason: Suspension, _ active: Bool) {
        session.setSuspended(reason, active)
        apply()
    }

    /// Picks up motion permission changes made in System Settings.
    func refreshAccess() {
        session.setAccessDenied(motion.isDenied)
        apply()
    }

    private func apply() {
        preferences.isOn = session.isOn
        if preferences != savedPreferences {
            store.save(preferences)
            savedPreferences = preferences
        }

        motion.setConnectionUpdates(session.isOn && !motion.isDenied)
        motion.setMotionUpdates(session.wantsMotion)
        updateWhileReceiving()
        render()

        let snapshot = MenuSnapshot(state: session.state, preferences: preferences, fallback: overlay.isUsingFallback)
        if snapshot != menuSnapshot {
            menuSnapshot = snapshot
            menu?.refresh()
        }
    }

    /// The stale-data timer and App Nap exemption exist only while samples are arriving.
    private func updateWhileReceiving() {
        if session.isReceiving {
            if staleTimer == nil {
                staleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.session.tick(at: ProcessInfo.processInfo.systemUptime)
                        self?.apply()
                    }
                }
                staleTimer?.tolerance = 0.1
                activity = ProcessInfo.processInfo.beginActivity(
                    options: .userInitiatedAllowingIdleSystemSleep, reason: "Tracking head motion")
            }
        } else if let timer = staleTimer {
            timer.invalidate()
            staleTimer = nil
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
        }
    }

    private func render() {
        let now = ProcessInfo.processInfo.systemUptime
        var value = 0.0
        if session.state == .tracking {
            value = smoother.step(toward: session.targetStrength, dt: now - lastStep)
        } else {
            smoother.reset()
        }
        lastStep = now
        overlay.render(strength: value, style: preferences.style, useBasicBlur: preferences.useBasicBlur)
    }
}
