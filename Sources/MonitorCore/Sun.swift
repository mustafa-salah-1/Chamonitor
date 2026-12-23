import Foundation

public enum SunEvent: String, Codable, CaseIterable, Sendable {
    case sunrise, sunset
}

public struct Place: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double

    public init(_ name: String, _ latitude: Double, _ longitude: Double) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }

    public static let presets = [
        Place("Baghdad", 33.31, 44.37), Place("Basra", 30.51, 47.78),
        Place("Duhok", 36.87, 42.99), Place("Erbil", 36.19, 44.01),
        Place("Kirkuk", 35.47, 44.39), Place("Sulaymaniyah", 35.56, 45.43),
        Place("Berlin", 52.52, 13.41), Place("Dubai", 25.20, 55.27),
        Place("Istanbul", 41.01, 28.98), Place("London", 51.51, -0.13),
        Place("New York", 40.71, -74.01), Place("Stockholm", 59.33, 18.07),
    ]
}

public struct SunTimes: Equatable, Sendable {
    /// Minutes after local midnight.
    public let sunrise: Int
    public let sunset: Int

    /// Uses NOAA's approximation, good to a few minutes.
    /// Returns nil on days when the sun doesn't rise or set.
    public init?(on date: Date, at place: Place, calendar: Calendar = .current) {
        guard let day = calendar.ordinality(of: .day, in: .year, for: date) else { return nil }
        let g = 2 * Double.pi / 365 * (Double(day) - 0.5)
        let equation = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g)
            - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
        let tilt = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g) - 0.006758 * cos(2 * g)
            + 0.000907 * sin(2 * g) - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let latitude = place.latitude * .pi / 180
        // 90.833 degrees allows for the sun's size and the air bending its light.
        let c = cos(90.833 * .pi / 180) / (cos(latitude) * cos(tilt)) - tan(latitude) * tan(tilt)
        guard abs(c) <= 1 else { return nil }
        let half = acos(c) * 180 / .pi * 4
        let offset = Double(calendar.timeZone.secondsFromGMT(for: date)) / 60
        let noon = 720 - 4 * place.longitude - equation + offset
        func wrap(_ m: Double) -> Int { ((Int(m.rounded()) % 1440) + 1440) % 1440 }
        sunrise = wrap(noon - half)
        sunset = wrap(noon + half)
    }

    public func minute(of event: SunEvent) -> Int {
        event == .sunrise ? sunrise : sunset
    }
}
