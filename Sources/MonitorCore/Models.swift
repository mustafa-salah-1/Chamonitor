import Foundation

/// A named set of monitor settings. A nil value means "leave it as it is".
public struct Profile: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var icon: String
    public var brightness: Int?
    public var contrast: Int?
    public var volume: Int?
    public var input: Int?
    /// How warm the picture is, 0...100. Unlike the others, nil means 0, so a warm
    /// profile never leaks into the next one.
    public var warmth: Int?

    public init(id: UUID = UUID(), name: String, icon: String = "display",
                brightness: Int? = nil, contrast: Int? = nil,
                volume: Int? = nil, input: Int? = nil, warmth: Int? = nil) {
        self.id = id
        self.name = name
        self.icon = icon
        self.brightness = brightness
        self.contrast = contrast
        self.volume = volume
        self.input = input
        self.warmth = warmth
    }
}

/// Switches to a profile at a time of day.
public struct ScheduleRule: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    /// Minutes after midnight, 0...1439.
    public var minute: Int
    public var profileID: UUID
    /// If set, the rule starts at sunrise or sunset instead of at `minute`.
    public var sun: SunEvent?

    public init(id: UUID = UUID(), minute: Int, profileID: UUID, sun: SunEvent? = nil) {
        self.id = id
        self.minute = minute
        self.profileID = profileID
        self.sun = sun
    }
}

public struct Config: Codable, Equatable, Sendable {
    public var profiles: [Profile]
    public var rules: [ScheduleRule]
    public var scheduleEnabled: Bool
    /// UUID or list number of the monitor. nil means the first external monitor.
    public var display: String?
    public var appRules: [AppRule]
    /// Where to work out sunrise and sunset for.
    public var place: Place?
    /// Keeps the monitor at the same brightness as the laptop's own screen.
    public var followLaptop: Bool

    public init(profiles: [Profile], rules: [ScheduleRule] = [],
                scheduleEnabled: Bool = false, display: String? = nil,
                appRules: [AppRule] = [], place: Place? = nil,
                followLaptop: Bool = false) {
        self.profiles = profiles
        self.rules = rules
        self.scheduleEnabled = scheduleEnabled
        self.display = display
        self.appRules = appRules
        self.place = place
        self.followLaptop = followLaptop
    }

    /// Written by hand so files from older versions, without app rules, still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profiles = try c.decode([Profile].self, forKey: .profiles)
        rules = try c.decode([ScheduleRule].self, forKey: .rules)
        scheduleEnabled = try c.decode(Bool.self, forKey: .scheduleEnabled)
        display = try c.decodeIfPresent(String.self, forKey: .display)
        appRules = try c.decodeIfPresent([AppRule].self, forKey: .appRules) ?? []
        place = try c.decodeIfPresent(Place.self, forKey: .place)
        followLaptop = try c.decodeIfPresent(Bool.self, forKey: .followLaptop) ?? false
    }

    public static var starter: Config {
        let coding = Profile(name: "Coding", icon: "chevron.left.forwardslash.chevron.right",
                             brightness: 60, contrast: 50)
        let movie = Profile(name: "Movie", icon: "film", brightness: 80, contrast: 60, volume: 60)
        let night = Profile(name: "Night", icon: "moon", brightness: 15, contrast: 45, volume: 20, warmth: 60)
        return Config(profiles: [coding, movie, night],
                      rules: [ScheduleRule(minute: 8 * 60, profileID: coding.id),
                              ScheduleRule(minute: 21 * 60, profileID: night.id)])
    }
}

public enum Schedule {
    /// The rule in force at `minute`: the latest one already started today,
    /// or the last rule of the previous day if none has.
    public static func activeRule(in rules: [ScheduleRule], at minute: Int, sun: SunTimes? = nil) -> ScheduleRule? {
        // Sunrise and sunset rules can't run without a place, so they are left out.
        let timed = rules.compactMap { rule -> (start: Int, rule: ScheduleRule)? in
            guard let event = rule.sun else { return (rule.minute, rule) }
            return sun.map { ($0.minute(of: event), rule) }
        }.sorted { $0.start < $1.start }
        return (timed.last { $0.start <= minute } ?? timed.last)?.rule
    }

    public static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

public struct ConfigStore {
    public let url: URL

    public init(url: URL) { self.url = url }

    /// Returns the starter config if there is no file yet. Throws if the file is damaged,
    /// so a broken file is never silently overwritten.
    public func load() throws -> Config {
        guard FileManager.default.fileExists(atPath: url.path) else { return .starter }
        return try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
    }

    public func save(_ config: Config) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }
}
