import Foundation
import Hummingbird
import HummingbirdCore
import Logging
import NexusBitcoin
import NexusCore
import NexusNetworking
import ServiceLifecycle

public enum BackendServer {
    /// Builds the server with everything it needs to run.
    public static func application(
        _ configuration: BackendConfiguration, logger: Logger
    ) throws -> some ApplicationProtocol {
        guard !configuration.providers.isEmpty else {
            throw SettingsError("No network is configured. Set NEXUS_MAINNET, NEXUS_TESTNET4 or NEXUS_SIGNET.")
        }
        if !["127.0.0.1", "::1", "localhost"].contains(configuration.host) {
            logger.warning("Listening beyond this computer without TLS. Put a reverse proxy with HTTPS in front.")
        }
        var readers: [BitcoinNetwork: any BlockchainReader] = [:]
        var services: [any Service] = []
        // The apps wait 15 seconds, so they get a proper error even after a second attempt.
        let client = HTTPClient(configuration: NetworkConfiguration(
            idleTimeout: .seconds(6), totalTimeout: .seconds(10), maxAttempts: 2
        ))
        for (network, provider) in configuration.providers {
            switch provider {
            case .esplora(let url):
                readers[network] = EsploraReader(network: network, apiURL: url, client: client)
            case .core(let url, let credentialsFile):
                try FileManager.default.createDirectory(
                    at: configuration.dataDirectory, withIntermediateDirectories: true
                )
                let reader = try CoreReader(
                    network: network, url: url, credentialsFile: credentialsFile,
                    directory: configuration.dataDirectory, logger: logger
                )
                readers[network] = reader
                services.append(reader)
            }
        }
        return try application(
            readers: readers, tokens: AccessTokens(file: configuration.tokensFile),
            requestsPerMinute: configuration.requestsPerMinute, host: configuration.host, port: configuration.port,
            services: services, logger: logger
        )
    }

    static func application(
        readers: [BitcoinNetwork: any BlockchainReader], tokens: AccessTokens, requestsPerMinute: Int = 300,
        host: String = "127.0.0.1", port: Int = 0, lifetimes: CachingReader.Lifetimes = .init(),
        services: [any Service] = [], logger: Logger
    ) throws -> some ApplicationProtocol {
        let api = API(readers: readers.mapValues { CachingReader($0, lifetimes: lifetimes) })
        // The framework's own messages can contain paths with addresses, so only problems are kept.
        var frameworkLogger = logger
        frameworkLogger.logLevel = .error
        return Application(
            router: api.router(tokens: tokens, limiter: RateLimiter(perMinute: requestsPerMinute), logger: logger),
            server: .http1(configuration: .init(idleTimeout: .seconds(60))),
            configuration: ApplicationConfiguration(
                address: .hostname(host, port: port),
                availableConnectionsDelegate: MaximumAvailableConnections(1000)
            ),
            services: services, logger: frameworkLogger
        )
    }
}
