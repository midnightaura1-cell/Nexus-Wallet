import Foundation
import NexusCore

/// A public address the user follows. Contains no key material.
public struct WatchedAddress: Hashable, Identifiable, Sendable {
    public let id: UUID
    public let label: String
    public let address: String
    public let network: BitcoinNetwork

    public init(id: UUID = UUID(), label: String, address: String, network: BitcoinNetwork) {
        self.id = id
        self.label = label
        self.address = address
        self.network = network
    }
}

public protocol WatchlistRepository: Sendable {
    /// Addresses in the order they were added.
    func addresses(on network: BitcoinNetwork) async throws -> [WatchedAddress]
    /// - Throws: `StorageError.alreadyWatched` if the address is saved for that network.
    func add(_ address: WatchedAddress) async throws
    func remove(id: WatchedAddress.ID) async throws
}
