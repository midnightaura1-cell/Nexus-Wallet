import Foundation
import Logging
import NexusBitcoin
import NexusCore
import NexusNetworking
import ServiceLifecycle

/// Reads the blockchain from your own Bitcoin Core node, through an index that
/// it keeps up to date with the node.
public actor CoreReader: BlockchainReader, TransactionBroadcaster, Service {
    /// Data is no longer served when the last update is older than this.
    static let maximumAge: TimeInterval = 120
    private static let source = "bitcoin-core"
    private static let batchSize = 20

    private let network: BitcoinNetwork
    private let rpc: CoreRPC
    private let index: ChainIndex
    private let interval: Duration
    private let logger: Logger

    private var status: ChainStatus?
    /// When the index last matched the node, or `nil` while catching up.
    private var updatedAt: Date?
    private var checkedAt: Date?
    private var mempool: [TransactionID: CoreTransaction] = [:]

    /// - Parameter directory: Where the index is kept. `nil` keeps it in memory.
    public init(
        network: BitcoinNetwork, url: URL, credentialsFile: URL, directory: URL?,
        interval: Duration = .seconds(5), logger: Logger
    ) throws {
        // Mainnet has over a billion transactions, more than this index is made
        // for. Use electrs next to Bitcoin Core for it, see README.md.
        guard network != .mainnet else { throw SettingsError("Mainnet needs an Esplora server, see README.md.") }
        self.network = network
        rpc = try CoreRPC(url: url, credentialsFile: credentialsFile)
        let path = directory?.appending(path: "\(network.rawValue).sqlite").path(percentEncoded: false)
        index = try ChainIndex(path: path ?? ":memory:", network: network)
        self.interval = interval
        self.logger = logger
    }

    // MARK: Following the node

    public func run() async throws {
        await cancelWhenGracefulShutdown { await self.follow() }
    }

    private func follow() async {
        var wasFailing = false
        while !Task.isCancelled {
            do {
                try await update()
                if wasFailing { logger.notice("Bitcoin Core is reachable again", metadata: ["network": "\(network)"]) }
                wasFailing = false
            } catch is CancellationError {
                return
            } catch {
                // Repeating the same message every few seconds would hide others.
                if !wasFailing {
                    logger.error("Bitcoin Core could not be read", metadata: [
                        "network": "\(network)", "error": "\(APIError(error).code)",
                    ])
                }
                wasFailing = true
            }
            try? await Task.sleep(for: interval)
        }
    }

    /// Brings the index to the node's current state.
    func update() async throws {
        while try await !step() { try Task.checkCancellation() }
    }

    /// - Returns: `false` if there is more to read.
    private func step() async throws -> Bool {
        let info: CoreChainInfo = try await rpc.call(.getblockchaininfo)
        let genesis: String = try await rpc.call(.getblockhash, [.int(0)])
        guard info.chain == network.coreName, genesis == network.genesisHash else {
            // Nothing read from this node may be shown any more.
            (updatedAt, checkedAt, status) = (nil, nil, nil)
            throw ProviderError.wrongNetwork
        }
        let best: CoreHeader = try await header(info.bestblockhash)

        // Going back finds the last block both sides agree on.
        var keeping = min(try index.tip()?.height ?? -1, best.height)
        while keeping >= 0 {
            let theirs: String = try await rpc.call(.getblockhash, [.int(keeping)])
            if try index.hash(at: keeping) == theirs { break }
            keeping -= 1
        }

        let last = min(best.height, keeping + Self.batchSize)
        let blocks = try await blocks(from: keeping + 1, through: last)
        guard last == best.height else {
            try index.apply(keeping: keeping, blocks: blocks, mempool: nil)
            try publish(info, best: best, mempool: nil)
            return false
        }

        let unconfirmed = try await readMempool()
        let mempoolInfo: CoreMempoolInfo = try await rpc.call(.getmempoolinfo)
        // If a block arrived meanwhile, its transactions left the mempool already.
        let after: CoreChainInfo = try await rpc.call(.getblockchaininfo)
        guard after.bestblockhash == info.bestblockhash else { return false }

        try index.apply(keeping: keeping, blocks: blocks, mempool: unconfirmed)
        try publish(
            info, best: best, mempool: .init(transactionCount: mempoolInfo.size, virtualSize: mempoolInfo.bytes)
        )
        return true
    }

    private func publish(_ info: CoreChainInfo, best: CoreHeader, mempool: ChainStatus.Mempool?) throws {
        guard let tip = try index.tip() else { throw ProviderError.invalidResponse }
        // A regtest node says it is still downloading until its first block is mined.
        let isDownloading = info.initialblockdownload && network != .regtest
        let isComplete = tip.height == best.height && mempool != nil && !isDownloading
        checkedAt = .now
        updatedAt = isComplete ? checkedAt : nil
        status = ChainStatus(
            latestBlock: .init(height: tip.height, hash: tip.hash, time: tip.time),
            sync: isComplete ? ChainStatus.sync(latestBlockTime: tip.time, network: network) : .syncing,
            progress: min(1, Double(tip.height + 1) / Double(max(info.headers, best.height) + 1)), mempool: mempool
        )
    }

    private struct CoreHeader: Decodable, Sendable { let height: Int }

    private func header(_ hash: String) async throws -> CoreHeader {
        try await rpc.call(.getblock, [.string(hash), .int(1)])
    }

    private func blocks(from first: Int, through last: Int) async throws -> [CoreBlock] {
        guard first <= last else { return [] }
        let hashes = try await rpc.batch(.getblockhash, (first...last).map { [.int($0)] }, as: String.self)
        var blocks: [CoreBlock] = []
        // One at a time, because a single block can be many megabytes.
        for hash in hashes {
            blocks.append(try await rpc.call(.getblock, [.string(try hash.get()), .int(2)]))
        }
        return blocks
    }

    private func readMempool() async throws -> [TransactionID: CoreTransaction] {
        let ids = Set(try await rpc.call(.getrawmempool, as: [TransactionID].self))
        mempool = mempool.filter { ids.contains($0.key) }
        let new = ids.filter { mempool[$0] == nil }
        for chunk in stride(from: 0, to: new.count, by: 200).map({ new.dropFirst($0).prefix(200) }) {
            let results = try await rpc.batch(
                .getrawtransaction, chunk.map { [.string($0.text), .int(1)] }, as: CoreTransaction.self
            )
            // A transaction that left in the meantime is simply not there.
            for case .success(let transaction) in results { mempool[transaction.txid] = transaction }
        }
        return mempool
    }

    // MARK: BlockchainReader

    public func chainStatus() throws -> Observed<ChainStatus> {
        guard let status, let checkedAt, Date.now.timeIntervalSince(checkedAt) < Self.maximumAge else {
            throw ProviderError.unavailable
        }
        return Observed(status, network: network, source: Self.source, observedAt: checkedAt)
    }

    public func feeEstimates() async throws -> Observed<FeeEstimates> {
        _ = try chainStatus() // Only from a node known to run the right network.
        let results = try await rpc.batch(.estimatesmartfee, [2, 3, 6].map { [.int($0)] }, as: CoreFee.self)
        let rates = try results.map { result in
            guard let rate = try result.get().feerate else { throw ProviderError.noFeeEstimate }
            return NSDecimalNumber(decimal: rate * 100_000).doubleValue // BTC/kvB to sat/vB
        }
        // Waiting longer never needs a higher fee, even where the estimates disagree.
        let fees = FeeEstimates(
            nextBlock: rates[0], halfHour: min(rates[0], rates[1]), hour: min(rates[0], rates[1], rates[2])
        )
        try fees.validate()
        return Observed(fees, network: network, source: Self.source)
    }

    public func balance(of address: BitcoinAddress) throws -> Observed<AddressBalance> {
        try observed(address) { try index.balance(of: address) }
    }

    public func unspentOutputs(of address: BitcoinAddress) throws -> Observed<[UnspentOutput]> {
        try observed(address) { try index.unspentOutputs(of: address) }
    }

    public func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) throws -> Observed<TransactionPage> {
        try observed(address) { try index.transactions(of: address, after: cursor) }
    }

    public func transaction(_ id: TransactionID) throws -> Observed<BitcoinTransaction> {
        let date = try freshness()
        guard let transaction = try index.transaction(id) else { throw NetworkError.notFound }
        return Observed(transaction, network: network, source: Self.source, observedAt: date, subject: id.text)
    }

    public func broadcast(_ transaction: SignedTransaction) async throws {
        _ = try chainStatus() // Only to a node known to run the right network.
        do {
            let id: TransactionID = try await rpc.call(.sendrawtransaction, [.string(transaction.hex)])
            guard id == transaction.id else { throw ProviderError.invalidResponse }
        } catch ProviderError.rpc(code: -27...(-22)) {
            throw NetworkError.rejected // Invalid, already spent, fee too low or already confirmed.
        }
    }

    private func observed<Value>(_ address: BitcoinAddress, _ read: () throws -> Value) throws -> Observed<Value> {
        guard address.network == network else { throw BitcoinAddress.ValidationError.wrongNetwork }
        let date = try freshness()
        return Observed(
            try read(), network: network, source: Self.source, observedAt: date, subject: address.text
        )
    }

    private func freshness() throws -> Date {
        guard let updatedAt else { throw checkedAt == nil ? ProviderError.unavailable : .syncing }
        guard Date.now.timeIntervalSince(updatedAt) < Self.maximumAge else { throw ProviderError.unavailable }
        return updatedAt
    }
}
