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
    func tipHeight() async throws -> Int { throw error }
    func feeEstimates() async throws -> FeeEstimates { throw error }
    func balance(of address: BitcoinAddress) async throws -> AddressBalance { throw error }
    func recentTransactions(of address: BitcoinAddress) async throws -> [AddressTransaction] { throw error }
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

@MainActor
private func makeApp(
    preferences: Preferences = Preferences(),
    loadError: StorageError? = nil,
    authenticationError: AuthenticationError? = nil
) throws -> AppModel {
    AppModel(dependencies: AppDependencies(
        configuration: try AppConfiguration(info: ["CFBundleIdentifier": "test"]),
        logger: SilentLogger(),
        makeReader: { _ in FailingReader(error: NetworkError.unreachable) },
        priceReader: OfflineReader(),
        watchlist: FakeWatchlist(),
        preferences: FakePreferences(preferences, loadError: loadError),
        secureStore: InMemorySecureStore(),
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
