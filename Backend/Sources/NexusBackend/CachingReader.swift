import Foundation
import NexusBitcoin
import NexusCore

/// Answers repeated questions from memory for a few seconds, and lets
/// simultaneous ones share a single request to the provider.
actor CachingReader: BlockchainReader, TransactionBroadcaster {
    struct Lifetimes: Sendable {
        var status: TimeInterval = 5
        var address: TimeInterval = 10
        var fees: TimeInterval = 30
        static let none = Lifetimes(status: 0, address: 0, fees: 0)
    }

    private struct Entry {
        let value: any Sendable
        let expires: Date
    }

    private let provider: any BlockchainReader
    private let lifetimes: Lifetimes
    private let capacity: Int
    private var entries: [String: Entry] = [:]
    private var running: [String: Task<any Sendable, any Error>] = [:]

    init(_ provider: any BlockchainReader, lifetimes: Lifetimes = Lifetimes(), capacity: Int = 5000) {
        self.provider = provider
        self.lifetimes = lifetimes
        self.capacity = capacity
    }

    func chainStatus() async throws -> Observed<ChainStatus> {
        try await value("status", lifetimes.status) { try await $0.chainStatus() }
    }

    func feeEstimates() async throws -> Observed<FeeEstimates> {
        try await value("fees", lifetimes.fees) { try await $0.feeEstimates() }
    }

    func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> {
        try await value("balance/\(address.text)", lifetimes.address) { try await $0.balance(of: address) }
    }

    func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]> {
        try await value("utxos/\(address.text)", lifetimes.address) { try await $0.unspentOutputs(of: address) }
    }

    func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> {
        try await value("transactions/\(address.text)/\(cursor?.text ?? "")", lifetimes.address) {
            try await $0.transactions(of: address, after: cursor)
        }
    }

    func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> {
        try await value("transaction/\(id)", lifetimes.address) { try await $0.transaction(id) }
    }

    func broadcast(_ transaction: SignedTransaction) async throws {
        guard let broadcaster = provider as? any TransactionBroadcaster else { throw ProviderError.unavailable }
        try await broadcaster.broadcast(transaction)
        // Balances and unspent outputs just changed.
        entries = entries.filter { ["status", "fees"].contains($0.key) }
    }

    private func value<Value: Sendable>(
        _ key: String, _ lifetime: TimeInterval,
        _ read: @escaping @Sendable (any BlockchainReader) async throws -> Observed<Value>
    ) async throws -> Observed<Value> {
        if let entry = entries[key], entry.expires > .now, let value = entry.value as? Observed<Value> {
            return value.fromCache()
        }
        if let task = running[key], let value = try await task.value as? Observed<Value> { return value }
        // Not tied to the client that asked first: others may be waiting for it.
        let task = Task<any Sendable, any Error> { [provider] in try await read(provider) }
        running[key] = task
        defer { running[key] = nil }
        guard let value = try await task.value as? Observed<Value> else { throw ProviderError.invalidResponse }
        if lifetime > 0 { store(value, for: key, until: .now.addingTimeInterval(lifetime)) }
        return value
    }

    private func store(_ value: any Sendable, for key: String, until expires: Date) {
        if entries.count >= capacity {
            entries = entries.filter { $0.value.expires > .now }
            if entries.count >= capacity { entries = [:] }
        }
        entries[key] = Entry(value: value, expires: expires)
    }
}
