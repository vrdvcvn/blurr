import Foundation

public enum Style: String, Codable {
    case blur, darken
}

public enum Selection: String, Codable {
    case strict, normal, relaxed, custom

    public var preset: AnglePreset? {
        switch self {
        case .strict: .strict
        case .normal: .normal
        case .relaxed: .relaxed
        case .custom: nil
        }
    }

    init(_ preset: AnglePreset) {
        switch preset {
        case .strict: self = .strict
        case .normal: self = .normal
        case .relaxed: self = .relaxed
        }
    }
}

/// The user's own setting, exactly as they last left it.
public struct CustomAngles: Codable, Equatable {
    public var angles: AngleSettings
    public var monitor: MonitorSide
}

public struct Preferences: Codable, Equatable {
    public var isOn = false
    public var style = Style.blur
    public var shakeToUnblur = true
    /// Identifies the startup of the Mac during which these were last used.
    public private(set) var bootSession: String?
    public private(set) var angles = AngleSettings.defaults
    public private(set) var monitor = MonitorSide.none
    public private(set) var selection = Selection.normal
    public private(set) var custom: CustomAngles?

    public init() {}

    /// After a restart Blurr comes up switched off.
    public mutating func adopt(bootSession current: String) {
        if let bootSession, bootSession != current { isOn = false }
        bootSession = current
    }

    public mutating func choose(_ preset: AnglePreset) {
        selection = Selection(preset)
        angles = preset.angles(monitor: monitor)
    }

    /// Returns to the custom setting; if there is none yet, the current angles become it.
    public mutating func chooseCustom() {
        if let custom {
            angles = custom.angles
            monitor = custom.monitor
        }
        selection = .custom
        rememberCustom()
    }

    public mutating func chooseMonitor(_ side: MonitorSide) {
        angles = selection.preset?.angles(monitor: side) ?? angles.movingMonitor(from: monitor, to: side)
        monitor = side
        rememberCustom()
    }

    /// Any hand adjustment makes the result the custom setting.
    public mutating func editAngles(_ edit: (inout AngleSettings) -> Void) {
        var changed = angles
        edit(&changed)
        guard changed != angles else { return }
        angles = changed
        selection = .custom
        rememberCustom()
    }

    private mutating func rememberCustom() {
        if selection == .custom { custom = CustomAngles(angles: angles, monitor: monitor) }
    }

    /// A setting added in a later version must not wipe the ones already saved.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isOn = try values.decodeIfPresent(Bool.self, forKey: .isOn) ?? false
        style = try values.decodeIfPresent(Style.self, forKey: .style) ?? .blur
        shakeToUnblur = try values.decodeIfPresent(Bool.self, forKey: .shakeToUnblur) ?? true
        bootSession = try values.decodeIfPresent(String.self, forKey: .bootSession)
        angles = try values.decodeIfPresent(AngleSettings.self, forKey: .angles) ?? .defaults
        monitor = try values.decodeIfPresent(MonitorSide.self, forKey: .monitor) ?? MonitorSide.none
        custom = try values.decodeIfPresent(CustomAngles.self, forKey: .custom)
        if let saved = try values.decodeIfPresent(Selection.self, forKey: .selection) {
            selection = saved
        } else {
            selection = AnglePreset.matching(angles, monitor: monitor).map(Selection.init) ?? .custom
            rememberCustom()
        }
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
