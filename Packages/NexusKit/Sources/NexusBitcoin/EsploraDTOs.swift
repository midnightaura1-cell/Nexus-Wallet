import Foundation
import NexusCore
import NexusNetworking

// The JSON shapes of the Esplora API, and their conversion to our models.
// Totals use checked arithmetic because the numbers come from a remote server.

struct BlockDTO: Decodable {
    let id: String
    let height: Int
    let timestamp: TimeInterval
}

struct MempoolDTO: Decodable {
    let count: Int
    let vsize: Int
}

extension ChainStatus {
    init(block: BlockDTO, mempool: MempoolDTO, network: BitcoinNetwork) {
        let time = Date(timeIntervalSince1970: block.timestamp)
        self.init(
            latestBlock: Block(height: block.height, hash: block.id, time: time),
            sync: Self.sync(latestBlockTime: time, network: network), progress: 1,
            mempool: Mempool(transactionCount: mempool.count, virtualSize: mempool.vsize)
        )
    }
}

struct FeesDTO: Decodable {
    let fastestFee: Double
    let halfHourFee: Double
    let hourFee: Double

    func estimates() -> FeeEstimates {
        FeeEstimates(nextBlock: fastestFee, halfHour: halfHourFee, hour: hourFee)
    }
}

extension [String: Double] {
    /// From `{"1": 5.0, "3": 2.1, "6": 1.0}`: blocks to wait, and the rate for it.
    func feeEstimates() throws -> FeeEstimates {
        guard let nextBlock = self["1"], let halfHour = self["3"], let hour = self["6"] else {
            throw NetworkError.invalidResponse
        }
        return FeeEstimates(nextBlock: nextBlock, halfHour: halfHour, hour: hour)
    }
}

struct AddressDTO: Decodable {
    struct Stats: Decodable {
        let funded_txo_sum: Int64
        let spent_txo_sum: Int64
        let tx_count: Int

        func net() throws -> Satoshis {
            guard let net = Satoshis(funded_txo_sum).subtracting(Satoshis(spent_txo_sum)) else {
                throw NetworkError.invalidResponse
            }
            return net
        }
    }

    let chain_stats: Stats
    let mempool_stats: Stats

    func balance() throws -> AddressBalance {
        let (count, overflow) = chain_stats.tx_count.addingReportingOverflow(mempool_stats.tx_count)
        guard !overflow else { throw NetworkError.invalidResponse }
        return AddressBalance(
            confirmed: try chain_stats.net(),
            pending: try mempool_stats.net(),
            transactionCount: count
        )
    }
}

struct StatusDTO: Decodable {
    let confirmed: Bool
    let block_height: Int?
    let block_time: TimeInterval?

    func block() throws -> BlockReference? {
        guard confirmed else { return nil }
        guard let height = block_height, let time = block_time else { throw NetworkError.invalidResponse }
        return BlockReference(height: height, time: Date(timeIntervalSince1970: time))
    }
}

struct UnspentDTO: Decodable {
    let txid: TransactionID
    let vout: Int
    let value: Int64
    let status: StatusDTO

    func model(address: String, tipHeight: Int) throws -> UnspentOutput {
        UnspentOutput(
            transactionID: txid, index: vout, address: address, value: Satoshis(value),
            block: try status.block(), tipHeight: tipHeight
        )
    }
}

struct SpendingDTO: Decodable {
    let spent: Bool
    let txid: TransactionID?
}

struct TransactionDTO: Decodable {
    struct Output: Decodable {
        let scriptpubkey_address: String?
        let value: Int64
    }

    struct Input: Decodable {
        let txid: TransactionID?
        let vout: Int?
        let is_coinbase: Bool
        /// Missing for coinbase inputs, which create new coins.
        let prevout: Output?
    }

    let txid: TransactionID
    let vin: [Input]
    let vout: [Output]
    let fee: Int64
    let weight: Int
    let status: StatusDTO

    func model(tipHeight: Int, spending: [SpendingDTO]? = nil) throws -> BitcoinTransaction {
        guard spending == nil || spending?.count == vout.count else { throw NetworkError.invalidResponse }
        return BitcoinTransaction(
            id: txid, block: try status.block(), tipHeight: tipHeight, fee: Satoshis(fee),
            virtualSize: weight / 4 + (weight % 4 == 0 ? 0 : 1),
            inputs: vin.map { input in
                BitcoinTransaction.Input(
                    transactionID: input.is_coinbase ? nil : input.txid,
                    index: input.is_coinbase ? nil : input.vout,
                    address: input.prevout?.scriptpubkey_address,
                    value: input.prevout.map { Satoshis($0.value) }
                )
            },
            outputs: vout.enumerated().map { index, output in
                BitcoinTransaction.Output(
                    index: index, address: output.scriptpubkey_address, value: Satoshis(output.value),
                    isSpent: spending?[index].spent, spentBy: spending?[index].txid
                )
            }
        )
    }
}
