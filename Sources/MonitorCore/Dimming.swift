import Foundation

/// What software does to the picture, on top of the monitor's own settings.
public struct PictureTone: Equatable, Sendable {
    /// 0...100, where 100 is untouched.
    public var level: Double
    /// 0...100, where 0 is untouched and 100 is candle-like.
    public var warmth: Double

    public static let neutral = PictureTone(level: 100, warmth: 0)

    public init(level: Double, warmth: Double) {
        self.level = min(100, max(0, level))
        self.warmth = min(100, max(0, warmth))
    }

    /// The picture is never made darker than this, so the menu always stays readable.
    static let floor = 0.15

    /// Multipliers for each colour. Warmth lowers blue most and green a little.
    public var multipliers: (red: Float, green: Float, blue: Float) {
        let base = Self.floor + (1 - Self.floor) * level / 100
        let w = warmth / 100
        return (Float(base), Float(base * (1 - 0.29 * w)), Float(base * (1 - 0.58 * w)))
    }

    /// A point on the way to `target`. Progress runs from 0 to 1.
    public func moved(toward target: PictureTone, progress: Double) -> PictureTone {
        let p = min(1, max(0, progress))
        return PictureTone(level: level + (target.level - level) * p,
                           warmth: warmth + (target.warmth - warmth) * p)
    }
}
