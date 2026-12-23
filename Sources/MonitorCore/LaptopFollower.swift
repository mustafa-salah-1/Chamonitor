/// Decides when the monitor needs a new brightness to match the laptop's own screen.
public struct LaptopFollower: Sendable {
    private var level: Int?
    private var display: String?

    public init() {}

    /// Takes the laptop's brightness, 0...1, or nil if its screen is off or closed.
    /// Returns the level to send, 0...100, or nil if nothing changed.
    public mutating func next(_ brightness: Float?, display: String?) -> Int? {
        guard let brightness, brightness.isFinite else { return nil }
        let new = Int((min(1, max(0, brightness)) * 100).rounded())
        if new == level, display == self.display { return nil }
        level = new
        self.display = display
        return new
    }

    /// Forgets what was sent, so the next level is sent again.
    public mutating func reset() { level = nil }
}
