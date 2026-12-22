import Foundation
import NexusCore
import NexusNetworking

/// A mistake in the settings, explained for the person running the server.
public struct SettingsError: Error, CustomStringConvertible {
    public let description: String
    public init(_ description: String) { self.description = description }
}

/// Settings from environment variables, listed in README.md.
public struct BackendConfiguration: Sendable {
    public enum Provider: Sendable, Equatable {
        case esplora(URL)
        case core(URL, credentialsFile: URL)
    }

    public let host: String
    public let port: Int
    public let tokensFile: URL
    public let dataDirectory: URL
    public let requestsPerMinute: Int
    public let providers: [BitcoinNetwork: Provider]

    public init(environment: [String: String]) throws {
        func number(_ name: String, default standard: Int, _ range: ClosedRange<Int>) throws -> Int {
            guard let text = environment[name] else { return standard }
            guard let value = Int(text), range.contains(value) else {
                throw SettingsError("\(name) must be a number from \(range.lowerBound) to \(range.upperBound).")
            }
            return value
        }
        host = environment["NEXUS_HOST"] ?? "127.0.0.1"
        port = try number("NEXUS_PORT", default: 8787, 0...65535)
        requestsPerMinute = try number("NEXUS_RATE_LIMIT", default: 300, 1...1_000_000)
        dataDirectory = URL(filePath: environment["NEXUS_DATA_DIR"] ?? "data", directoryHint: .isDirectory)
        tokensFile = environment["NEXUS_TOKENS_FILE"].map { URL(filePath: $0) }
            ?? dataDirectory.appending(path: "tokens")

        var providers: [BitcoinNetwork: Provider] = [:]
        for network in BitcoinNetwork.allCases {
            let name = "NEXUS_\(network.rawValue.uppercased())"
            guard let text = environment[name], !text.isEmpty else { continue }
            let parts = text.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let url = URL(string: String(parts[1])) else {
                throw SettingsError("\(name) must look like esplora:https://… or core:http://127.0.0.1:…")
            }
            guard url.user() == nil, url.password() == nil else {
                throw SettingsError("Put the password for \(name) into a file, not into the URL.")
            }
            guard HTTPRequest.isSecure(url) else {
                throw SettingsError("\(name) must use HTTPS, or HTTP on this same computer.")
            }
            switch parts[0] {
            case "esplora": providers[network] = .esplora(url)
            case "core":
                guard let file = environment["\(name)_RPC_AUTH_FILE"] else {
                    throw SettingsError("\(name)_RPC_AUTH_FILE is missing.")
                }
                providers[network] = .core(url, credentialsFile: URL(filePath: file))
            default: throw SettingsError("\(name) must start with esplora: or core:")
            }
        }
        self.providers = providers
    }
}
