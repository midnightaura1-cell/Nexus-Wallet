import Foundation
import NexusCore
import NexusNetworking

// The JSON shapes returned by mempool.space, and their conversion to our models.
// Totals use checked arithmetic because the numbers come from a remote server.

struct FeesDTO: Decodable {
    let fastestFee: Double
    let halfHourFee: Double
    let hourFee: Double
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

struct TransactionDTO: Decodable {
    struct Output: Decodable {
        let scriptpubkey_address: String?
        let value: Int64
    }

    struct Input: Decodable {
        /// Missing for coinbase inputs, which create new coins.
        let prevout: Output?
    }

    struct Status: Decodable {
        let confirmed: Bool
        let block_height: Int?
        let block_time: TimeInterval?
    }

    let txid: String
    let vin: [Input]
    let vout: [Output]
    let fee: Int64
    let status: Status

    func transaction(for address: String) throws -> AddressTransaction {
        let received = try Self.total(of: vout, to: address)
        let spent = try Self.total(of: vin.compactMap(\.prevout), to: address)
        guard let net = received.subtracting(spent) else { throw NetworkError.invalidResponse }
        return AddressTransaction(id: txid, netAmount: net, fee: Satoshis(fee), status: try modelStatus())
    }

    private func modelStatus() throws -> AddressTransaction.Status {
        guard status.confirmed else { return .pending }
        guard let height = status.block_height, let time = status.block_time else {
            throw NetworkError.invalidResponse
        }
        return .confirmed(height: height, date: Date(timeIntervalSince1970: time))
    }

    private static func total(of outputs: [Output], to address: String) throws -> Satoshis {
        try outputs.filter { $0.scriptpubkey_address == address }.reduce(.zero) { sum, output in
            guard let next = sum.adding(Satoshis(output.value)) else { throw NetworkError.invalidResponse }
            return next
        }
    }
}
