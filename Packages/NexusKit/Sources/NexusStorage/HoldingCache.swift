import Foundation
import NexusCore

/// The last known data of one watched address, kept for when there is no connection.
public struct CachedHolding: Hashable, Sendable {
    /// The `WatchedAddress` it belongs to.
    public let id: UUID
    /// Encoded by whoever saves it. Never contains secrets.
    public let payload: Data
    /// When a provider confirmed the data.
    public let observedAt: Date

    public init(id: UUID, payload: Data, observedAt: Date) {
        self.id = id
        self.payload = payload
        self.observedAt = observedAt
    }
}

public protocol HoldingCache: Sendable {
    func holdings(on network: BitcoinNetwork) async throws -> [CachedHolding]
    /// Replaces everything cached for that network.
    func replace(on network: BitcoinNetwork, with holdings: [CachedHolding]) async throws
    func removeAll() async throws
}
