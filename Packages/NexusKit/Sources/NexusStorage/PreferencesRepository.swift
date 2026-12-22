import Foundation
import NexusCore

public struct Preferences: Hashable, Sendable {
    public var network: BitcoinNetwork
    public var isAppLockEnabled: Bool
    public var lockDelay: LockDelay
    public var display: DisplayPreferences
    /// The NexusWallet backend to use, or `nil` for the public service.
    public var backendURL: URL?

    public init(
        network: BitcoinNetwork = .default,
        isAppLockEnabled: Bool = false,
        lockDelay: LockDelay = .immediately,
        display: DisplayPreferences = DisplayPreferences(),
        backendURL: URL? = nil
    ) {
        self.network = network
        self.isAppLockEnabled = isAppLockEnabled
        self.lockDelay = lockDelay
        self.display = display
        self.backendURL = backendURL
    }
}

/// How long the app may be in the background before App Lock engages, in seconds.
public enum LockDelay: Int, CaseIterable, Identifiable, Sendable {
    case immediately = 0, oneMinute = 60, fiveMinutes = 300

    public var id: Self { self }
    public var seconds: TimeInterval { TimeInterval(rawValue) }
}

/// Settings that only affect what is shown. Changing them needs no authentication.
public struct DisplayPreferences: Hashable, Sendable {
    public var currency: FiatCurrency
    public var unit: BitcoinUnit
    public var hidesAmounts: Bool
    /// Whether the app may download market prices.
    public var showsMarketPrices: Bool

    public init(
        currency: FiatCurrency = .usd,
        unit: BitcoinUnit = .bitcoin,
        hidesAmounts: Bool = false,
        showsMarketPrices: Bool = true
    ) {
        self.currency = currency
        self.unit = unit
        self.hidesAmounts = hidesAmounts
        self.showsMarketPrices = showsMarketPrices
    }
}

public protocol PreferencesRepository: Sendable {
    /// Returns the defaults if nothing has been saved.
    func load() async throws -> Preferences
    func save(_ preferences: Preferences) async throws
}
