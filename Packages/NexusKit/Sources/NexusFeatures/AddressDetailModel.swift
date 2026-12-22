import NexusBitcoin
import NexusStorage
import Observation

/// Balance and recent transactions of one watched address.
@MainActor
@Observable
public final class AddressDetailModel {
    public struct Snapshot: Equatable, Sendable {
        public let balance: AddressBalance
        public let transactions: [AddressTransaction]
    }

    public private(set) var state: Loadable<Snapshot> = .loading
    public let watched: WatchedAddress
    private let reader: any BlockchainReader

    public init(watched: WatchedAddress, reader: any BlockchainReader) {
        self.watched = watched
        self.reader = reader
    }

    public func refresh() async {
        let reader = reader
        let watched = watched
        let result = await Loadable<Snapshot>.result(of: {
            // Validated again because the text comes from a file.
            let address = try BitcoinAddress(watched.address, network: watched.network)
            async let balance = reader.balance(of: address)
            async let transactions = reader.recentTransactions(of: address)
            return Snapshot(balance: try await balance, transactions: try await transactions)
        })
        if let result { state = result }
    }
}
