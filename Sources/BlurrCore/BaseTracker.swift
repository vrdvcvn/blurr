import Foundation

/// Finds the "facing the screen" pose and lets it follow slow drift while the screen is clear.
public struct BaseTracker {
    private static let steadyDegrees = 3.0
    private static let steadySeconds = 2.0
    private static let driftTimeConstant = 30.0
    private static let longestStep = 0.5

    public private(set) var base: HeadPose?
    /// How far through the steady wait the head is, from 0 to 1.
    public private(set) var progress = 0.0
    private var anchor: (pose: HeadPose, time: TimeInterval)?
    private var lastTime: TimeInterval?

    public init() {}

    public mutating func reset() {
        base = nil
        progress = 0
        anchor = nil
        lastTime = nil
    }

    public mutating func setBase(_ pose: HeadPose) {
        base = pose
        anchor = nil
        lastTime = nil
    }

    /// Returns the offset from the base, or nil while the base is still being found.
    public mutating func update(_ pose: HeadPose, at time: TimeInterval, angles: AngleSettings) -> HeadPose? {
        let dt = min(Self.longestStep, max(0, time - (lastTime ?? time)))
        lastTime = time

        guard var current = base else {
            if let anchor, isSteady(pose, near: anchor.pose) {
                // Half a millisecond of slack for floating point sample times.
                progress = min(1, (time - anchor.time) / Self.steadySeconds)
                if time - anchor.time >= Self.steadySeconds - 0.0005 {
                    base = pose
                    self.anchor = nil
                    return pose.offset(from: pose)
                }
            } else {
                anchor = (pose, time)
                progress = 0
            }
            return nil
        }

        let offset = pose.offset(from: current)
        if strength(offset: offset, angles: angles) == 0 {
            let follow = 1 - exp(-dt / Self.driftTimeConstant)
            current.yaw = wrappedDegrees(current.yaw + offset.yaw * follow)
            current.pitch += offset.pitch * follow
            base = current
        }
        return pose.offset(from: current)
    }

    private func isSteady(_ pose: HeadPose, near other: HeadPose) -> Bool {
        let d = pose.offset(from: other)
        return abs(d.yaw) <= Self.steadyDegrees && abs(d.pitch) <= Self.steadyDegrees
    }
}
