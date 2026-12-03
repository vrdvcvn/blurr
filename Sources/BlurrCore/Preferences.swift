import Foundation

public enum Style: String, Codable {
    case blur, darken
}

public struct Preferences: Codable, Equatable {
    public var isOn = false
    public var style = Style.blur
    public var useBasicBlur = false
    public var angles = AngleSettings.defaults

    public init() {}
}

public struct PreferencesStore {
    private static let key = "preferences"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func load() -> Preferences {
        guard let data = defaults.data(forKey: Self.key),
              let saved = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        return saved
    }

    public func save(_ preferences: Preferences) {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
