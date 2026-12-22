import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import NexusStorage

/// Every service the app uses, created once per launch and passed down.
/// Code receives what it needs from here instead of reaching for singletons,
/// so tests can swap in fakes.
public struct AppDependencies: Sendable {
    public let configuration: AppConfiguration
    public let logger: any AppLogger
    public let makeReader: @Sendable (BitcoinNetwork) -> any BlockchainReader
    public let priceReader: any PriceReader
    public let watchlist: any WatchlistRepository
    public let preferences: any PreferencesRepository
    /// Not used until a later phase has secrets to protect.
    public let secureStore: any SecureStore
    public let authenticator: any UserAuthenticator

    public init(
        configuration: AppConfiguration,
        logger: any AppLogger,
        makeReader: @escaping @Sendable (BitcoinNetwork) -> any BlockchainReader,
        priceReader: any PriceReader,
        watchlist: any WatchlistRepository,
        preferences: any PreferencesRepository,
        secureStore: any SecureStore,
        authenticator: any UserAuthenticator
    ) {
        self.configuration = configuration
        self.logger = logger
        self.makeReader = makeReader
        self.priceReader = priceReader
        self.watchlist = watchlist
        self.preferences = preferences
        self.secureStore = secureStore
        self.authenticator = authenticator
    }
}

#if canImport(SwiftData)
extension AppDependencies {
    /// Real network, database, Keychain and device authentication.
    public static func live(configuration: AppConfiguration) throws(AppError) -> AppDependencies {
        let logger = SystemLogger(subsystem: configuration.bundleIdentifier)
        let client = HTTPClient(configuration: configuration.network, logger: logger)
        let database = URL.applicationSupportDirectory.appending(path: "NexusWallet/NexusWallet.store")
        let persistence: Persistence
        do {
            persistence = try Persistence(.file(database))
        } catch {
            logger.log(LogEvent(.error, .storage, "Database could not be opened"))
            throw AppError(error)
        }
        return AppDependencies(
            configuration: configuration,
            logger: logger,
            makeReader: {
                MempoolSpaceReader(network: $0, serviceURL: configuration.blockchainServiceURL, client: client)
            },
            priceReader: MempoolSpacePriceReader(serviceURL: configuration.blockchainServiceURL, client: client),
            watchlist: persistence.watchlist,
            preferences: persistence.preferences,
            secureStore: KeychainSecureStore(service: configuration.bundleIdentifier),
            authenticator: DeviceOwnerAuthenticator()
        )
    }

    #if DEBUG
    /// For previews and UI tests: an empty in-memory database and no network.
    /// Contains no sample balances; blockchain screens show their error state.
    public static func offline(configuration: AppConfiguration) throws(AppError) -> AppDependencies {
        let persistence: Persistence
        do {
            persistence = try Persistence(.inMemory)
        } catch {
            throw AppError(error)
        }
        return AppDependencies(
            configuration: configuration,
            logger: SystemLogger(subsystem: configuration.bundleIdentifier),
            makeReader: { _ in OfflineReader() },
            priceReader: OfflineReader(),
            watchlist: persistence.watchlist,
            preferences: persistence.preferences,
            secureStore: InMemorySecureStore(),
            authenticator: DeviceOwnerAuthenticator()
        )
    }
    #endif
}
#endif

#if DEBUG
/// Behaves as if the device had no connection.
struct OfflineReader: BlockchainReader, PriceReader {
    func tipHeight() async throws -> Int { throw NetworkError.unreachable }
    func feeEstimates() async throws -> FeeEstimates { throw NetworkError.unreachable }
    func balance(of address: BitcoinAddress) async throws -> AddressBalance { throw NetworkError.unreachable }
    func recentTransactions(of address: BitcoinAddress) async throws -> [AddressTransaction] {
        throw NetworkError.unreachable
    }
    func price(in currency: FiatCurrency) async throws -> Decimal { throw NetworkError.unreachable }
    func history(in currency: FiatCurrency) async throws -> [PricePoint] { throw NetworkError.unreachable }
}
#endif
