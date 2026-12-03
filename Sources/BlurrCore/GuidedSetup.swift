import Foundation

/// Walks the user through showing, by looking, where each direction should be fully hidden.
public struct GuidedSetup {
    public enum Step: Equatable {
        case faceScreen, turn(Direction), comeBack, finished
    }

    private static let centerDegrees = 12.0
    private static let stepTimeout = 20.0

    public private(set) var step = Step.faceScreen
    private var remaining: [Direction] = [.left, .right, .up, .down]
    private var captured: [(Direction, Double)] = []
    private var look: LookCapture?
    private var stepStarted: TimeInterval?

    public init() {}

    public var progress: Double { look?.progress ?? 0 }

    /// The direction being asked for now, or next once the head is back.
    public var nextDirection: Direction? { remaining.first }

    public func isTimedOut(at time: TimeInterval) -> Bool {
        stepStarted.map { time - $0 > Self.stepTimeout } ?? false
    }

    /// `offset` is the head relative to the base, or nil while there is no base yet.
    public mutating func update(offset: HeadPose?, at time: TimeInterval) {
        if stepStarted == nil { stepStarted = time }
        guard let offset else { return }
        switch step {
        case .faceScreen:
            begin(.comeBack, at: time)
        case .comeBack:
            if abs(offset.yaw) < Self.centerDegrees && abs(offset.pitch) < Self.centerDegrees,
               let direction = remaining.first {
                look = LookCapture(direction: direction)
                begin(.turn(direction), at: time)
            }
        case .turn(let direction):
            guard let angle = look?.update(offset, at: time) else { return }
            captured.append((direction, angle))
            remaining.removeFirst()
            look = nil
            begin(remaining.isEmpty ? .finished : .comeBack, at: time)
        case .finished:
            break
        }
    }

    public func applied(to angles: AngleSettings) -> AngleSettings {
        var result = angles
        for (direction, angle) in captured { result[direction].captureFull(angle) }
        return result
    }

    private mutating func begin(_ next: Step, at time: TimeInterval) {
        step = next
        stepStarted = time
    }
}
