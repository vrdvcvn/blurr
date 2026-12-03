import Foundation

public enum SessionState: Equatable {
    case off, waitingForAirPods, findingBase, tracking, accessDenied

    public var statusLine: String {
        switch self {
        case .off: "Off"
        case .waitingForAirPods: "Waiting for AirPods"
        case .findingBase: "Look at your screen and hold still"
        case .tracking: "Tracking"
        case .accessDenied: "Motion access needed"
        }
    }
}

public enum Suspension: Hashable, Sendable {
    case systemSleep, displaySleep, screenLocked, userSwitched
}

/// Everything about whether Blurr is tracking and how hidden the screen should be.
public struct Session {
    private static let staleAfter = 1.0

    public var angles: AngleSettings
    public private(set) var isOn: Bool
    public private(set) var targetStrength = 0.0
    /// Where the head is relative to the base, while tracking.
    public private(set) var headOffset: HeadPose?

    private var connected = true
    private var suspensions: Set<Suspension> = []
    private var accessDenied = false
    private var tracker = BaseTracker()
    private var last: (pose: HeadPose, time: TimeInterval)?
    private var pausedUntil: TimeInterval?
    private var holdingClear = false
    private var onOnlyForSetup = false

    public init(isOn: Bool, angles: AngleSettings) {
        self.isOn = isOn
        self.angles = angles
    }

    public var wantsMotion: Bool { isOn && connected && suspensions.isEmpty && !accessDenied }
    public var isReceiving: Bool { last != nil }
    public var baseProgress: Double { tracker.progress }

    public var state: SessionState {
        if !isOn { return .off }
        if accessDenied { return .accessDenied }
        if last == nil { return .waitingForAirPods }
        return tracker.base == nil ? .findingBase : .tracking
    }

    public mutating func setOn(_ on: Bool) {
        onOnlyForSetup = false
        guard on != isOn else { return }
        isOn = on
        // Assume connected: if the connect callback never comes, we must still ask for motion.
        if on { connected = true }
        clearIfIdle()
    }

    /// Guided setup needs Blurr on and a fresh base.
    public mutating func startSetup() {
        let turningOn = !isOn
        setOn(true)
        findBaseAgain()
        onOnlyForSetup = turningOn
    }

    public mutating func completeSetup() {
        onOnlyForSetup = false
    }

    /// An unfinished setup leaves Blurr as it found it.
    public mutating func abandonSetup() {
        if onOnlyForSetup { setOn(false) }
    }

    public mutating func setConnected(_ value: Bool) {
        connected = value
        clearIfIdle()
    }

    public mutating func setSuspended(_ reason: Suspension, _ active: Bool) {
        if active {
            suspensions.insert(reason)
        } else if suspensions.remove(reason) != nil, suspensions.isEmpty {
            connected = true
        }
        clearIfIdle()
    }

    public mutating func setAccessDenied(_ denied: Bool) {
        accessDenied = denied
        clearIfIdle()
    }

    public mutating func sample(_ q: Quaternion, at time: TimeInterval) {
        guard wantsMotion, let pose = HeadPose(q, previousYaw: last?.pose.yaw ?? 0) else { return }
        last = (pose, time)
        let offset = tracker.update(pose, at: time, angles: angles)
        headOffset = offset
        var wanted = offset.map { strength(offset: $0, angles: angles) } ?? 0
        if holdingClear {
            if offset != nil && wanted == 0 { holdingClear = false }
            wanted = 0
        }
        if let pausedUntil, time < pausedUntil { wanted = 0 }
        targetStrength = wanted
    }

    /// Notices motion data that has stopped arriving.
    public mutating func tick(at time: TimeInterval) {
        if let last, time - last.time > Self.staleAfter { clear() }
    }

    public mutating func setBaseNow() {
        guard let last else { return }
        tracker.setBase(last.pose)
        pausedUntil = nil
        holdingClear = false
        headOffset = HeadPose(yaw: 0, pitch: 0)
        targetStrength = 0
    }

    /// Clears the screen and waits for a new steady pose, as after turning on.
    public mutating func findBaseAgain() {
        tracker.reset()
        headOffset = nil
        targetStrength = 0
    }

    /// Shows the screen for a while without touching the base.
    public mutating func pauseHiding(for seconds: TimeInterval, at time: TimeInterval) {
        pausedUntil = time + seconds
        targetStrength = 0
    }

    /// Keeps the screen clear until the head has been back in the clear zone.
    public mutating func holdClearUntilFacing() {
        holdingClear = true
        targetStrength = 0
    }

    private mutating func clearIfIdle() {
        if !wantsMotion { clear() }
    }

    private mutating func clear() {
        last = nil
        pausedUntil = nil
        holdingClear = false
        tracker.reset()
        headOffset = nil
        targetStrength = 0
    }
}
