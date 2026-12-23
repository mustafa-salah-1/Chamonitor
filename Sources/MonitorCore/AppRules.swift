import Foundation

/// Uses a profile while a certain app is in front.
public struct AppRule: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var bundleID: String
    public var name: String
    public var profileID: UUID

    public init(id: UUID = UUID(), bundleID: String, name: String, profileID: UUID) {
        self.id = id
        self.bundleID = bundleID
        self.name = name
        self.profileID = profileID
    }
}

/// Decides what to do as the user moves between apps.
public struct AppSwitcher: Sendable {
    public enum Decision: Equatable, Sendable {
        case nothing
        /// `remember` asks for the present settings to be kept, to bring back later.
        case use(profileID: UUID, remember: Bool)
        case bringBack
    }

    private var current: AppRule?
    /// True while remembered settings are waiting to be brought back.
    public private(set) var isHolding = false

    public init() {}

    public mutating func activated(_ bundleID: String?, rules: [AppRule]) -> Decision {
        if let rule = rules.first(where: { $0.bundleID == bundleID }) {
            if rule == current { return .nothing }
            let remember = !isHolding
            current = rule
            isHolding = true
            return .use(profileID: rule.profileID, remember: remember)
        }
        current = nil
        guard isHolding else { return .nothing }
        isHolding = false
        return .bringBack
    }

    /// A choice made by hand stays, even after leaving the app.
    public mutating func choseByHand() { isHolding = false }
}
