import Foundation
import NexusCore
import NexusNetworking

/// The identifier of a transaction: 64 lowercase hexadecimal digits.
public struct TransactionID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let text: String
    public var description: String { text }

    public init?(_ text: String) {
        let text = text.lowercased()
        guard text.utf8.count == 64,
              text.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        self.text = text
    }

    public init(from decoder: any Decoder) throws {
        guard let id = TransactionID(try decoder.singleValueContainer().decode(String.self)) else {
            throw NetworkError.invalidResponse
        }
        self = id
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}

/// Balance of one address.
public struct AddressBalance: Hashable, Sendable {
    public let confirmed: Satoshis
    /// Net effect of unconfirmed transactions. Negative when funds are leaving.
    public let pending: Satoshis
    public let transactionCount: Int

    /// Confirmed and unconfirmed together, or `nil` if the sum is out of range.
    public var total: Satoshis? { confirmed.adding(pending) }

    public init(confirmed: Satoshis, pending: Satoshis, transactionCount: Int) {
        self.confirmed = confirmed
        self.pending = pending
        self.transactionCount = transactionCount
    }

    /// Adds up outputs. Outputs created or spent without confirmation count as pending.
    public init(outputs: [OutputState], transactionCount: Int) throws {
        var confirmed = Satoshis.zero
        var pending = Satoshis.zero
        for output in outputs {
            guard let received = (output.isConfirmed ? confirmed : pending).adding(output.value) else {
                throw NetworkError.invalidResponse
            }
            if output.isConfirmed { confirmed = received } else { pending = received }
            switch output.spending {
            case .unspent: continue
            case .confirmed:
                guard let left = confirmed.subtracting(output.value) else { throw NetworkError.invalidResponse }
                confirmed = left
            case .pending:
                guard let left = pending.subtracting(output.value) else { throw NetworkError.invalidResponse }
                pending = left
            }
        }
        self.init(confirmed: confirmed, pending: pending, transactionCount: transactionCount)
    }

    /// What matters about an output for a balance.
    public struct OutputState: Sendable {
        public enum Spending: Sendable { case unspent, pending, confirmed }

        public let value: Satoshis
        public let isConfirmed: Bool
        public let spending: Spending

        public init(value: Satoshis, isConfirmed: Bool, spending: Spending) {
            self.value = value
            self.isConfirmed = isConfirmed
            self.spending = spending
        }
    }
}

extension AddressBalance: Codable {
    private enum CodingKeys: String, CodingKey {
        case confirmed, pending = "unconfirmed", total, transactionCount
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            confirmed: try container.decode(Satoshis.self, forKey: .confirmed),
            pending: try container.decode(Satoshis.self, forKey: .pending),
            transactionCount: try container.decode(Int.self, forKey: .transactionCount)
        )
        // The parts are what counts. A total that disagrees means the response is wrong.
        guard try container.decode(Satoshis.self, forKey: .total) == total else {
            throw NetworkError.invalidResponse
        }
    }

    public func encode(to encoder: any Encoder) throws {
        guard let total else { throw NetworkError.invalidResponse }
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(confirmed, forKey: .confirmed)
        try container.encode(pending, forKey: .pending)
        try container.encode(total, forKey: .total)
        try container.encode(transactionCount, forKey: .transactionCount)
    }
}

/// The block that confirmed something.
public struct BlockReference: Hashable, Codable, Sendable {
    public let height: Int
    public let time: Date

    public init(height: Int, time: Date) {
        self.height = height
        self.time = time
    }

    /// Blocks that confirm it, counting its own. The newest height can briefly be
    /// behind, because it is read separately.
    public func confirmations(tipHeight: Int) -> Int { max(1, tipHeight - height + 1) }
}

/// Bitcoin that an address can still spend.
public struct UnspentOutput: Hashable, Codable, Identifiable, Sendable {
    public let transactionID: TransactionID
    /// Position among the outputs of the transaction.
    public let index: Int
    public let address: String
    public let value: Satoshis
    /// `nil` while unconfirmed.
    public let block: BlockReference?
    /// When the data was read.
    public let confirmations: Int

    public var id: String { "\(transactionID):\(index)" }

    public init(
        transactionID: TransactionID, index: Int, address: String, value: Satoshis, block: BlockReference?,
        tipHeight: Int
    ) {
        self.transactionID = transactionID
        self.index = index
        self.address = address
        self.value = value
        self.block = block
        confirmations = block?.confirmations(tipHeight: tipHeight) ?? 0
    }
}

/// A whole transaction with everything it spends and creates.
public struct BitcoinTransaction: Hashable, Codable, Identifiable, Sendable {
    public struct Input: Hashable, Codable, Sendable {
        /// The output being spent. `nil` for newly mined coins.
        public let transactionID: TransactionID?
        public let index: Int?
        /// `nil` if the script has no address form.
        public let address: String?
        public let value: Satoshis?

        public var isCoinbase: Bool { transactionID == nil }

        public init(transactionID: TransactionID?, index: Int?, address: String?, value: Satoshis?) {
            self.transactionID = transactionID
            self.index = index
            self.address = address
            self.value = value
        }
    }

    public struct Output: Hashable, Codable, Sendable {
        public let index: Int
        public let address: String?
        public let value: Satoshis
        /// `nil` if not looked up; lists leave it out.
        public let isSpent: Bool?
        public let spentBy: TransactionID?

        public init(
            index: Int, address: String?, value: Satoshis, isSpent: Bool? = nil, spentBy: TransactionID? = nil
        ) {
            self.index = index
            self.address = address
            self.value = value
            self.isSpent = isSpent
            self.spentBy = spentBy
        }
    }

    public enum Status: String, Codable, Sendable { case pending, confirmed }

    public let id: TransactionID
    public let status: Status
    public let block: BlockReference?
    /// When the data was read.
    public let confirmations: Int
    public let fee: Satoshis
    /// Size in virtual bytes, which fee rates refer to.
    public let virtualSize: Int
    public let inputs: [Input]
    public let outputs: [Output]

    public init(
        id: TransactionID, block: BlockReference?, tipHeight: Int, fee: Satoshis, virtualSize: Int,
        inputs: [Input], outputs: [Output]
    ) {
        self.id = id
        self.block = block
        status = block == nil ? .pending : .confirmed
        confirmations = block?.confirmations(tipHeight: tipHeight) ?? 0
        self.fee = fee
        self.virtualSize = virtualSize
        self.inputs = inputs
        self.outputs = outputs
    }
}

public struct TransactionPage: Hashable, Codable, Sendable {
    public let transactions: [BitcoinTransaction]
    /// Pass it to get the following page. `nil` at the end.
    public let next: TransactionID?

    public init(transactions: [BitcoinTransaction], next: TransactionID?) {
        self.transactions = transactions
        self.next = next
    }
}

/// A transaction as seen from one address.
public struct AddressTransaction: Hashable, Codable, Identifiable, Sendable {
    public enum Status: Hashable, Codable, Sendable {
        case pending
        case confirmed(height: Int, date: Date)
    }

    public let id: String
    /// What the address gained (positive) or spent (negative), fee included.
    public let netAmount: Satoshis
    public let fee: Satoshis
    public let status: Status

    public init(id: String, netAmount: Satoshis, fee: Satoshis, status: Status) {
        self.id = id
        self.netAmount = netAmount
        self.fee = fee
        self.status = status
    }

    public init(_ transaction: BitcoinTransaction, for address: BitcoinAddress) throws {
        func total(_ parts: [(address: String?, value: Satoshis?)]) throws -> Satoshis {
            try parts.filter { $0.address == address.text }.reduce(.zero) { sum, part in
                guard let value = part.value, let next = sum.adding(value) else {
                    throw NetworkError.invalidResponse
                }
                return next
            }
        }
        let received = try total(transaction.outputs.map { ($0.address, $0.value) })
        let spent = try total(transaction.inputs.map { ($0.address, $0.value) })
        guard let net = received.subtracting(spent) else { throw NetworkError.invalidResponse }
        self.init(
            id: transaction.id.text, netAmount: net, fee: transaction.fee,
            status: transaction.block.map { .confirmed(height: $0.height, date: $0.time) } ?? .pending
        )
    }
}

/// Suggested fee rates in satoshis per virtual byte.
public struct FeeEstimates: Hashable, Codable, Sendable {
    public let nextBlock: Double
    public let halfHour: Double
    public let hour: Double

    public init(nextBlock: Double, halfHour: Double, hour: Double) {
        self.nextBlock = nextBlock
        self.halfHour = halfHour
        self.hour = hour
    }
}

public struct ChainStatus: Hashable, Codable, Sendable {
    public struct Block: Hashable, Codable, Sendable {
        public let height: Int
        public let hash: String
        public let time: Date

        public init(height: Int, hash: String, time: Date) {
            self.height = height
            self.hash = hash
            self.time = time
        }
    }

    public struct Mempool: Hashable, Codable, Sendable {
        public let transactionCount: Int
        /// In virtual bytes. One block fits about a million.
        public let virtualSize: Int

        public init(transactionCount: Int, virtualSize: Int) {
            self.transactionCount = transactionCount
            self.virtualSize = virtualSize
        }
    }

    public enum Sync: String, Codable, Sendable {
        case synced
        /// The provider is still catching up; balances are not available yet.
        case syncing
        /// No block for unusually long: the provider may be cut off from the network.
        case stale
    }

    public let latestBlock: Block
    public let sync: Sync
    /// From 0 to 1.
    public let progress: Double
    public let mempool: Mempool?

    public init(latestBlock: Block, sync: Sync, progress: Double, mempool: Mempool?) {
        self.latestBlock = latestBlock
        self.sync = sync
        self.progress = progress
        self.mempool = mempool
    }

    /// Judges a provider that considers itself complete by the age of its newest block.
    public static func sync(latestBlockTime: Date, network: BitcoinNetwork, now: Date = .now) -> Sync {
        // Three hours without a mainnet block is about a one in 60 million chance.
        // Regtest makes blocks only on request.
        let limit: TimeInterval = network == .mainnet ? 3 * 3600 : 24 * 3600
        return network != .regtest && now.timeIntervalSince(latestBlockTime) > limit ? .stale : .synced
    }
}
