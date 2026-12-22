import Foundation
import NexusBitcoin
import NexusCore
import NexusStorage
import Observation

/// The watched addresses of one network.
@MainActor
@Observable
public final class WatchlistModel {
    public private(set) var state: Loadable<[WatchedAddress]> = .loading
    /// Why the last add or remove failed.
    public var errorMessage: String?

    public let network: BitcoinNetwork
    private let repository: any WatchlistRepository
    private let logger: any AppLogger

    public init(network: BitcoinNetwork, repository: any WatchlistRepository, logger: any AppLogger) {
        self.network = network
        self.repository = repository
        self.logger = logger
    }

    public func load() async {
        let result = await Loadable<[WatchedAddress]>.result(of: {
            try await repository.addresses(on: network)
        })
        if let result { state = result }
    }

    /// Validates and saves an address. Returns whether it was added.
    public func add(address input: String, label: String) async -> Bool {
        await change {
            let address = try BitcoinAddress(input, network: network)
            let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
            try await repository.add(
                WatchedAddress(label: label.isEmpty ? "Untitled" : label, address: address.text, network: network)
            )
        }
    }

    public func remove(_ address: WatchedAddress) async {
        _ = await change { try await repository.remove(id: address.id) }
    }

    private func change(_ operation: () async throws -> Void) async -> Bool {
        do {
            try await operation()
        } catch {
            let error = AppError(error)
            logger.log(LogEvent(.error, .storage, "Watchlist change failed", ["code": .code(error.logCode)]))
            errorMessage = error.message
            return false
        }
        errorMessage = nil
        await load()
        return true
    }
}
