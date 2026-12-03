/// Where hiding starts and where it is complete, in degrees from the base.
public struct AngleRange: Codable, Equatable {
    public private(set) var start: Double
    public private(set) var full: Double

    public init(start: Double, full: Double) {
        let s = Self.clampStart(start)
        self.start = s
        self.full = Self.clampFull(full, start: s)
    }

    /// Saved values go through the same limits as new ones.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(start: try values.decode(Double.self, forKey: .start),
                  full: try values.decode(Double.self, forKey: .full))
    }

    private enum CodingKeys: String, CodingKey { case start, full }

    public mutating func setStart(_ value: Double) {
        start = Self.clampStart(value)
        full = Self.clampFull(full, start: start)
    }

    public mutating func setFull(_ value: Double) {
        full = Self.clampFull(value, start: start)
    }

    private static func clampStart(_ v: Double) -> Double { v.isFinite ? min(60, max(0, v)) : 0 }
    private static func clampFull(_ v: Double, start: Double) -> Double {
        min(120, max(start + 10, v.isFinite ? v : 120))
    }

    func fraction(_ angle: Double) -> Double {
        min(1, max(0, (angle - start) / (full - start)))
    }
}

public struct AngleSettings: Codable, Equatable {
    public var left, right, up, down: AngleRange

    public static let defaults = AngleSettings(
        left: .init(start: 15, full: 60),
        right: .init(start: 15, full: 60),
        up: .init(start: 15, full: 60),
        down: .init(start: 20, full: 60))
}

/// 0 is a clear screen, 1 fully hidden. The curve ramps early so text gets hard to read before the full angle.
public func strength(offset: HeadPose, angles: AngleSettings) -> Double {
    let sideways = (offset.yaw >= 0 ? angles.left : angles.right).fraction(abs(offset.yaw))
    let vertical = (offset.pitch >= 0 ? angles.up : angles.down).fraction(abs(offset.pitch))
    let f = max(sideways, vertical)
    return 1 - (1 - f) * (1 - f)
}
