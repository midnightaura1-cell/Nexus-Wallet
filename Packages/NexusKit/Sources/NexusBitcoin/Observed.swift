import Foundation
import NexusCore

/// A value read from a blockchain provider: what it is about, who said so and when.
public struct Observed<Value: Sendable>: Sendable {
    public let value: Value
    public let network: BitcoinNetwork
    /// Name of the provider, such as `bitcoin-core` or `mempool.space`.
    public let source: String
    /// When the provider was asked. Stays the same if the value is served again from a cache.
    public let observedAt: Date
    /// Whether the value came from a cache instead of the provider itself.
    public let isCached: Bool
    /// The address or transaction the value belongs to, if any.
    public let subject: String?

    public init(
        _ value: Value, network: BitcoinNetwork, source: String, observedAt: Date = .now,
        isCached: Bool = false, subject: String? = nil
    ) {
        self.value = value
        self.network = network
        self.source = source
        self.observedAt = observedAt
        self.isCached = isCached
        self.subject = subject
    }

    public func fromCache() -> Observed {
        Observed(
            value, network: network, source: source, observedAt: observedAt, isCached: true, subject: subject
        )
    }

    public func map<New: Sendable>(_ transform: (Value) throws -> New) rethrows -> Observed<New> {
        Observed<New>(
            try transform(value), network: network, source: source, observedAt: observedAt,
            isCached: isCached, subject: subject
        )
    }
}

extension Observed: Equatable where Value: Equatable {}

/// The JSON envelope of the NexusWallet backend.
extension Observed: Codable where Value: Codable {
    private enum CodingKeys: String, CodingKey {
        case value = "data", network, source, observedAt, isCached = "cached", subject
    }
}

/// The JSON format shared by the backend and the apps.
public enum BackendCoding {
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
