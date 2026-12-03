import Foundation

/// Removes jitter while still reaching a new target within about a third of a second.
public struct StrengthSmoother {
    private static let timeConstant = 0.08
    private static let snapDistance = 0.03

    public private(set) var value = 0.0

    public init() {}

    public mutating func step(toward target: Double, dt: Double) -> Double {
        value += (target - value) * (1 - exp(-max(0, dt) / Self.timeConstant))
        if abs(target - value) < Self.snapDistance { value = target }
        return value
    }

    public mutating func reset() { value = 0 }
}
