import Foundation
import Testing
@testable import BlurrCore

func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
func turn(_ d: Double) -> Quaternion { let h = d * .pi / 360; return .init(x: 0, y: 0, z: sin(h), w: cos(h)) }
func nod(_ d: Double) -> Quaternion { let h = d * .pi / 360; return .init(x: sin(h), y: 0, z: 0, w: cos(h)) }

@Test func pose() {
    #expect(near(HeadPose(turn(30), previousYaw: 0)!.yaw, 30))
    #expect(near(HeadPose(nod(-30), previousYaw: 0)!.pitch, -30))
    #expect(HeadPose(nod(-89), previousYaw: 42)!.yaw == 42)
    #expect(HeadPose(.init(x: 0, y: 0, z: 0, w: 0), previousYaw: 0) == nil)
    #expect(HeadPose(.init(x: .nan, y: 0, z: 0, w: 1), previousYaw: 0) == nil)
}

/// Quaternions captured from real AirPods (docs/probe-results.md).
@Test func recordedPoses() {
    func p(_ x: Double, _ y: Double, _ z: Double, _ w: Double) -> HeadPose {
        HeadPose(.init(x: x, y: y, z: z, w: w), previousYaw: 0)!
    }
    let front = p(-0.37184, 0.10283, 0.14159, 0.91166)
    let left = p(-0.25517, 0.19595, 0.66609, 0.67292)
    let up = p(0.13792, 0.17331, 0.16006, 0.96194)
    let frontAgain = p(-0.36933, 0.09422, 0.10005, 0.91908)
    let tilt = p(-0.26999, -0.24015, 0.20825, 0.90888)
    #expect(left.offset(from: front).yaw > 20)
    #expect(up.offset(from: front).pitch > 20)
    #expect(abs(tilt.offset(from: frontAgain).yaw) < 15)
    #expect(abs(tilt.offset(from: frontAgain).pitch) < 15)
}

@Test func wrap() {
    #expect(near(HeadPose(yaw: -170, pitch: 0).offset(from: .init(yaw: 170, pitch: 0)).yaw, 20))
}

@Test func baseLookingDown() {
    #expect(near(HeadPose(yaw: 0, pitch: -30).offset(from: .init(yaw: 0, pitch: -30)).pitch, 0))
}

@Test func mapping() {
    func s(_ y: Double, _ p: Double) -> Double { strength(offset: .init(yaw: y, pitch: p), angles: .defaults) }
    #expect(s(15, 0) == 0)
    #expect(near(s(37.5, 0), 0.75))
    #expect(near(s(-37.5, 0), 0.75))
    #expect(s(60, 0) == 1)
    #expect(s(180, 0) == 1)
    #expect(s(0, 60) == 1)
    #expect(s(0, -20) == 0)
    #expect(near(s(0, -40), 0.75))
    #expect(near(s(20, -40), 0.75))
}

@Test func oneSideLoosened() {
    var a = AngleSettings.defaults
    a.right = .init(start: 30, full: 75)
    #expect(strength(offset: .init(yaw: -30, pitch: 0), angles: a) == 0)
    #expect(strength(offset: .init(yaw: 30, pitch: 0), angles: a) > 0)
}

@Test func limits() {
    var r = AngleRange(start: 15, full: 60)
    r.setStart(60); #expect(r.full == 70)
    r.setFull(10); #expect(r.full == 70)
    r.setStart(-5); #expect(r.start == 0)
    r.setFull(500); #expect(r.full == 120)
}
