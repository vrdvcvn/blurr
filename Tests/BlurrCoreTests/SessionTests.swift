import Foundation
import Testing
@testable import BlurrCore

/// Samples a head yaw every 0.1 s over `from...to`.
private func feed(_ s: inout Session, _ yaw: Double, _ from: Double, _ to: Double) {
    for i in Int((from * 10).rounded())...Int((to * 10).rounded()) {
        s.sample(turn(yaw), at: Double(i) / 10)
    }
}

/// A session that is tracking with the screen fully hidden; last sample at t=3.
private func hidden() -> Session {
    var s = Session(isOn: true, angles: .defaults)
    feed(&s, 0, 0, 2.5)
    feed(&s, 60, 2.6, 3.0)
    return s
}

@Test func startsOff() {
    let s = Session(isOn: false, angles: .defaults)
    #expect(s.state == .off)
    #expect(!s.wantsMotion)
    #expect(s.targetStrength == 0)
}

@Test func onThenSamplesThenTracking() {
    var s = Session(isOn: false, angles: .defaults)
    s.setOn(true)
    #expect(s.state == .waitingForAirPods)
    s.sample(turn(0), at: 0)
    #expect(s.state == .findingBase)
    feed(&s, 0, 0.1, 2.1)
    #expect(s.state == .tracking)
    s.sample(turn(60), at: 2.2)
    #expect(s.targetStrength == 1)
}

@Test func disconnectClearsAndReconnectRefinds() {
    var s = hidden()
    #expect(s.targetStrength == 1)
    s.setConnected(false)
    #expect(s.targetStrength == 0)
    #expect(s.state == .waitingForAirPods)
    #expect(!s.wantsMotion)
    s.setConnected(true)
    s.sample(turn(60), at: 4)
    #expect(s.state == .findingBase)
}

@Test func staleAfterOneSecond() {
    var s = hidden()
    s.tick(at: 3.9)
    #expect(s.state == .tracking)
    s.tick(at: 4.1)
    #expect(s.state == .waitingForAirPods)
    #expect(s.targetStrength == 0)
    #expect(!s.isReceiving)
    #expect(s.wantsMotion)
}

@Test func suspensionsStack() {
    var s = hidden()
    s.setSuspended(.screenLocked, true)
    s.setSuspended(.displaySleep, true)
    #expect(s.targetStrength == 0)
    s.setSuspended(.screenLocked, false)
    #expect(!s.wantsMotion)
    s.setSuspended(.displaySleep, false)
    #expect(s.wantsMotion)
}

@Test func missingConnectCallbackCannotStall() {
    var s = hidden()
    s.setConnected(false)
    s.setOn(false)
    s.setOn(true)
    #expect(s.wantsMotion)
    s.setSuspended(.systemSleep, true)
    s.setConnected(false)
    s.setSuspended(.systemSleep, false)
    #expect(s.wantsMotion)
}

@Test func offWhileHiddenIgnoresLateSample() {
    var s = hidden()
    s.setOn(false)
    s.sample(turn(60), at: 3.1)
    #expect(s.state == .off)
    #expect(s.targetStrength == 0)
}

@Test func badSampleIgnored() {
    var s = hidden()
    s.sample(.init(x: 0, y: 0, z: 0, w: 0), at: 3.1)
    s.sample(.init(x: .nan, y: 0, z: 0, w: 1), at: 3.2)
    #expect(s.state == .tracking)
    #expect(s.targetStrength == 1)
}

@Test func setBaseNow() {
    var s = Session(isOn: true, angles: .defaults)
    s.setBaseNow()
    #expect(s.state == .waitingForAirPods)
    s.sample(turn(40), at: 0)
    s.setBaseNow()
    #expect(s.state == .tracking)
    s.sample(turn(40), at: 0.1)
    #expect(s.targetStrength == 0)
    s.setOn(false)
    s.setBaseNow()
    #expect(s.state == .off)
}

@Test func denied() {
    var s = hidden()
    s.setAccessDenied(true)
    #expect(s.state == .accessDenied)
    #expect(!s.wantsMotion)
    #expect(s.targetStrength == 0)
}

@Test func statusLines() {
    #expect(SessionState.off.statusLine == "Off")
    #expect(SessionState.waitingForAirPods.statusLine == "Waiting for AirPods")
    #expect(SessionState.findingBase.statusLine == "Look at your screen and hold still")
    #expect(SessionState.tracking.statusLine == "Tracking")
    #expect(SessionState.accessDenied.statusLine == "Motion access needed")
}

@Test func smoother() {
    var s = StrengthSmoother()
    #expect(s.step(toward: 1, dt: 0.04) > 0)
    #expect(s.value < 1)
    for _ in 0..<7 { _ = s.step(toward: 1, dt: 0.04) }
    #expect(s.value == 1)
    s.reset()
    #expect(s.value == 0)
}
