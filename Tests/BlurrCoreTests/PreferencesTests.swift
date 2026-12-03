import Foundation
import Testing
@testable import BlurrCore

private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
    let name = "blurr-test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    try body(defaults)
}

@Test func emptyGivesDefaults() {
    withDefaults { d in
        let p = PreferencesStore(defaults: d).load()
        #expect(p == Preferences())
        #expect(!p.isOn)
        #expect(p.style == .blur)
        #expect(p.angles == .defaults)
    }
}

@Test func roundTrip() {
    withDefaults { d in
        var p = Preferences()
        p.isOn = true
        p.style = .darken
        p.editAngles { $0.right = .init(start: 30, full: 75) }
        PreferencesStore(defaults: d).save(p)
        #expect(PreferencesStore(defaults: d).load() == p)
    }
}

@Test func garbageGivesDefaults() {
    withDefaults { d in
        d.set(Data("nope".utf8), forKey: "preferences")
        #expect(PreferencesStore(defaults: d).load() == Preferences())
    }
}

@Test func outOfRangeIsClamped() {
    withDefaults { d in
        let range = #"{"start":15,"full":60}"#
        let json = """
        {"isOn":true,"style":"blur","useBasicBlur":false,
         "angles":{"left":{"start":200,"full":5},"right":\(range),"up":\(range),"down":\(range)}}
        """
        d.set(Data(json.utf8), forKey: "preferences")
        let p = PreferencesStore(defaults: d).load()
        #expect(p.isOn)
        #expect(p.angles.left.start == 60)
        #expect(p.angles.left.full == 70)
    }
}

@Test func settingsWithoutBasicBlurFlagLoad() {
    withDefaults { d in
        let range = #"{"start":15,"full":60}"#
        let json = """
        {"isOn":true,"style":"darken",
         "angles":{"left":\(range),"right":\(range),"up":\(range),"down":\(range)}}
        """
        d.set(Data(json.utf8), forKey: "preferences")
        let p = PreferencesStore(defaults: d).load()
        #expect(p.isOn)
        #expect(p.style == .darken)
    }
}
