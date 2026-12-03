import Foundation
import Testing
@testable import BlurrCore

/// Feeds one pose every 0.1 s over `from...to`, returning the last offset.
@discardableResult
private func hold(_ t: inout BaseTracker, _ pose: HeadPose, _ from: Double, _ to: Double) -> HeadPose? {
    var last: HeadPose?
    for i in Int((from * 10).rounded())...Int((to * 10).rounded()) {
        last = t.update(pose, at: Double(i) / 10, angles: .defaults)
    }
    return last
}

@Test func findsBaseAfterTwoSteadySeconds() {
    var t = BaseTracker()
    let pose = HeadPose(yaw: 10, pitch: -30)
    #expect(hold(&t, pose, 0, 1.9) == nil)
    #expect(t.base == nil)
    hold(&t, pose, 2.0, 2.1)
    #expect(t.base == pose)
}

@Test func movementRestartsTheWait() {
    var t = BaseTracker()
    hold(&t, .init(yaw: 0, pitch: 0), 0, 1.5)
    #expect(hold(&t, .init(yaw: 20, pitch: 0), 1.6, 3.0) == nil)
    #expect(hold(&t, .init(yaw: 20, pitch: 0), 3.1, 3.7) != nil)
}

@Test func setBaseIsImmediate() {
    var t = BaseTracker()
    t.setBase(.init(yaw: 5, pitch: -10))
    let offset = t.update(.init(yaw: 5, pitch: -10), at: 0, angles: .defaults)
    #expect(offset == HeadPose(yaw: 0, pitch: 0))
}

@Test func driftFollowsWhileClear() {
    var t = BaseTracker()
    t.setBase(.init(yaw: 0, pitch: 0))
    hold(&t, .init(yaw: 10, pitch: 0), 0, 30)
    #expect(t.base!.yaw > 6.0 && t.base!.yaw < 6.6)
}

@Test func driftFrozenWhileHiding() {
    var t = BaseTracker()
    t.setBase(.init(yaw: 0, pitch: 0))
    hold(&t, .init(yaw: 40, pitch: 0), 0, 300)
    #expect(t.base!.yaw == 0)
}

@Test func stallDoesNotJump() {
    var t = BaseTracker()
    t.setBase(.init(yaw: 0, pitch: 0))
    _ = t.update(.init(yaw: 0, pitch: 0), at: 0, angles: .defaults)
    _ = t.update(.init(yaw: 10, pitch: 0), at: 600, angles: .defaults)
    #expect(t.base!.yaw < 0.2)
}

@Test func driftAcrossWrap() {
    var t = BaseTracker()
    t.setBase(.init(yaw: 179, pitch: 0))
    hold(&t, .init(yaw: -175, pitch: 0), 0, 30)
    #expect(t.base!.yaw > -178 && t.base!.yaw < -176)
}
