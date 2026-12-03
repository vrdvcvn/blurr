import Foundation

public enum Direction: CaseIterable {
    case left, right, up, down

    public var name: String {
        switch self {
        case .left: "left"
        case .right: "right"
        case .up: "up"
        case .down: "down"
        }
    }

    /// How far the head is turned toward this direction; negative means the other way.
    public func amount(of offset: HeadPose) -> Double {
        switch self {
        case .left: offset.yaw
        case .right: -offset.yaw
        case .up: offset.pitch
        case .down: -offset.pitch
        }
    }
}

public enum MonitorSide: String, Codable, CaseIterable {
    case none, left, right

    static let extraDegrees = 20.0

    var direction: Direction? {
        switch self {
        case .none: nil
        case .left: .left
        case .right: .right
        }
    }
}

public enum AnglePreset: CaseIterable {
    case strict, normal, relaxed

    public func angles(monitor: MonitorSide) -> AngleSettings {
        let base: AngleSettings = switch self {
        case .strict: .init(left: .init(start: 10, full: 40), right: .init(start: 10, full: 40),
                            up: .init(start: 10, full: 45), down: .init(start: 15, full: 45))
        case .normal: .defaults
        case .relaxed: .init(left: .init(start: 25, full: 80), right: .init(start: 25, full: 80),
                             up: .init(start: 25, full: 70), down: .init(start: 30, full: 70))
        }
        return base.movingMonitor(from: .none, to: monitor)
    }

    public static func matching(_ angles: AngleSettings, monitor: MonitorSide) -> AnglePreset? {
        allCases.first { $0.angles(monitor: monitor) == angles }
    }
}

extension AngleSettings {
    public subscript(direction: Direction) -> AngleRange {
        get {
            switch direction {
            case .left: left
            case .right: right
            case .up: up
            case .down: down
            }
        }
        set {
            switch direction {
            case .left: left = newValue
            case .right: right = newValue
            case .up: up = newValue
            case .down: down = newValue
            }
        }
    }

    /// Takes the extra room off the old monitor's side and gives it to the new one.
    public func movingMonitor(from old: MonitorSide, to new: MonitorSide) -> AngleSettings {
        var result = self
        func shift(_ side: MonitorSide, _ degrees: Double) {
            guard let direction = side.direction else { return }
            let range = result[direction]
            result[direction] = AngleRange(start: range.start + degrees, full: range.full + degrees)
        }
        shift(old, -MonitorSide.extraDegrees)
        shift(new, MonitorSide.extraDegrees)
        return result
    }
}

extension AngleRange {
    /// Sets the fully hidden angle the user demonstrated, lowering the start if it is in the way.
    public mutating func captureFull(_ degrees: Double) {
        self = AngleRange(start: max(0, min(start, degrees - 10)), full: degrees)
    }
}

/// "Set by looking": waits for the head to be turned toward one direction and held there.
public struct LookCapture {
    private static let minimumTurn = 15.0
    private static let steadyDegrees = 3.0
    private static let holdSeconds = 1.5

    public let direction: Direction
    /// 0 until a turn is being held, then rising to 1.
    public private(set) var progress = 0.0
    private var anchor: (amount: Double, time: TimeInterval)?

    public init(direction: Direction) { self.direction = direction }

    /// Returns the captured angle, rounded to 5 degrees, once held long enough.
    public mutating func update(_ offset: HeadPose, at time: TimeInterval) -> Double? {
        let amount = direction.amount(of: offset)
        guard amount >= Self.minimumTurn else {
            anchor = nil
            progress = 0
            return nil
        }
        guard let anchor, abs(amount - anchor.amount) <= Self.steadyDegrees else {
            anchor = (amount, time)
            progress = 0
            return nil
        }
        progress = min(1, (time - anchor.time) / Self.holdSeconds)
        // Half a millisecond of slack for floating point sample times.
        guard time - anchor.time >= Self.holdSeconds - 0.0005 else { return nil }
        return min(120, (amount / 5).rounded() * 5)
    }
}
