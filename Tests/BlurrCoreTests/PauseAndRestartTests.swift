import Foundation
import Testing
@testable import BlurrCore

/// Tracking with a base at 0 and the head turned fully away at t=0.1.
private func hiddenSession() -> Session {
    var s = Session(isOn: true, angles: .defaults)
    s.sample(turn(0), at: 0)
    s.setBaseNow()
    s.sample(turn(60), at: 0.1)
    return s
}

@Test func shakePausesHidingAndKeepsTheBase() {
    var s = hiddenSession()
    s.pauseHiding(for: 10, at: 0.2)
    #expect(s.targetStrength == 0)
    #expect(s.state == .tracking)
    s.sample(turn(60), at: 5)
    #expect(s.targetStrength == 0)
    s.sample(turn(60), at: 10.3)
    #expect(s.targetStrength == 1)
    s.sample(turn(0), at: 10.4)
    #expect(s.targetStrength == 0)
}

@Test func settingTheBaseEndsAPause() {
    var s = hiddenSession()
    s.pauseHiding(for: 10, at: 0.2)
    s.setBaseNow()
    s.sample(turn(0), at: 0.3)
    #expect(s.targetStrength == 1)
}

@Test func screenStaysClearUntilTheUserLooksBack() {
    var s = hiddenSession()
    s.holdClearUntilFacing()
    #expect(s.targetStrength == 0)
    s.sample(turn(60), at: 0.2)
    #expect(s.targetStrength == 0)
    s.sample(turn(0), at: 0.3)
    s.sample(turn(60), at: 0.4)
    #expect(s.targetStrength == 1)
}

@Test func blurrStartsOffAfterARestart() {
    var p = Preferences()
    p.isOn = true
    p.adopt(bootSession: "first")
    #expect(p.isOn)
    p.adopt(bootSession: "first")
    #expect(p.isOn)
    p.adopt(bootSession: "second")
    #expect(!p.isOn)
    #expect(p.bootSession == "second")
}

@Test func restartMarkerIsSaved() {
    let name = "blurr-test-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    var p = Preferences()
    p.adopt(bootSession: "abc")
    PreferencesStore(defaults: d).save(p)
    #expect(PreferencesStore(defaults: d).load().bootSession == "abc")
}
