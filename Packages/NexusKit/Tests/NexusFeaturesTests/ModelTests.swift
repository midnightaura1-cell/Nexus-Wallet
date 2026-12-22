import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import NexusStorage
import Testing
@testable import NexusFeatures

private struct StubAuthenticator: UserAuthenticator {
    let error: AuthenticationError?
    func authenticate(reason: String) async throws(AuthenticationError) {
        if let error { throw error }
    }
}

private struct FailingReader: BlockchainReader {
    let error: any Error & Sendable
    func chainStatus() async throws -> Observed<ChainStatus> { throw error }
    func feeEstimates() async throws -> Observed<FeeEstimates> { throw error }
    func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> { throw error }
    func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]> { throw error }
    func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> { throw error }
    func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> { throw error }
}

private actor FakePreferences: PreferencesRepository {
    private var saved: Preferences
    private let loadError: StorageError?

    init(_ saved: Preferences, loadError: StorageError?) {
        self.saved = saved
        self.loadError = loadError
    }

    func load() throws -> Preferences {
        if let loadError { throw loadError }
        return saved
    }

    func save(_ preferences: Preferences) { saved = preferences }
}

private actor FakeWatchlist: WatchlistRepository {
    private var saved: [WatchedAddress] = []

    func addresses(on network: BitcoinNetwork) -> [WatchedAddress] { saved.filter { $0.network == network } }
    func add(_ address: WatchedAddress) { saved.append(address) }
    func remove(id: WatchedAddress.ID) { saved.removeAll { $0.id == id } }
}

/// Answers only through a backend that was given the right token.
private struct TokenReader: BlockchainReader {
    let connection: BackendConnection?
    func chainStatus() async throws -> Observed<ChainStatus> {
        guard connection?.accessToken?.reveal() == "good" else { throw NetworkError.unauthorized }
        let block = ChainStatus.Block(height: 1, hash: BitcoinNetwork.testnet4.genesisHash, time: .now)
        return Observed(
            ChainStatus(latestBlock: block, sync: .synced, progress: 1, mempool: nil),
            network: .testnet4, source: "test"
        )
    }
    func feeEstimates() async throws -> Observed<FeeEstimates> { throw NetworkError.notFound }
    func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> { throw NetworkError.notFound }
    func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]> {
        throw NetworkError.notFound
    }
    func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> { throw NetworkError.notFound }
    func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> { throw NetworkError.notFound }
}

/// Like the Keychain in a build without a signing team.
private struct UnsignedStore: SecureStore {
    func secret(for key: SecureStoreKey) async throws -> Sensitive<Data>? { throw SecureStoreError.missingEntitlement }
    func save(_ secret: Sensitive<Data>, for key: SecureStoreKey) async throws {
        throw SecureStoreError.missingEntitlement
    }
    func remove(_ key: SecureStoreKey) async throws { throw SecureStoreError.missingEntitlement }
}

@MainActor
private func makeApp(
    preferences: Preferences = Preferences(),
    loadError: StorageError? = nil,
    authenticationError: AuthenticationError? = nil,
    secureStore: any SecureStore = InMemorySecureStore(),
    makeReader: @escaping @Sendable (BitcoinNetwork, BackendConnection?) -> any BlockchainReader = { _, _ in
        FailingReader(error: NetworkError.unreachable)
    }
) throws -> AppModel {
    AppModel(dependencies: AppDependencies(
        configuration: try AppConfiguration(info: ["CFBundleIdentifier": "test"]),
        logger: SilentLogger(),
        makeReader: makeReader,
        priceReader: OfflineReader(),
        watchlist: FakeWatchlist(),
        preferences: FakePreferences(preferences, loadError: loadError),
        cache: FakeCache(),
        secureStore: secureStore,
        authenticator: StubAuthenticator(error: authenticationError)
    ))
}

@MainActor
@Suite struct AppModelTests {
    @Test func opensDirectlyWithoutAppLock() async throws {
        let app = try makeApp()
        #expect(app.lockState == .starting)
        await app.start()
        #expect(app.lockState == .unlocked)
        app.didLeave()
        #expect(app.lockState == .unlocked)
    }

    @Test func locksAndUnlocks() async throws {
        let app = try makeApp(preferences: Preferences(isAppLockEnabled: true))
        await app.start()
        #expect(app.lockState == .locked)
        await app.unlock()
        #expect(app.lockState == .unlocked)
        app.didLeave()
        #expect(app.lockState == .locked)
    }

    @Test func lockDelayCountsTimeAway() async throws {
        let app = try makeApp(preferences: Preferences(isAppLockEnabled: true, lockDelay: .oneMinute))
        await app.start()
        await app.unlock()
        let start = Date.now

        app.didLeave(at: start)
        app.didReturn(at: start.addingTimeInterval(59))
        #expect(app.lockState == .unlocked)

        app.didLeave(at: start)
        app.didLeave(at: start.addingTimeInterval(50)) // A second signal must not restart the clock.
        app.didReturn(at: start.addingTimeInterval(60))
        #expect(app.lockState == .locked)

        await app.unlock()
        app.didLeave(at: start)
        app.didReturn(at: start.addingTimeInterval(-10))
        #expect(app.lockState == .locked)
    }

    @Test func lockDelayNeedsAuthenticationButDisplayDoesNot() async throws {
        let app = try makeApp(
            preferences: Preferences(isAppLockEnabled: true), authenticationError: .failed
        )
        await app.start()
        await app.setLockDelay(.fiveMinutes)
        #expect(app.preferences.lockDelay == .immediately)
        await app.updateDisplay { $0.hidesAmounts = true }
        #expect(app.preferences.display.hidesAmounts)
    }

    @Test func staysLockedWhenAuthenticationFails() async throws {
        let app = try makeApp(
            preferences: Preferences(isAppLockEnabled: true), authenticationError: .failed
        )
        await app.start()
        await app.unlock()
        #expect(app.lockState == .locked)
        #expect(app.errorMessage != nil)
    }

    @Test func unreadablePreferencesFailClosed() async throws {
        let app = try makeApp(loadError: .unreadable)
        await app.start()
        #expect(app.lockState == .locked)
    }

    @Test(arguments: [true, false])
    func appLockCannotChangeWithoutAuthentication(initial: Bool) async throws {
        let app = try makeApp(
            preferences: Preferences(isAppLockEnabled: initial), authenticationError: .unavailable
        )
        await app.start()
        await app.setAppLock(enabled: !initial)
        #expect(app.preferences.isAppLockEnabled == initial)
    }

    @Test func remembersSelectedNetwork() async throws {
        let app = try makeApp()
        await app.start()
        await app.selectNetwork(.signet)
        #expect(app.preferences.network == .signet)
        #expect(try await app.dependencies.preferences.load().network == .signet)
    }
}

@MainActor
@Suite struct ScreenModelTests {
    private let address = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"

    @Test func watchlistAddsValidatesAndRemoves() async throws {
        let model = WatchlistModel(
            network: .testnet4, repository: FakeWatchlist(), logger: SilentLogger()
        )
        await model.load()
        #expect(model.state.value == [])

        #expect(await !model.add(address: "nonsense", label: ""))
        #expect(model.errorMessage != nil)

        #expect(await model.add(address: address, label: "  "))
        #expect(model.errorMessage == nil)
        let saved = try #require(model.state.value?.first)
        #expect(saved.label == "Untitled")

        await model.remove(saved)
        #expect(model.state.value == [])
    }

    @Test func overviewShowsFailures() async {
        let model = NetworkStatusModel(reader: FailingReader(error: NetworkError.unreachable))
        await model.refresh()
        guard case .failed(let message) = model.state else {
            Issue.record("Expected a failure")
            return
        }
        #expect(message.contains("connection"))
    }

    @Test func cancellationKeepsThePreviousState() async {
        let model = NetworkStatusModel(reader: FailingReader(error: CancellationError()))
        await model.refresh()
        guard case .loading = model.state else {
            Issue.record("Cancellation must not be shown as an error")
            return
        }
    }
}

@MainActor
@Suite struct BackendConnectionTests {
    private let backend = "https://wallet.example.com"

    @Test func connectsOnlyAfterTheServerAnswers() async throws {
        let store = InMemorySecureStore()
        let app = try makeApp(secureStore: store, makeReader: { TokenReader(connection: $1) })
        await app.start()
        let version = app.readerVersion

        #expect(await app.connectBackend(address: backend, token: "bad") == false)
        #expect(app.preferences.backendURL == nil)
        #expect(app.errorMessage?.contains("token") == true)
        #expect(await store.secret(for: AppModel.tokenKey) == nil)

        #expect(await app.connectBackend(address: "wallet.example.com", token: " good "))
        #expect(app.preferences.backendURL?.absoluteString == backend)
        #expect(app.readerVersion > version)
        #expect(await store.secret(for: AppModel.tokenKey)?.reveal() == Data("good".utf8))
        #expect(try await app.reader.chainStatus().value.sync == .synced)

        await app.disconnectBackend()
        #expect(app.preferences.backendURL == nil)
        #expect(await store.secret(for: AppModel.tokenKey) == nil)
    }

    @Test func neverFallsBackToThePublicServiceSilently() async throws {
        let app = try makeApp(
            preferences: Preferences(backendURL: URL(string: backend)), makeReader: { network, connection in
                if connection == nil { return FailingReader(error: NetworkError.unreachable) }
                return TokenReader(connection: connection)
            }
        )
        await app.start() // The token is missing.
        await #expect(throws: NetworkError.unauthorized) { try await app.reader.chainStatus() }
    }

    @Test func worksUntilQuitWithoutAKeychain() async throws {
        let app = try makeApp(secureStore: UnsignedStore(), makeReader: { TokenReader(connection: $1) })
        await app.start()
        #expect(await app.connectBackend(address: backend, token: "good"))
        #expect(app.isTokenTemporary)
    }

    @Test(arguments: ["http://example.com", "ftp://example.com", "https://user:pw@example.com", "", "https://a.b?x=1"])
    func rejectsUnsafeServerAddresses(address: String) async throws {
        let app = try makeApp(makeReader: { TokenReader(connection: $1) })
        #expect(await app.connectBackend(address: address, token: "good") == false)
    }
}

@Suite struct AppErrorTests {
    @Test func gathersModuleErrors() {
        #expect(AppError(NetworkError.timedOut) == .network(.timedOut))
        #expect(AppError(StorageError.writeFailed) == .storage(.writeFailed))
        #expect(AppError(AuthenticationError.failed) == .authentication(.failed))
        #expect(AppError(AppError.unexpected) == .unexpected)
    }

    @Test func hidesUnknownErrorDetails() {
        struct Leaky: Error { let secret = "hunter2" }
        let error = AppError(Leaky())
        #expect(error == .unexpected)
        #expect(!error.message.contains("hunter2"))
    }
}
