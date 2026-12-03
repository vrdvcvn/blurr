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
    private static let shakePause = 10.0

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
        // Versions before the first public one saved under a placeholder identifier.
        if let old = UserDefaults(suiteName: "local.blurr") { store.adopt(from: old) }
        preferences = store.load()
        savedPreferences = preferences
        preferences.adopt(bootSession: Self.bootSession)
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
        shake = MouseShake { [weak self] in self?.pauseAfterShake() }
        refreshAccess()
        if !preferences.welcomed { welcome() }
    }

    /// A menu bar app shows nothing when first opened, so say where it went.
    private func welcome() {
        preferences.welcomed = true
        apply()
        // The menu bar icon has no position until the first pass of the run loop is over.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            prompt.flash("Blurr lives up here. Put your AirPods in, then turn it on.",
                         at: .underIcon(menu?.iconFrame), for: 6, progress: nil)
        }
    }

    private static var bootSession: String {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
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
        // The menu would be unreadable with the head turned, and redrawing it while moving glitched.
        menu?.close()
        guided = nil
        capture = (LookCapture(direction: direction), ProcessInfo.processInfo.systemUptime)
        apply()
    }

    /// Opening the menu abandons a half-finished "set by looking".
    func menuOpened() {
        capture = nil
        refreshAccess()
    }

    func setAnglesShowing(_ showing: Bool) {
        anglesShowing = showing
        apply()
    }

    func toggleGuidedSetup() {
        menu?.close()
        if guided != nil {
            abandonGuided()
        } else {
            session.startSetup()
            capture = nil
            guided = (GuidedSetup(), ProcessInfo.processInfo.systemUptime)
        }
        refreshAccess()
    }

    func setSuspended(_ reason: Suspension, _ active: Bool) {
        session.setSuspended(reason, active)
        if active { abandonGuided() }
        apply()
    }

    /// Picks up motion permission changes made in System Settings.
    func refreshAccess() {
        accessDenied = motion.isDenied
        session.setAccessDenied(accessDenied)
        apply()
    }

    /// The way out when the screen is hidden and should not be: show it for a while, keeping the base.
    private func pauseAfterShake() {
        session.pauseHiding(for: Self.shakePause, at: ProcessInfo.processInfo.systemUptime)
        smoother.reset()
        prompt.flash("Blur paused for \(Int(Self.shakePause)) seconds", at: .underIcon(menu?.iconFrame))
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
            finishSetup()
        } else {
            capture = current
        }
    }

    private func advanceGuided(at time: TimeInterval) {
        guard var current = guided else { return }
        let before = current.setup.step
        current.setup.update(offset: session.headOffset, at: time)
        if current.setup.step == .comeBack, case .turn = before { chime() }
        if current.setup.step == .finished {
            guided = nil
            session.completeSetup()
            preferences.editAngles { $0 = current.setup.applied(to: $0) }
            finishSetup()
        } else {
            guided = current
        }
    }

    /// The head is usually still turned when an angle is saved, so stay clear until it comes back.
    private func finishSetup() {
        session.angles = preferences.angles
        session.holdClearUntilFacing()
        chime()
        prompt.flash("Saved as Custom", at: .center)
    }

    /// Heard in the AirPods when the screen is out of sight.
    private func chime() {
        NSSound(named: "Tink")?.play()
    }

    private func dropStaleSetup() {
        let now = ProcessInfo.processInfo.systemUptime
        if let current = capture, session.state != .tracking || now - current.started > Self.captureTimeout {
            capture = nil
        }
        if let current = guided,
           !session.isOn || session.state == .accessDenied || current.setup.isTimedOut(at: now)
            || (!session.isReceiving && now - current.started > Self.guidedConnectTimeout) {
            abandonGuided()
        }
    }

    private func abandonGuided() {
        guard guided != nil else { return }
        guided = nil
        session.abandonSetup()
    }

    // MARK: output

    private func apply() {
        // First, because giving up on a setup can switch Blurr off again.
        dropStaleSetup()
        preferences.isOn = session.isOn
        if preferences != savedPreferences {
            store.save(preferences)
            savedPreferences = preferences
        }

        motion.setConnectionUpdates(session.isOn && !accessDenied)
        motion.setMotionUpdates(session.wantsMotion)
        updateTimer()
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
        func steps(_ value: Double) -> Double { (value * 20).rounded() / 20 }
        func turnText(_ direction: Direction) -> String {
            "Turn \(direction.name) to where the screen should hide, and hold"
        }
        if let guided {
            switch (session.state, guided.setup.step) {
            case (.waitingForAirPods, _):
                prompt.show("Put your AirPods in", progress: 0, at: .center)
            case (_, .faceScreen):
                prompt.show("Look at your screen and hold still", progress: steps(session.baseProgress), at: .center)
            case (_, .turn(let direction)):
                prompt.show(turnText(direction), progress: steps(guided.setup.progress), at: .edge(direction))
            default:
                prompt.show("Good. Look back here", progress: 0, at: .center)
            }
        } else if let capture {
            let direction = capture.look.direction
            prompt.show(turnText(direction), progress: steps(capture.look.progress), at: .edge(direction))
        } else if session.state == .findingBase {
            prompt.show("Look at your screen and hold still", progress: steps(session.baseProgress),
                        at: .underIcon(menu?.iconFrame))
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
            guiding: guided != nil)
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
