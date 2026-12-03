import Foundation

public struct Quaternion: Equatable {
    public var x, y, z, w: Double

    public init(x: Double, y: Double, z: Double, w: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }
}

/// Where the head points, in degrees. Yaw is positive to the left, pitch positive upward.
public struct HeadPose: Equatable {
    public var yaw: Double
    public var pitch: Double

    public init(yaw: Double, pitch: Double) {
        self.yaw = yaw
        self.pitch = pitch
    }

    /// Nil when the sample is unusable. Near vertical, heading is meaningless, so `previousYaw` is kept.
    public init?(_ q: Quaternion, previousYaw: Double) {
        let length = (q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w).squareRoot()
        guard length.isFinite, length > 0.001 else { return nil }
        let x = q.x / length, y = q.y / length, z = q.z / length, w = q.w / length

        // The device's forward axis (0, 1, 0) rotated into the z-up reference frame.
        let fx = 2 * (x * y - w * z)
        let fy = 1 - 2 * (x * x + z * z)
        let fz = 2 * (y * z + w * x)

        pitch = asin(min(1, max(-1, fz))) * 180 / .pi
        yaw = abs(pitch) > 80 ? previousYaw : atan2(-fx, fy) * 180 / .pi
    }

    public func offset(from base: HeadPose) -> HeadPose {
        HeadPose(yaw: wrappedDegrees(yaw - base.yaw), pitch: pitch - base.pitch)
    }
}

/// Wraps to (-180, 180].
func wrappedDegrees(_ degrees: Double) -> Double {
    let r = degrees.remainder(dividingBy: 360)
    return r <= -180 ? r + 360 : r
}
