import Foundation
import Testing
@testable import BlurrCore

@Test func presets() {
    #expect(AnglePreset.normal.angles(monitor: .none) == .defaults)
    #expect(AnglePreset.strict.angles(monitor: .none).down == AngleRange(start: 15, full: 45))
    #expect(AnglePreset.relaxed.angles(monitor: .none).left == AngleRange(start: 25, full: 80))
}

@Test func monitorLoosensOnlyItsSide() {
    let a = AnglePreset.normal.angles(monitor: .right)
    #expect(a.right == AngleRange(start: 35, full: 80))
    #expect(a.left == AngleRange(start: 15, full: 60))
}

@Test func movingTheMonitorKeepsCustomAngles() {
    var a = AngleSettings.defaults
    a.up = .init(start: 5, full: 30)
    let moved = a.movingMonitor(from: .none, to: .right).movingMonitor(from: .right, to: .left)
    #expect(moved.right == a.right)
    #expect(moved.left == AngleRange(start: 35, full: 80))
    #expect(moved.up == a.up)
}

@Test func presetIsRecognised() {
    #expect(AnglePreset.matching(.defaults, monitor: .none) == .normal)
    #expect(AnglePreset.matching(AnglePreset.strict.angles(monitor: .left), monitor: .left) == .strict)
    var a = AngleSettings.defaults
    a[.up] = .init(start: 5, full: 30)
    #expect(AnglePreset.matching(a, monitor: .none) == nil)
}

@Test func capturedFullPullsStartDown() {
    var r = AngleRange(start: 30, full: 60)
    r.captureFull(35)
    #expect(r == AngleRange(start: 25, full: 35))
    r.captureFull(90)
    #expect(r == AngleRange(start: 25, full: 90))
}

private func hold(_ c: inout LookCapture, _ offset: HeadPose, _ from: Double, _ to: Double) -> Double? {
    for i in Int((from * 10).rounded())...Int((to * 10).rounded()) {
        if let angle = c.update(offset, at: Double(i) / 10) { return angle }
    }
    return nil
}

@Test func captureWaitsForAHeldTurn() {
    var c = LookCapture(direction: .right)
    #expect(hold(&c, .init(yaw: 0, pitch: 0), 0, 5) == nil)
    #expect(c.progress == 0)
    #expect(hold(&c, .init(yaw: -48, pitch: 0), 5.1, 6.4) == nil)
    #expect(c.progress > 0.5)
    #expect(hold(&c, .init(yaw: -48, pitch: 0), 6.5, 7.0) == 50)
}

@Test func captureIgnoresTheOppositeDirectionAndMovement() {
    var c = LookCapture(direction: .up)
    #expect(hold(&c, .init(yaw: 0, pitch: -40), 0, 5) == nil)
    #expect(hold(&c, .init(yaw: 0, pitch: 30), 5.1, 6.0) == nil)
    #expect(hold(&c, .init(yaw: 0, pitch: 40), 6.1, 7.0) == nil)
    #expect(hold(&c, .init(yaw: 0, pitch: 40), 7.1, 8.0) == 40)
}

@Test func sessionReportsHeadOffset() {
    var s = Session(isOn: true, angles: .defaults)
    s.sample(turn(0), at: 0)
    #expect(s.headOffset == nil)
    s.setBaseNow()
    #expect(s.headOffset == HeadPose(yaw: 0, pitch: 0))
    s.sample(turn(30), at: 0.1)
    #expect(abs(s.headOffset!.yaw - 30) < 0.5)
    s.setOn(false)
    #expect(s.headOffset == nil)
}

@Test func settingsSavedBeforeMonitorChoiceSurvive() {
    let name = "blurr-test-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    let range = #"{"start":10,"full":50}"#
    d.set(Data("""
    {"isOn":true,"style":"darken","angles":{"left":\(range),"right":\(range),"up":\(range),"down":\(range)}}
    """.utf8), forKey: "preferences")
    let p = PreferencesStore(defaults: d).load()
    #expect(p.angles.left == AngleRange(start: 10, full: 50))
    #expect(p.monitor == .none)
}
