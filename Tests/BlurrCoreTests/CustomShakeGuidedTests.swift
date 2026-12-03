import Foundation
import Testing
@testable import BlurrCore

// MARK: one custom setting

@Test func editingSwitchesToCustomAndKeepsIt() {
    var p = Preferences()
    #expect(p.selection == .normal)
    p.editAngles { $0.left.setFull(90) }
    #expect(p.selection == .custom)
    p.choose(.strict)
    #expect(p.selection == .strict)
    #expect(p.angles == AnglePreset.strict.angles(monitor: .none))
    p.chooseCustom()
    #expect(p.selection == .custom)
    #expect(p.angles.left.full == 90)
}

@Test func customRemembersItsMonitor() {
    var p = Preferences()
    p.chooseMonitor(.right)
    #expect(p.selection == .normal)
    p.editAngles { $0.up.setFull(30) }
    p.chooseMonitor(.none)
    p.choose(.relaxed)
    p.chooseMonitor(.left)
    p.chooseCustom()
    #expect(p.monitor == .none)
    #expect(p.angles.up.full == 30)
    #expect(p.angles.right == AngleSettings.defaults.right)
}

@Test func oldHandTunedAnglesBecomeCustom() {
    let name = "blurr-test-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    let range = #"{"start":10,"full":50}"#
    d.set(Data("""
    {"isOn":false,"style":"blur","angles":{"left":\(range),"right":\(range),"up":\(range),"down":\(range)}}
    """.utf8), forKey: "preferences")
    var p = PreferencesStore(defaults: d).load()
    #expect(p.selection == .custom)
    #expect(p.shakeToUnblur)
    p.choose(.normal)
    p.chooseCustom()
    #expect(p.angles.left == AngleRange(start: 10, full: 50))
}

// MARK: mouse shake

/// Moves the pointer through `points`, taking `leg` seconds between each, sampled every 10 ms.
private func move(_ d: inout ShakeDetector, _ points: [Double], leg: Double) -> Bool {
    var fired = false
    var time = 0.0
    for (a, b) in zip(points, points.dropFirst()) {
        let steps = Int(leg / 0.01)
        for i in 1...steps {
            time += 0.01
            if d.update(x: a + (b - a) * Double(i) / Double(steps), at: time) { fired = true }
        }
    }
    return fired
}

@Test func quickShakeIsDetected() {
    var d = ShakeDetector()
    #expect(move(&d, [0, 200, 0, 200, 0, 200], leg: 0.12))
}

@Test func ordinaryMovementIsNotAShake() {
    var straight = ShakeDetector()
    #expect(!move(&straight, [0, 2000], leg: 0.5))
    var thereAndBack = ShakeDetector()
    #expect(!move(&thereAndBack, [0, 600, 0], leg: 0.2))
    var jitter = ShakeDetector()
    #expect(!move(&jitter, [0, 20, 0, 20, 0, 20, 0, 20, 0], leg: 0.05))
    var slow = ShakeDetector()
    #expect(!move(&slow, [0, 200, 0, 200, 0, 200], leg: 0.8))
}

// MARK: finding the base again

@Test func sessionCanFindItsBaseAgain() {
    var s = Session(isOn: true, angles: .defaults)
    s.sample(turn(0), at: 0)
    s.setBaseNow()
    s.sample(turn(60), at: 0.1)
    #expect(s.targetStrength == 1)
    s.findBaseAgain()
    #expect(s.state == .findingBase)
    #expect(s.targetStrength == 0)
    for i in 2...12 { s.sample(turn(60), at: Double(i) / 10) }
    #expect(s.baseProgress > 0.4 && s.baseProgress < 0.6)
    for i in 13...23 { s.sample(turn(60), at: Double(i) / 10) }
    #expect(s.state == .tracking)
    #expect(s.targetStrength == 0)
}

// MARK: guided setup

private func feed(_ g: inout GuidedSetup, _ offset: HeadPose?, _ clock: inout Double, seconds: Double) {
    for _ in 0..<Int(seconds * 10) {
        clock += 0.1
        g.update(offset: offset, at: clock)
    }
}

@Test func guidedSetupWalksAllFourDirections() {
    var g = GuidedSetup()
    var t = 0.0
    feed(&g, nil, &t, seconds: 1)
    #expect(g.step == .faceScreen)
    let center = HeadPose(yaw: 0, pitch: 0)
    for (direction, pose) in [(Direction.left, HeadPose(yaw: 70, pitch: 0)), (.right, .init(yaw: -45, pitch: 0)),
                              (.up, .init(yaw: 0, pitch: 35)), (.down, .init(yaw: 0, pitch: -50))] {
        feed(&g, center, &t, seconds: 0.3)
        #expect(g.step == .turn(direction))
        feed(&g, pose, &t, seconds: 2)
    }
    #expect(g.step == .finished)
    let angles = g.applied(to: .defaults)
    #expect(angles.left.full == 70)
    #expect(angles.right.full == 45)
    #expect(angles.up.full == 35)
    #expect(angles.down.full == 50)
}

@Test func guidedSetupWaitsForTheHeadToComeBack() {
    var g = GuidedSetup()
    var t = 0.0
    feed(&g, .init(yaw: 0, pitch: 0), &t, seconds: 0.2)
    feed(&g, .init(yaw: 70, pitch: 0), &t, seconds: 2)
    feed(&g, .init(yaw: -45, pitch: 0), &t, seconds: 3)
    #expect(g.step == .comeBack)
}

@Test func guidedSetupTimesOut() {
    var g = GuidedSetup()
    var t = 0.0
    feed(&g, .init(yaw: 0, pitch: 0), &t, seconds: 0.2)
    #expect(!g.isTimedOut(at: t + 19))
    #expect(g.isTimedOut(at: t + 21))
}
