import Testing
@testable import BlurrCore

@Test func quaternionStoresComponents() {
    #expect(Quaternion(x: 0, y: 0, z: 0, w: 1).w == 1)
}
