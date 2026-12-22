import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import NexusStorage
import Observation

/// App-wide state: the selected network, the backend and App Lock.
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
    /// Changes whenever `reader` does.
    public private(set) var readerVersion = 0
    public var errorMessage: String?
    /// Set when the access token could not be stored and will be forgotten on quit.
    public private(set) var isTokenTemporary = false

    public let dependencies: AppDependencies
    public let wallet: WalletModel
    private var isAuthenticating = false
    private var leftAt: Date?
    private var connection: BackendConnection?
    static let tokenKey = SecureStoreKey("backend-access-token")

    public init(dependencies: AppDependencies) {
        self.dependencies = dependencies
        reader = dependencies.makeReader(.default, nil)
        wallet = WalletModel(
            secureStore: dependencies.secureStore, watchlist: dependencies.watchlist,
            authenticator: dependencies.authenticator, logger: dependencies.logger
        )
    }

    /// Loads preferences and decides whether to start locked. Safe to call again.
    public func start() async {
        guard lockState == .starting else { return }
        do {
            let loaded = try await dependencies.preferences.load()
            let connection = await storedConnection(for: loaded)
            guard lockState == .starting else { return }
            self.connection = connection
            preferences = loaded
            makeReader()
            lockState = loaded.isAppLockEnabled ? .locked : .unlocked
        } catch {
            // We cannot tell whether App Lock was on, so assume it was.
            report(error, "Preferences could not be loaded")
            lockState = .locked
        }
    }

    /// Call when the app moves to the background or the Mac's display sleeps.
    public func didLeave(at now: Date = .now) {
        guard lockState == .unlocked, preferences.isAppLockEnabled else { return }
        if preferences.lockDelay == .immediately {
            lockState = .locked
        } else if leftAt == nil {
            leftAt = now
        }
    }

    /// Call when the app is in use again. Locks if it was away for too long.
    public func didReturn(at now: Date = .now) {
        guard let leftAt else { return }
        self.leftAt = nil
        let away = now.timeIntervalSince(leftAt)
        // A negative time means the clock was changed, so do not trust it.
        if lockState == .unlocked, away < 0 || away >= preferences.lockDelay.seconds {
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
        _ = await save(updated)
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

    /// Needs authentication, because a longer delay weakens App Lock.
    public func setLockDelay(_ delay: LockDelay) async {
        guard delay != preferences.lockDelay, await authenticate(reason: "Change App Lock") else { return }
        var updated = preferences
        updated.lockDelay = delay
        _ = await save(updated)
    }

    public func updateDisplay(_ change: (inout DisplayPreferences) -> Void) async {
        var updated = preferences
        change(&updated.display)
        guard updated != preferences else { return }
        _ = await save(updated)
    }

    /// Connects to a NexusWallet backend. Checks that it answers for the selected
    /// network before anything is saved.
    public func connectBackend(address: String, token: String) async -> Bool {
        do {
            let url = try Self.backendURL(from: address)
            let token = Sensitive(token.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !token.reveal().isEmpty else { throw NetworkError.unauthorized }
            let new = BackendConnection(url: url, accessToken: token)
            _ = try await dependencies.makeReader(preferences.network, new).chainStatus()
            guard await confirmIfLocked() else { return false }

            var isTemporary = false
            do {
                try await dependencies.secureStore.save(token.map { Data($0.utf8) }, for: Self.tokenKey)
            } catch SecureStoreError.missingEntitlement {
                // Builds without a signing team have no Keychain. Better to ask again
                // next time than to write the token somewhere less safe.
                isTemporary = true
            }
            return await switchBackend(to: new, isTokenTemporary: isTemporary)
        } catch {
            report(error, "Backend could not be connected")
            return false
        }
    }

    /// Goes back to the public service.
    public func disconnectBackend() async {
        guard await confirmIfLocked(), await switchBackend(to: nil, isTokenTemporary: false) else { return }
        do {
            try await dependencies.secureStore.remove(Self.tokenKey)
        } catch SecureStoreError.missingEntitlement {
            // Then it was never stored either.
        } catch {
            report(error, "Backend token could not be removed")
        }
    }

    private func switchBackend(to new: BackendConnection?, isTokenTemporary: Bool) async -> Bool {
        var updated = preferences
        updated.backendURL = new?.url
        guard await save(updated) else { return false }
        connection = new
        self.isTokenTemporary = isTokenTemporary
        // Data from the previous server must not be mistaken for the new one's.
        try? await dependencies.cache.removeAll()
        makeReader()
        return true
    }

    private func makeReader() {
        reader = dependencies.makeReader(preferences.network, connection)
        readerVersion += 1
    }

    private func storedConnection(for preferences: Preferences) async -> BackendConnection? {
        guard let url = preferences.backendURL else { return nil }
        // Without a token the reader reports an error. It must not quietly fall back
        // to the public service, which would then learn the addresses.
        let token = try? await dependencies.secureStore.secret(for: Self.tokenKey)
        return BackendConnection(url: url, accessToken: token?.map { String(decoding: $0, as: UTF8.self) })
    }

    static func backendURL(from text: String) throws(NetworkError) -> URL {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text.contains("://") ? text : "https://\(text)"),
              url.user() == nil, url.query() == nil, url.fragment() == nil else { throw .insecureURL }
        #if DEBUG
        guard HTTPRequest.isSecure(url) else { throw .insecureURL }
        #else
        guard HTTPRequest.isSecure(url), url.scheme?.lowercased() == "https" else { throw .insecureURL }
        #endif
        return url
    }

    private func confirmIfLocked() async -> Bool {
        guard preferences.isAppLockEnabled else { return true }
        return await authenticate(reason: "Change the server")
    }

    private func save(_ updated: Preferences) async -> Bool {
        do {
            try await dependencies.preferences.save(updated)
            // Change both together, so no screen pairs one network with the other's reader.
            let needsReader = updated.network != preferences.network
            preferences = updated
            if needsReader { makeReader() }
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
