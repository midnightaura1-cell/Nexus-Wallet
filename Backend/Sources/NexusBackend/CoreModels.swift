import Foundation
import NexusBitcoin
import NexusCore

// The parts of Bitcoin Core's responses that are used.

struct CoreChainInfo: Decodable, Sendable {
    let chain: String
    let headers: Int
    let bestblockhash: String
    let initialblockdownload: Bool
}

struct CoreMempoolInfo: Decodable, Sendable {
    let size: Int
    let bytes: Int
}

struct CoreFee: Decodable, Sendable {
    /// In BTC per 1,000 virtual bytes.
    let feerate: Decimal?
}

struct CoreBlock: Decodable, Sendable {
    let hash: String
    let height: Int
    let time: Int
    let previousblockhash: String?
    let tx: [CoreTransaction]
}

struct CoreTransaction: Decodable, Sendable {
    struct Input: Decodable, Sendable {
        /// `nil` for newly mined coins.
        let txid: TransactionID?
        let vout: Int?
    }

    struct Output: Decodable, Sendable {
        struct Script: Decodable, Sendable { let address: String? }
        let value: Decimal
        let n: Int
        let scriptPubKey: Script

        func satoshis() throws -> Satoshis {
            guard let amount = Satoshis(bitcoin: value), amount >= .zero else { throw ProviderError.invalidResponse }
            return amount
        }
    }

    let txid: TransactionID
    let vsize: Int
    let vin: [Input]
    let vout: [Output]
}

extension BitcoinNetwork {
    /// Bitcoin Core's name for it.
    var coreName: String { self == .mainnet ? "main" : rawValue }
}
