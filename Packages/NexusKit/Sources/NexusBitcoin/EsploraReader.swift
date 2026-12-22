import Foundation
import NexusCore
import NexusNetworking

/// Reads the blockchain through an Esplora REST API: mempool.space, or a server
/// of your own such as electrs, which builds its index from your Bitcoin Core node.
///
/// The server learns which addresses are looked up and from which IP address.
/// See docs/SECURITY.md.
public struct EsploraReader: BlockchainReader, TransactionBroadcaster {
    private let network: BitcoinNetwork
    private let apiURL: URL
    private let source: String
    private let client: HTTPClient
    private let identity: NetworkIdentity

    /// - Parameter apiURL: The API of this one network, such as `https://mempool.space/testnet4/api`.
    public init(network: BitcoinNetwork, apiURL: URL, client: HTTPClient) {
        self.network = network
        self.apiURL = apiURL
        source = apiURL.host() ?? "esplora"
        self.client = client
        identity = NetworkIdentity()
    }

    /// - Parameter mempoolSpace: Root of a mempool.space server, which has one path per network.
    public init(network: BitcoinNetwork, mempoolSpace: URL, client: HTTPClient) {
        let path = network == .mainnet ? "api" : "\(network.rawValue)/api"
        self.init(network: network, apiURL: mempoolSpace.appending(path: path), client: client)
    }

    public func chainStatus() async throws -> Observed<ChainStatus> {
        let hash = try await text("blocks/tip/hash")
        guard TransactionID(hash) != nil else { throw NetworkError.invalidResponse }
        async let block = client.json(BlockDTO.self, for: request("block/\(hash)"))
        async let mempool = client.json(MempoolDTO.self, for: request("mempool"))
        let status = try await ChainStatus(block: block, mempool: mempool, network: network)
        try status.validate()
        return try await observed(status)
    }

    public func feeEstimates() async throws -> Observed<FeeEstimates> {
        let fees: FeeEstimates
        do {
            fees = try await client.json(FeesDTO.self, for: request("v1/fees/recommended")).estimates()
        } catch NetworkError.notFound {
            // Plain Esplora servers offer only estimates by number of blocks.
            fees = try await client.json([String: Double].self, for: request("fee-estimates")).feeEstimates()
        }
        try fees.validate()
        return try await observed(fees)
    }

    public func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> {
        let path = "address/\(try checked(address))"
        let balance = try await client.json(AddressDTO.self, for: request(path)).balance()
        try balance.validate()
        return try await observed(balance, subject: address.text)
    }

    public func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]> {
        let path = "address/\(try checked(address))/utxo"
        async let outputs = client.json([UnspentDTO].self, for: request(path))
        async let height = tipHeight()
        let (list, tip) = try await (outputs, height)
        let result = try list.map { try $0.model(address: address.text, tipHeight: tip) }
        try result.validate(for: address)
        return try await observed(result, subject: address.text)
    }

    public func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> {
        let path = "address/\(try checked(address))/txs" + (cursor.map { "/chain/\($0)" } ?? "")
        async let list = client.json([TransactionDTO].self, for: request(path))
        async let height = tipHeight()
        let (found, tip) = try await (list, height)
        let transactions = try found.map { try $0.model(tipHeight: tip) }
        // Page sizes differ between servers, so only an almost empty page is surely the last.
        let confirmed = transactions.filter { $0.status == .confirmed }
        let page = TransactionPage(transactions: transactions, next: confirmed.count < 10 ? nil : confirmed.last?.id)
        try page.validate()
        return try await observed(page, subject: address.text)
    }

    public func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> {
        async let found = client.json(TransactionDTO.self, for: request("tx/\(id)"))
        async let spending = client.json([SpendingDTO].self, for: request("tx/\(id)/outspends"))
        async let height = tipHeight()
        let transaction = try await found.model(tipHeight: height, spending: spending)
        try transaction.validate()
        guard transaction.id == id else { throw NetworkError.invalidResponse }
        return try await observed(transaction, subject: id.text)
    }

    public func broadcast(_ transaction: SignedTransaction) async throws {
        guard network != .mainnet else { throw NetworkError.rejected }
        try await verifyNetwork()
        let request = try HTTPRequest(url: apiURL.appending(path: "tx"), body: transaction.hex)
        let answer = String(decoding: try await client.data(for: request), as: UTF8.self)
        guard TransactionID(answer.trimmingCharacters(in: .whitespacesAndNewlines)) == transaction.id else {
            throw NetworkError.invalidResponse
        }
    }

    /// Returns a value only once the server has proven to serve the right network.
    private func observed<Value>(_ value: Value, subject: String? = nil) async throws -> Observed<Value> {
        try await verifyNetwork()
        return Observed(value, network: network, source: source, subject: subject)
    }

    private func verifyNetwork() async throws {
        try await identity.verify {
            try await text("block-height/0") == network.genesisHash
        }
    }

    private func tipHeight() async throws -> Int {
        try await client.json(Int.self, for: request("blocks/tip/height"))
    }

    private func text(_ path: String) async throws -> String {
        String(decoding: try await client.data(for: request(path)), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Guards against asking one network about another network's address.
    private func checked(_ address: BitcoinAddress) throws -> String {
        guard address.network == network else { throw BitcoinAddress.ValidationError.wrongNetwork }
        return address.text
    }

    private func request(_ path: String) throws -> HTTPRequest {
        try HTTPRequest(url: apiURL.appending(path: path))
    }
}

/// Remembers that a provider's first block is the right one, so it is checked once.
public actor NetworkIdentity {
    private var isVerified = false

    public init() {}

    /// - Throws: `NetworkError.networkMismatch` if `check` returns `false`.
    public func verify(_ check: @Sendable () async throws -> Bool) async throws {
        guard !isVerified else { return }
        guard try await check() else { throw NetworkError.networkMismatch }
        isVerified = true
    }
}
