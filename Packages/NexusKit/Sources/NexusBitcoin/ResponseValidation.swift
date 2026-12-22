import Foundation
import NexusCore
import NexusNetworking

// Checks on data from a server. Whoever sent it, impossible values are an error
// and are never shown. This cannot prove that possible values are true.

private func require(_ condition: Bool) throws {
    guard condition else { throw NetworkError.invalidResponse }
}

/// No amount can exceed the 21 million BTC that will ever exist.
private let supply = Satoshis(21_000_000 * Satoshis.perBitcoin)

private func isPossible(_ amount: Satoshis) -> Bool { amount >= .zero && amount <= supply }

extension BlockReference {
    func validate() throws {
        try require(height >= 0 && time.timeIntervalSince1970 > 0)
    }
}

extension AddressBalance {
    public func validate() throws {
        guard let total else { throw NetworkError.invalidResponse }
        try require(isPossible(confirmed) && isPossible(total) && transactionCount >= 0)
        try require(transactionCount > 0 || (confirmed == .zero && pending == .zero))
    }
}

extension UnspentOutput {
    public func validate(for address: BitcoinAddress) throws {
        try require(self.address == address.text && index >= 0 && isPossible(value))
        try require((block == nil) == (confirmations == 0) && confirmations >= 0)
        try block?.validate()
    }
}

extension [UnspentOutput] {
    public func validate(for address: BitcoinAddress) throws {
        try forEach { try $0.validate(for: address) }
        try require(Set(map(\.id)).count == count)
        _ = try total()
    }

    public func total() throws -> Satoshis {
        try reduce(.zero) { sum, output in
            guard let next = sum.adding(output.value), isPossible(next) else { throw NetworkError.invalidResponse }
            return next
        }
    }
}

extension BitcoinTransaction {
    public func validate() throws {
        try require((block == nil) == (status == .pending))
        try require((block == nil) == (confirmations == 0) && confirmations >= 0)
        try require(isPossible(fee) && virtualSize > 0 && !inputs.isEmpty && !outputs.isEmpty)
        try require(inputs.allSatisfy { input in
            (input.transactionID == nil) == (input.index == nil) && input.value.map(isPossible) != false
        })
        try require(outputs.allSatisfy { isPossible($0.value) && $0.index >= 0 })
        try block?.validate()

        // What goes in must come out, except for newly mined coins.
        let spent = inputs.compactMap(\.value)
        guard spent.count == inputs.count, !inputs.contains(where: \.isCoinbase) else { return }
        let sum: ([Satoshis]) -> Satoshis? = { $0.reduce(Satoshis.zero) { $0?.adding($1) } }
        try require(sum(spent) != nil && sum(spent) == sum(outputs.map(\.value) + [fee]))
    }
}

extension TransactionPage {
    public func validate() throws {
        try transactions.forEach { try $0.validate() }
        try require(Set(transactions.map(\.id)).count == transactions.count)
    }
}

extension FeeEstimates {
    public func validate() throws {
        // Core never recommends less than 0.01 or more than 10,000 sat/vB in practice.
        try require([nextBlock, halfHour, hour].allSatisfy { $0 > 0 && $0 <= 100_000 })
        try require(nextBlock >= halfHour && halfHour >= hour)
    }
}

extension ChainStatus {
    public func validate() throws {
        try require(latestBlock.height >= 0 && TransactionID(latestBlock.hash) != nil)
        try require(latestBlock.time.timeIntervalSince1970 > 0 && (0...1).contains(progress))
        try require(mempool.map { $0.transactionCount >= 0 && $0.virtualSize >= 0 } != false)
    }
}
