import AppKit
import BlurrCore

/// Connects motion, state, screen and menu. Every event ends in `apply()`.
@MainActor
final class AppController {
    private struct MenuSnapshot: Equatable {
        let state: SessionState
        let preferences: Preferences
    }

    private let store = PreferencesStore(defaults: .standard)
    private let motion = MotionSource()
    private let overlay = OverlayController()
    private var preferences: Preferences
    private var savedPreferences: Preferences
    private var session: Session
    private var smoother = StrengthSmoother()
    private var accessDenied = false
    private var lastWindowUpdate = 0.0
    private var lastStep = ProcessInfo.processInfo.systemUptime
    private var staleTimer: Timer?
    private var activity: NSObjectProtocol?
    private var menuSnapshot: MenuSnapshot?
    private var menu: MenuController?
    private var hotKeys: HotKeys?
    private var systemEvents: SystemEvents?
    private let anglesWindow = AnglesWindow()
    private var capture: (look: LookCapture, started: TimeInterval)?
    private static let captureTimeout = 20.0

    var state: SessionState { session.state }
    var isOn: Bool { session.isOn }
    var currentPreferences: Preferences { preferences }
    var shortcutsWork: Bool { hotKeys?.allRegistered ?? false }

    init() {
        preferences = store.load()
        savedPreferences = preferences
        session = Session(isOn: preferences.isOn, angles: preferences.angles)

        motion.onSample = { [weak self] quaternion, time in
            self?.session.sample(quaternion, at: time)
            self?.advanceCapture(at: time)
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
        systemEvents = SystemEvents { [weak self] reason, active in self?.setSuspended(reason, active) }
        anglesWindow.onClose = { [weak self] in self?.cancelCapture() }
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

    func setAngles(_ angles: AngleSettings) {
        preferences.angles = angles
        session.angles = angles
        apply()
    }

    func setPreset(_ preset: AnglePreset) {
        capture = nil
        setAngles(preset.angles(monitor: preferences.monitor))
    }

    func setMonitor(_ side: MonitorSide) {
        let moved = preferences.angles.movingMonitor(from: preferences.monitor, to: side)
        preferences.monitor = side
        setAngles(moved)
    }

    func editAngle(_ direction: Direction, _ edit: (inout AngleRange) -> Void) {
        var angles = preferences.angles
        edit(&angles[direction])
        if angles != preferences.angles { setAngles(angles) }
    }

    func showAngles() {
        anglesWindow.show(controller: self)
        apply()
    }

    func startCapture(_ direction: Direction) {
        capture = (LookCapture(direction: direction), ProcessInfo.processInfo.systemUptime)
        apply()
    }

    func cancelCapture() {
        capture = nil
        apply()
    }

    private func advanceCapture(at time: TimeInterval) {
        guard var current = capture, let offset = session.headOffset else { return }
        if let angle = current.look.update(offset, at: time) {
            capture = nil
            editAngle(current.look.direction) { $0.captureFull(angle) }
        } else {
            capture = current
        }
    }

    func setSuspended(_ reason: Suspension, _ active: Bool) {
        session.setSuspended(reason, active)
        apply()
    }

    /// Picks up motion permission changes made in System Settings.
    func refreshAccess() {
        accessDenied = motion.isDenied
        session.setAccessDenied(accessDenied)
        apply()
    }

    private func apply() {
        preferences.isOn = session.isOn
        if preferences != savedPreferences {
            store.save(preferences)
            savedPreferences = preferences
        }

        motion.setConnectionUpdates(session.isOn && !accessDenied)
        motion.setMotionUpdates(session.wantsMotion)
        updateWhileReceiving()
        if let current = capture, session.state != .tracking
            || ProcessInfo.processInfo.systemUptime - current.started > Self.captureTimeout {
            capture = nil
        }
        render()
        updateAnglesWindow()

        let snapshot = MenuSnapshot(state: session.state, preferences: preferences)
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
        // Hiding the screen would cover the instructions while angles are set by looking.
        if session.state == .tracking && capture == nil {
            value = smoother.step(toward: session.targetStrength, dt: now - lastStep)
        } else {
            smoother.reset()
        }
        lastStep = now
        overlay.render(strength: value, style: preferences.style)
    }

    private func updateAnglesWindow() {
        guard anglesWindow.isOpen else { return }
        let state = AnglesModel.State(
            angles: preferences.angles,
            monitor: preferences.monitor,
            head: session.headOffset.map { HeadPose(yaw: $0.yaw.rounded(), pitch: $0.pitch.rounded()) },
            capturing: capture?.look.direction,
            captureProgress: capture?.look.progress ?? 0)
        let shown = anglesWindow.model.state
        guard state != shown else { return }
        let now = ProcessInfo.processInfo.systemUptime
        var onlyHeadMoved = state
        onlyHeadMoved.head = shown.head
        if onlyHeadMoved == shown && state.head != nil && now - lastWindowUpdate < 0.1 { return }
        lastWindowUpdate = now
        anglesWindow.model.state = state
    }
}
