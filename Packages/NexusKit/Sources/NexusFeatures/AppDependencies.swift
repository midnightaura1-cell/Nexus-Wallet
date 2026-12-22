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
    /// Reads through the given backend, or the public service if there is none.
    public let makeReader: @Sendable (BitcoinNetwork, BackendConnection?) -> any BlockchainReader
    public let priceReader: any PriceReader
    public let watchlist: any WatchlistRepository
    public let preferences: any PreferencesRepository
    public let cache: any HoldingCache
    /// Holds the wallet's recovery phrase and the access token of the backend.
    public let secureStore: any SecureStore
    public let authenticator: any UserAuthenticator

    public init(
        configuration: AppConfiguration,
        logger: any AppLogger,
        makeReader: @escaping @Sendable (BitcoinNetwork, BackendConnection?) -> any BlockchainReader,
        priceReader: any PriceReader,
        watchlist: any WatchlistRepository,
        preferences: any PreferencesRepository,
        cache: any HoldingCache,
        secureStore: any SecureStore,
        authenticator: any UserAuthenticator
    ) {
        self.configuration = configuration
        self.logger = logger
        self.makeReader = makeReader
        self.priceReader = priceReader
        self.watchlist = watchlist
        self.preferences = preferences
        self.cache = cache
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
            makeReader: { network, backend in
                if let backend {
                    BackendReader(network: network, connection: backend, client: client)
                } else {
                    EsploraReader(
                        network: network, mempoolSpace: configuration.blockchainServiceURL, client: client
                    )
                }
            },
            priceReader: MempoolSpacePriceReader(serviceURL: configuration.blockchainServiceURL, client: client),
            watchlist: persistence.watchlist,
            preferences: persistence.preferences,
            cache: persistence.cache,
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
            makeReader: { _, _ in OfflineReader() },
            priceReader: OfflineReader(),
            watchlist: persistence.watchlist,
            preferences: persistence.preferences,
            cache: persistence.cache,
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
    func chainStatus() async throws -> Observed<ChainStatus> { throw NetworkError.unreachable }
    func feeEstimates() async throws -> Observed<FeeEstimates> { throw NetworkError.unreachable }
    func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> {
        throw NetworkError.unreachable
    }
    func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]> {
        throw NetworkError.unreachable
    }
    func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> {
        throw NetworkError.unreachable
    }
    func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> {
        throw NetworkError.unreachable
    }
    func price(in currency: FiatCurrency) async throws -> Decimal { throw NetworkError.unreachable }
    func history(in currency: FiatCurrency) async throws -> [PricePoint] { throw NetworkError.unreachable }
}
#endif
