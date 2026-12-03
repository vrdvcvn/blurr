import Foundation

public enum Style: String, Codable {
    case blur, darken
}

public struct Preferences: Codable, Equatable {
    public var isOn = false
    public var style = Style.blur
    public var angles = AngleSettings.defaults
    public var monitor = MonitorSide.none

    public init() {}

    /// A setting added in a later version must not wipe the ones already saved.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        style = try values.decodeIfPresent(Style.self, forKey: .style) ?? .blur
        angles = try values.decodeIfPresent(AngleSettings.self, forKey: .angles) ?? .defaults
        monitor = try values.decodeIfPresent(MonitorSide.self, forKey: .monitor) ?? MonitorSide.none
    }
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
