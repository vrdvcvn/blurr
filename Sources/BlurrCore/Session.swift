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
        guard on != isOn else { return }
        isOn = on
        // Assume connected: if the connect callback never comes, we must still ask for motion.
        if on { connected = true }
        clearIfIdle()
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
        targetStrength = offset.map { strength(offset: $0, angles: angles) } ?? 0
    }

    /// Notices motion data that has stopped arriving.
    public mutating func tick(at time: TimeInterval) {
        if let last, time - last.time > Self.staleAfter { clear() }
    }

    public mutating func setBaseNow() {
        guard let last else { return }
        tracker.setBase(last.pose)
        headOffset = HeadPose(yaw: 0, pitch: 0)
        targetStrength = 0
    }

    /// Clears the screen and waits for a new steady pose, as after turning on.
    public mutating func findBaseAgain() {
        tracker.reset()
        headOffset = nil
        targetStrength = 0
    }

    private mutating func clearIfIdle() {
        if !wantsMotion { clear() }
    }

    private mutating func clear() {
        last = nil
        tracker.reset()
        headOffset = nil
        targetStrength = 0
    }
}
