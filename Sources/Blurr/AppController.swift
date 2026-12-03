import AppKit
import BlurrCore

/// Connects motion, state, screen and menu. Every event ends in `apply()`.
@MainActor
final class AppController {
    private struct MenuSnapshot: Equatable {
        let state: SessionState
        let preferences: Preferences
        let ringStep: Int
        let guiding: Bool
    }

    private static let captureTimeout = 20.0
    private static let guidedConnectTimeout = 20.0

    let anglesModel = AnglesModel()

    private let store = PreferencesStore(defaults: .standard)
    private let motion = MotionSource()
    private let overlay = OverlayController()
    private let prompt = PromptPanel()
    private var preferences: Preferences
    private var savedPreferences: Preferences
    private var session: Session
    private var smoother = StrengthSmoother()
    private var accessDenied = false
    private var lastStep = ProcessInfo.processInfo.systemUptime
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var menuSnapshot: MenuSnapshot?
    private var menu: MenuController?
    private var hotKeys: HotKeys?
    private var systemEvents: SystemEvents?
    private var shake: MouseShake?
    private var capture: (look: LookCapture, started: TimeInterval)?
    private var guided: (setup: GuidedSetup, started: TimeInterval)?
    private var anglesShowing = false
    private var lastAnglesUpdate = 0.0

    var state: SessionState { session.state }
    var isOn: Bool { session.isOn }
    var baseProgress: Double { session.baseProgress }
    var currentPreferences: Preferences { preferences }
    var shortcutsWork: Bool { hotKeys?.allRegistered ?? false }
    var isGuiding: Bool { guided != nil }

    init() {
        preferences = store.load()
        savedPreferences = preferences
        session = Session(isOn: preferences.isOn, angles: preferences.angles)

        motion.onSample = { [weak self] quaternion, time in
            guard let self else { return }
            session.sample(quaternion, at: time)
            advanceCapture(at: time)
            advanceGuided(at: time)
            apply()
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
        shake = MouseShake { [weak self] in self?.unblurAndFindBaseAgain() }
        refreshAccess()
    }

    // MARK: actions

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

    func setShakeToUnblur(_ enabled: Bool) {
        preferences.shakeToUnblur = enabled
        apply()
    }

    func choose(_ selection: Selection) {
        capture = nil
        if let preset = selection.preset { preferences.choose(preset) } else { preferences.chooseCustom() }
        applyAngles()
    }

    func setMonitor(_ side: MonitorSide) {
        preferences.chooseMonitor(side)
        applyAngles()
    }

    func editAngle(_ direction: Direction, _ edit: (inout AngleRange) -> Void) {
        preferences.editAngles { edit(&$0[direction]) }
        applyAngles()
    }

    func startCapture(_ direction: Direction) {
        capture = (LookCapture(direction: direction), ProcessInfo.processInfo.systemUptime)
        apply()
    }

    func cancelCapture() {
        capture = nil
        apply()
    }

    /// The angle side menu opened or closed.
    func setAnglesShowing(_ showing: Bool) {
        anglesShowing = showing
        if !showing { capture = nil }
        apply()
    }

    func toggleGuidedSetup() {
        if guided != nil {
            guided = nil
        } else {
            session.setOn(true)
            session.findBaseAgain()
            capture = nil
            guided = (GuidedSetup(), ProcessInfo.processInfo.systemUptime)
        }
        refreshAccess()
    }

    func setSuspended(_ reason: Suspension, _ active: Bool) {
        session.setSuspended(reason, active)
        if active { guided = nil }
        apply()
    }

    /// Picks up motion permission changes made in System Settings.
    func refreshAccess() {
        accessDenied = motion.isDenied
        session.setAccessDenied(accessDenied)
        apply()
    }

    /// The way out when the settings leave the screen hidden: clear it and learn the base again.
    private func unblurAndFindBaseAgain() {
        session.findBaseAgain()
        smoother.reset()
        apply()
    }

    // MARK: setting by looking

    private func applyAngles() {
        session.angles = preferences.angles
        apply()
    }

    private func advanceCapture(at time: TimeInterval) {
        guard var current = capture, let offset = session.headOffset else { return }
        if let angle = current.look.update(offset, at: time) {
            capture = nil
            preferences.editAngles { $0[current.look.direction].captureFull(angle) }
            session.angles = preferences.angles
        } else {
            capture = current
        }
    }

    private func advanceGuided(at time: TimeInterval) {
        guard var current = guided else { return }
        current.setup.update(offset: session.headOffset, at: time)
        if current.setup.step == .finished {
            guided = nil
            preferences.editAngles { $0 = current.setup.applied(to: $0) }
            session.angles = preferences.angles
            prompt.flash("Saved as Custom")
        } else {
            guided = current
        }
    }

    private func dropStaleSetup() {
        let now = ProcessInfo.processInfo.systemUptime
        if let current = capture, session.state != .tracking || now - current.started > Self.captureTimeout {
            capture = nil
        }
        if let current = guided,
           !session.isOn || session.state == .accessDenied || current.setup.isTimedOut(at: now)
            || (!session.isReceiving && now - current.started > Self.guidedConnectTimeout) {
            guided = nil
        }
    }

    // MARK: output

    private func apply() {
        preferences.isOn = session.isOn
        if preferences != savedPreferences {
            store.save(preferences)
            savedPreferences = preferences
        }

        motion.setConnectionUpdates(session.isOn && !accessDenied)
        motion.setMotionUpdates(session.wantsMotion)
        updateTimer()
        dropStaleSetup()
        let hidden = render()
        shake?.setActive(preferences.shakeToUnblur && hidden > 0)
        updatePrompt()
        updateAngles()

        let ringStep = session.state == .findingBase ? Int(session.baseProgress * 8) : 0
        let snapshot = MenuSnapshot(state: session.state, preferences: preferences,
                                    ringStep: ringStep, guiding: guided != nil)
        if snapshot != menuSnapshot {
            menuSnapshot = snapshot
            menu?.refresh()
        }
    }

    /// The timer and App Nap exemption exist only while samples arrive or guided setup runs.
    private func updateTimer() {
        if session.isReceiving || guided != nil {
            guard timer == nil else { return }
            let created = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.session.tick(at: ProcessInfo.processInfo.systemUptime)
                    self?.apply()
                }
            }
            created.tolerance = 0.1
            // Common modes, so it keeps running while a menu is open.
            RunLoop.main.add(created, forMode: .common)
            timer = created
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Tracking head motion")
        } else if let running = timer {
            running.invalidate()
            timer = nil
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            activity = nil
        }
    }

    private func render() -> Double {
        let now = ProcessInfo.processInfo.systemUptime
        var value = 0.0
        // Hiding the screen would cover the instructions while angles are set by looking.
        if session.state == .tracking && capture == nil && guided == nil {
            value = smoother.step(toward: session.targetStrength, dt: now - lastStep)
        } else {
            smoother.reset()
        }
        lastStep = now
        overlay.render(strength: value, style: preferences.style)
        return value
    }

    private func updatePrompt() {
        let progress = (session.baseProgress * 20).rounded() / 20
        if let guided {
            let text: String
            var value = 0.0
            switch (session.state, guided.setup.step) {
            case (.waitingForAirPods, _):
                text = "Put your AirPods in"
            case (_, .faceScreen):
                text = "Look at your screen and hold still"
                value = progress
            case (_, .turn(let direction)):
                text = "Turn your head \(direction.name) to where the screen should be hidden, and hold"
                value = (guided.setup.progress * 20).rounded() / 20
            default:
                text = "Good. Look back at your screen"
            }
            prompt.show(text, progress: value, under: nil)
        } else if session.state == .findingBase {
            prompt.show("Look at your screen and hold still", progress: progress, under: menu?.iconFrame)
        } else {
            prompt.hide()
        }
    }

    private func updateAngles() {
        guard anglesShowing else { return }
        let state = AnglesModel.State(
            angles: preferences.angles,
            monitor: preferences.monitor,
            selection: preferences.selection,
            head: session.headOffset.map { HeadPose(yaw: $0.yaw.rounded(), pitch: $0.pitch.rounded()) },
            capturing: capture?.look.direction,
            captureProgress: capture?.look.progress ?? 0)
        let shown = anglesModel.state
        guard state != shown else { return }
        // The head dot alone redraws at most ten times a second.
        let now = ProcessInfo.processInfo.systemUptime
        var onlyHeadMoved = state
        onlyHeadMoved.head = shown.head
        if onlyHeadMoved == shown && state.head != nil && now - lastAnglesUpdate < 0.1 { return }
        lastAnglesUpdate = now
        anglesModel.state = state
    }
}
