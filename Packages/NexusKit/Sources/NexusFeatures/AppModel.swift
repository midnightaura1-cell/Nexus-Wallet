import NexusBitcoin
import NexusCore
import NexusStorage
import Observation

/// App-wide state: the selected network and App Lock.
@MainActor
@Observable
public final class AppModel {
    public enum LockState: Equatable, Sendable {
        /// Preferences are not loaded yet. Nothing private may be shown.
        case starting
        case locked
        case unlocked
    }

    public private(set) var lockState: LockState = .starting
    public private(set) var preferences = Preferences()
    /// Reads the selected network.
    public private(set) var reader: any BlockchainReader
    public var errorMessage: String?

    public let dependencies: AppDependencies
    private var isAuthenticating = false

    public init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        reader = dependencies.makeReader(.default)
    }

    /// Loads preferences and decides whether to start locked. Safe to call again.
    public func start() async {
        guard lockState == .starting else { return }
        do {
            let loaded = try await dependencies.preferences.load()
            guard lockState == .starting else { return }
            preferences = loaded
            reader = dependencies.makeReader(loaded.network)
            lockState = loaded.isAppLockEnabled ? .locked : .unlocked
        } catch {
            // We cannot tell whether App Lock was on, so assume it was.
            report(error, "Preferences could not be loaded")
            lockState = .locked
        }
    }

    /// Call when the app moves to the background.
    public func lockIfNeeded() {
        if lockState == .unlocked, preferences.isAppLockEnabled {
            lockState = .locked
        }
    }

    public func unlock() async {
        guard lockState == .locked else { return }
        if await authenticate(reason: "Unlock NexusWallet") {
            lockState = .unlocked
        }
    }

    public func selectNetwork(_ network: BitcoinNetwork) async {
        guard network != preferences.network else { return }
        var updated = preferences
        updated.network = network
        if await save(updated) {
            reader = dependencies.makeReader(network)
        }
    }

    /// Turning App Lock on or off both require authentication, so it can neither
    /// be enabled on a device that cannot unlock it nor disabled by someone else.
    public func setAppLock(enabled: Bool) async {
        guard enabled != preferences.isAppLockEnabled else { return }
        let reason = enabled ? "Turn on App Lock" : "Turn off App Lock"
        guard await authenticate(reason: reason) else { return }
        var updated = preferences
        updated.isAppLockEnabled = enabled
        _ = await save(updated)
    }

    private func save(_ updated: Preferences) async -> Bool {
        do {
            try await dependencies.preferences.save(updated)
            preferences = updated
            errorMessage = nil
            return true
        } catch {
            report(error, "Preferences could not be saved")
            return false
        }
    }

    private func authenticate(reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            try await dependencies.authenticator.authenticate(reason: reason)
            errorMessage = nil
            return true
        } catch {
            report(error, "Authentication did not succeed")
            return false
        }
    }

    private func report(_ error: any Error, _ event: StaticString) {
        let error = AppError(error)
        dependencies.logger.log(LogEvent(.error, .app, event, ["code": .code(error.logCode)]))
        errorMessage = error.message
    }
}
