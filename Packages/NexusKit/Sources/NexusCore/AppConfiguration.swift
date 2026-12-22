import Foundation

public enum ConfigurationError: Error, Equatable, Sendable {
    case missingBundleIdentifier
    case invalidServiceURL
}

/// Limits for every HTTPS request.
public struct NetworkConfiguration: Hashable, Sendable {
    /// Longest wait for more data before a request fails.
    public let idleTimeout: Duration
    /// Longest total time for one attempt.
    public let totalTimeout: Duration
    public let maxAttempts: Int
    /// Wait before the first retry. Doubles after each further failure.
    public let retryDelay: Duration
    public let maxResponseBytes: Int

    public init(
        idleTimeout: Duration = .seconds(15),
        totalTimeout: Duration = .seconds(30),
        maxAttempts: Int = 3,
        retryDelay: Duration = .milliseconds(500),
        maxResponseBytes: Int = 10_000_000
    ) {
        self.idleTimeout = idleTimeout
        self.totalTimeout = totalTimeout
        self.maxAttempts = max(1, maxAttempts)
        self.retryDelay = retryDelay
        self.maxResponseBytes = maxResponseBytes
    }
}

/// All app-wide settings in one place. Created once at launch and injected.
///
/// Never add keys, tokens or passwords: anything in the app bundle can be
/// extracted. Secrets belong in a `SecureStore`.
public struct AppConfiguration: Hashable, Sendable {
    /// Also names the log subsystem and the Keychain service.
    public let bundleIdentifier: String
    public let version: String
    /// Root of a server that offers the mempool.space API.
    public let blockchainServiceURL: URL
    public let network: NetworkConfiguration

    /// - Parameter info: Usually `Bundle.main.infoDictionary`.
    public init(
        info: [String: Any],
        blockchainService: String = "https://mempool.space",
        network: NetworkConfiguration = NetworkConfiguration()
    ) throws(ConfigurationError) {
        guard let bundleIdentifier = info["CFBundleIdentifier"] as? String, !bundleIdentifier.isEmpty else {
            throw .missingBundleIdentifier
        }
        guard let url = URL(string: blockchainService), url.scheme == "https", url.host() != nil else {
            throw .invalidServiceURL
        }
        self.bundleIdentifier = bundleIdentifier
        version = info["CFBundleShortVersionString"] as? String ?? "unknown"
        blockchainServiceURL = url
        self.network = network
    }
}
