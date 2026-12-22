import NexusCore

public struct Preferences: Hashable, Sendable {
    public var network: BitcoinNetwork
    public var isAppLockEnabled: Bool

    public init(network: BitcoinNetwork = .default, isAppLockEnabled: Bool = false) {
        self.network = network
        self.isAppLockEnabled = isAppLockEnabled
    }
}

public protocol PreferencesRepository: Sendable {
    /// Returns the defaults if nothing has been saved.
    func load() async throws -> Preferences
    func save(_ preferences: Preferences) async throws
}
