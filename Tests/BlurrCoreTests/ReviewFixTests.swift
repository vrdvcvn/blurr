import Foundation
import Testing
@testable import BlurrCore

@Test func monitorRoundTripLeavesCustomAnglesAlone() {
    var p = Preferences()
    p.editAngles { $0.left = .init(start: 50, full: 110) }
    let mine = p.angles
    p.chooseMonitor(.left)
    p.chooseMonitor(.none)
    #expect(p.angles == mine)
    p.chooseMonitor(.left)
    p.chooseMonitor(.right)
    p.choose(.strict)
    p.chooseMonitor(.none)
    p.chooseCustom()
    p.chooseMonitor(.none)
    #expect(p.angles == mine)
}

@Test func monitorRoundTripSurvivesQuitting() {
    let name = "blurr-test-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    var p = Preferences()
    p.editAngles { $0.left = .init(start: 50, full: 110) }
    let mine = p.angles
    p.chooseMonitor(.left)
    PreferencesStore(defaults: d).save(p)
    var loaded = PreferencesStore(defaults: d).load()
    loaded.chooseMonitor(.none)
    #expect(loaded.angles == mine)
}

@Test func abandonedSetupSwitchesBackOff() {
    var s = Session(isOn: false, angles: .defaults)
    s.startSetup()
    #expect(s.isOn)
    s.abandonSetup()
    #expect(!s.isOn)
}

@Test func abandonedSetupKeepsBlurrOnIfItWas() {
    var s = Session(isOn: true, angles: .defaults)
    s.startSetup()
    s.abandonSetup()
    #expect(s.isOn)
}

@Test func finishedSetupStaysOn() {
    var s = Session(isOn: false, angles: .defaults)
    s.startSetup()
    s.completeSetup()
    s.abandonSetup()
    #expect(s.isOn)
}

@Test func switchingOnByHandDuringSetupIsRespected() {
    var s = Session(isOn: false, angles: .defaults)
    s.startSetup()
    s.setOn(false)
    s.setOn(true)
    s.abandonSetup()
    #expect(s.isOn)
}

private func withTwoDomains(_ body: (UserDefaults, UserDefaults) -> Void) {
    let names = [0, 1].map { _ in "blurr-test-\(UUID().uuidString)" }
    let domains = names.map { UserDefaults(suiteName: $0)! }
    defer { zip(domains, names).forEach { $0.removePersistentDomain(forName: $1) } }
    body(domains[0], domains[1])
}

@Test func settingsFromTheOldIdentifierCarryOver() {
    withTwoDomains { old, new in
        var p = Preferences()
        p.style = .darken
        PreferencesStore(defaults: old).save(p)
        PreferencesStore(defaults: new).adopt(from: old)
        #expect(PreferencesStore(defaults: new).load().style == .darken)
    }
}

@Test func oldSettingsNeverReplaceNewerOnes() {
    withTwoDomains { old, new in
        var p = Preferences()
        p.style = .darken
        PreferencesStore(defaults: old).save(p)
        PreferencesStore(defaults: new).save(Preferences())
        PreferencesStore(defaults: new).adopt(from: old)
        #expect(PreferencesStore(defaults: new).load().style == .blur)
    }
}

@Test func onlyANewUserIsWelcomed() {
    #expect(!Preferences().welcomed)
    let name = "blurr-test-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    d.set(Data(#"{"isOn":false,"style":"blur"}"#.utf8), forKey: "preferences")
    #expect(PreferencesStore(defaults: d).load().welcomed)
}
