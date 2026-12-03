import Foundation

/// Recognises the pointer being shaken from side to side: several quick, wide changes of direction.
public struct ShakeDetector {
    private static let minimumLeg = 60.0
    private static let reversalsNeeded = 4
    private static let window = 1.2

    private var extreme: Double?
    private var legStart = 0.0
    private var heading = 0.0
    private var reversals: [TimeInterval] = []

    public init() {}

    /// Feed the pointer's horizontal position; true once when a shake completes.
    public mutating func update(x: Double, at time: TimeInterval) -> Bool {
        guard let far = extreme else {
            extreme = x
            legStart = x
            return false
        }
        if heading == 0 {
            if abs(x - legStart) >= Self.minimumLeg {
                heading = x > legStart ? 1 : -1
                extreme = x
            }
        } else if (x - far) * heading > 0 {
            extreme = x
        } else if abs(x - far) >= Self.minimumLeg / 2 {
            if abs(far - legStart) >= Self.minimumLeg { reversals.append(time) }
            legStart = far
            extreme = x
            heading = -heading
        }
        reversals.removeAll { time - $0 > Self.window }
        guard reversals.count >= Self.reversalsNeeded else { return false }
        self = ShakeDetector()
        return true
    }
}
