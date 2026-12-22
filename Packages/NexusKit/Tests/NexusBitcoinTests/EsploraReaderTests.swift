import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import Testing

private let addressText = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
private let idA = String(repeating: "a", count: 64)
private let idB = String(repeating: "b", count: 64)
private let base = "https://mempool.space/testnet4/api/"

/// Serves fixed bodies by URL; anything else is a 404.
private struct FixtureTransport: HTTPTransport {
    let bodies: [String: String]

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        guard let body = bodies[request.url.absoluteString] else {
            return HTTPResponse(statusCode: 404, body: Data())
        }
        return HTTPResponse(statusCode: 200, body: Data(body.utf8))
    }
}

private func client(_ bodies: [String: String]) -> HTTPClient {
    HTTPClient(configuration: NetworkConfiguration(maxAttempts: 1), transport: FixtureTransport(bodies: bodies))
}

@Suite struct EsploraReaderTests {
    private func reader(_ bodies: [String: String], genesis: BitcoinNetwork = .testnet4) throws -> EsploraReader {
        var bodies = Dictionary(uniqueKeysWithValues: bodies.map { (base + $0.key, $0.value) })
        bodies[base + "block-height/0"] = genesis.genesisHash
        bodies[base + "blocks/tip/height"] = "10"
        return EsploraReader(
            network: .testnet4, mempoolSpace: try #require(URL(string: "https://mempool.space")), client: client(bodies)
        )
    }

    private var address: BitcoinAddress { get throws { try BitcoinAddress(addressText, network: .testnet4) } }
    private let fees = #"{"fastestFee":2.5,"halfHourFee":1,"hourFee":1,"economyFee":1,"minimumFee":1}"#

    @Test func readsFeesWithTheirSource() async throws {
        let observed = try await reader(["v1/fees/recommended": fees]).feeEstimates()
        #expect(observed.value == FeeEstimates(nextBlock: 2.5, halfHour: 1, hour: 1))
        #expect(observed.source == "mempool.space")
        #expect(observed.network == .testnet4)
        #expect(!observed.isCached)
    }

    @Test func readsFeesOfPlainEsploraServers() async throws {
        let observed = try await reader(["fee-estimates": #"{"1":4,"3":2,"6":1.5,"144":1}"#]).feeEstimates()
        #expect(observed.value == FeeEstimates(nextBlock: 4, halfHour: 2, hour: 1.5))
    }

    @Test func discardsDataFromAnotherNetwork() async throws {
        let reader = try reader(["v1/fees/recommended": fees], genesis: .mainnet)
        await #expect(throws: NetworkError.networkMismatch) { try await reader.feeEstimates() }
    }

    @Test func readsBalance() async throws {
        let body = """
        {"chain_stats":{"funded_txo_sum":5000,"spent_txo_sum":1000,"tx_count":3},
         "mempool_stats":{"funded_txo_sum":0,"spent_txo_sum":700,"tx_count":1}}
        """
        let balance = try await reader(["address/\(addressText)": body]).balance(of: address)
        #expect(balance.value == AddressBalance(confirmed: Satoshis(4000), pending: Satoshis(-700), transactionCount: 4))
        #expect(balance.value.total == Satoshis(3300))
        #expect(balance.subject == addressText)
    }

    @Test(arguments: [
        #"{"funded_txo_sum":-9223372036854775808,"spent_txo_sum":1,"tx_count":1}"#,
        #"{"funded_txo_sum":2100000000000001,"spent_txo_sum":0,"tx_count":1}"#,
        #"{"funded_txo_sum":1,"spent_txo_sum":2,"tx_count":1}"#,
        #"{"funded_txo_sum":1,"spent_txo_sum":0,"tx_count":0}"#,
    ])
    func impossibleBalancesAreAnError(stats: String) async throws {
        let empty = #"{"funded_txo_sum":0,"spent_txo_sum":0,"tx_count":0}"#
        let reader = try reader(["address/\(addressText)": #"{"chain_stats":\#(stats),"mempool_stats":\#(empty)}"#])
        await #expect(throws: NetworkError.invalidResponse) { try await reader.balance(of: address) }
    }

    @Test func readsUnspentOutputs() async throws {
        let body = """
        [{"txid":"\(idA)","vout":1,"value":700,"status":{"confirmed":true,"block_height":7,"block_time":1700000000}},
         {"txid":"\(idB)","vout":0,"value":300,"status":{"confirmed":false}}]
        """
        let outputs = try await reader(["address/\(addressText)/utxo": body]).unspentOutputs(of: address).value
        #expect(outputs.map(\.id) == ["\(idA):1", "\(idB):0"])
        #expect(outputs.map(\.confirmations) == [4, 0])
        #expect(outputs.allSatisfy { $0.address == addressText })
        #expect(try outputs.total() == Satoshis(1000))
    }

    @Test func rejectsRepeatedOutputs() async throws {
        let output = #"{"txid":"\#(idA)","vout":1,"value":700,"status":{"confirmed":false}}"#
        let reader = try reader(["address/\(addressText)/utxo": "[\(output),\(output)]"])
        await #expect(throws: NetworkError.invalidResponse) { try await reader.unspentOutputs(of: address) }
    }

    // Spends 1000: 600 to someone, 300 back, 100 as the fee.
    private func spend(fee: Int = 100) -> String {
        """
        {"txid":"\(idA)","fee":\(fee),"weight":561,"status":{"confirmed":false},
         "vin":[{"txid":"\(idB)","vout":3,"is_coinbase":false,
                 "prevout":{"scriptpubkey_address":"\(addressText)","value":1000}}],
         "vout":[{"scriptpubkey_address":"other","value":600},
                 {"scriptpubkey_address":"\(addressText)","value":300},{"value":0}]}
        """
    }

    @Test func computesNetAmountPerTransaction() async throws {
        let reward = """
        {"txid":"\(idB)","fee":0,"weight":400,"status":{"confirmed":true,"block_height":7,"block_time":1700000000},
         "vin":[{"txid":"\(String(repeating: "0", count: 64))","vout":4294967295,"is_coinbase":true,"prevout":null}],
         "vout":[{"scriptpubkey_address":"\(addressText)","value":50}]}
        """
        let page = try await reader(["address/\(addressText)/txs": "[\(spend()),\(reward)]"])
            .transactions(of: address, after: nil).value
        #expect(page.next == nil)
        #expect(page.transactions[1].inputs[0].isCoinbase)
        #expect(try page.transactions.map { try AddressTransaction($0, for: address) } == [
            AddressTransaction(id: idA, netAmount: Satoshis(-700), fee: Satoshis(100), status: .pending),
            AddressTransaction(
                id: idB, netAmount: Satoshis(50), fee: .zero,
                status: .confirmed(height: 7, date: Date(timeIntervalSince1970: 1_700_000_000))
            ),
        ])
    }

    @Test func readsSpendingOfOutputs() async throws {
        let spending = #"[{"spent":true,"txid":"\#(idB)","vin":0},{"spent":false},{"spent":false}]"#
        let id = try #require(TransactionID(idA))
        let transaction = try await reader(["tx/\(idA)": spend(), "tx/\(idA)/outspends": spending])
            .transaction(id).value
        #expect(transaction.outputs.map(\.isSpent) == [true, false, false])
        #expect(transaction.outputs[0].spentBy?.text == idB)
        #expect(transaction.virtualSize == 141)
    }

    @Test func rejectsTransactionsThatDoNotAddUp() async throws {
        let reader = try reader(["address/\(addressText)/txs": "[\(spend(fee: 99))]"])
        await #expect(throws: NetworkError.invalidResponse) {
            try await reader.transactions(of: address, after: nil)
        }
    }

    @Test func refusesAddressesFromAnotherNetwork() async throws {
        let mainnet = try BitcoinAddress("bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", network: .mainnet)
        let reader = try reader([:])
        await #expect(throws: BitcoinAddress.ValidationError.wrongNetwork) { try await reader.balance(of: mainnet) }
    }
}

@Suite struct BackendReaderTests {
    private let path = "https://example.com/api/v1/bitcoin/address/\(addressText)/balance?network=testnet4"

    private func balance(_ body: String, token: String? = "secret") async throws -> Observed<AddressBalance> {
        let connection = BackendConnection(
            url: try #require(URL(string: "https://example.com")), accessToken: token.map(Sensitive.init)
        )
        return try await BackendReader(network: .testnet4, connection: connection, client: client([path: body]))
            .balance(of: BitcoinAddress(addressText, network: .testnet4))
    }

    private func body(network: String = "testnet4", subject: String = addressText, total: Int = 5) -> String {
        """
        {"data":{"confirmed":7,"unconfirmed":-2,"total":\(total),"transactionCount":2},"network":"\(network)",
         "source":"bitcoin-core","observedAt":"2026-01-02T03:04:05Z","cached":true,"subject":"\(subject)"}
        """
    }

    @Test func readsTheEnvelope() async throws {
        let observed = try await balance(body())
        #expect(observed.value == AddressBalance(confirmed: Satoshis(7), pending: Satoshis(-2), transactionCount: 2))
        #expect(observed.source == "bitcoin-core")
        #expect(observed.isCached)
        #expect(observed.observedAt == Date(timeIntervalSince1970: 1_767_323_045))
    }

    @Test func rejectsAnswersToAnotherQuestion() async throws {
        await #expect(throws: NetworkError.networkMismatch) { try await balance(body(network: "mainnet")) }
        await #expect(throws: NetworkError.invalidResponse) { try await balance(body(subject: "other")) }
        await #expect(throws: NetworkError.invalidResponse) { try await balance(body(total: 6)) }
    }

    @Test func doesNotAskWithoutAToken() async throws {
        await #expect(throws: NetworkError.unauthorized) { try await balance(body(), token: nil) }
    }
}

@Suite struct ModelTests {
    @Test(arguments: ["", "abc", String(repeating: "g", count: 64), String(repeating: "a", count: 65), "../../etc"])
    func rejectsMalformedTransactionIDs(text: String) {
        #expect(TransactionID(text) == nil)
    }

    @Test func confirmationsGrowWithTheChain() {
        let block = BlockReference(height: 100, time: .now)
        #expect([99, 100, 101, 105].map { block.confirmations(tipHeight: $0) } == [1, 1, 2, 6])
    }

    @Test func balanceFollowsOutputs() throws {
        let balance = try AddressBalance(outputs: [
            .init(value: Satoshis(100), isConfirmed: true, spending: .unspent),
            .init(value: Satoshis(40), isConfirmed: true, spending: .confirmed),
            .init(value: Satoshis(30), isConfirmed: true, spending: .pending),
            .init(value: Satoshis(8), isConfirmed: false, spending: .unspent),
            .init(value: Satoshis(5), isConfirmed: false, spending: .pending),
        ], transactionCount: 6)
        #expect(balance.confirmed == Satoshis(130))
        #expect(balance.pending == Satoshis(-22))
        #expect(balance.total == Satoshis(108))
    }

    @Test func noticesProvidersThatStopped() {
        let old = Date.now.addingTimeInterval(-4 * 3600)
        #expect(ChainStatus.sync(latestBlockTime: old, network: .mainnet) == .stale)
        #expect(ChainStatus.sync(latestBlockTime: old, network: .testnet4) == .synced)
        #expect(ChainStatus.sync(latestBlockTime: .now, network: .mainnet) == .synced)
    }
}

@Suite struct PriceReaderTests {
    private func reader(_ path: String, _ body: String) throws -> MempoolSpacePriceReader {
        let transport = FixtureTransport(bodies: ["https://mempool.space/api/v1/" + path: body])
        return MempoolSpacePriceReader(
            serviceURL: try #require(URL(string: "https://mempool.space")),
            client: HTTPClient(configuration: NetworkConfiguration(maxAttempts: 1), transport: transport)
        )
    }

    @Test func readsPrice() async throws {
        let reader = try reader("prices", #"{"time":1,"USD":45000,"EUR":-1}"#)
        #expect(try await reader.price(in: .usd) == 45_000)
        await #expect(throws: NetworkError.invalidResponse) { try await reader.price(in: .eur) }
        await #expect(throws: NetworkError.invalidResponse) { try await reader.price(in: .gbp) }
    }

    @Test func historyIsOldestFirstWithoutGaps() async throws {
        let body = #"{"prices":[{"time":30,"EUR":3},{"time":20,"EUR":-1},{"time":10,"EUR":1}]}"#
        let history = try await reader("historical-price?currency=EUR", body).history(in: .eur)
        #expect(history == [
            PricePoint(date: Date(timeIntervalSince1970: 10), price: 1),
            PricePoint(date: Date(timeIntervalSince1970: 30), price: 3),
        ])
    }
}

/// Talks to the real service. Off by default so tests stay fast and offline:
/// `NEXUS_LIVE_TESTS=1 swift test --filter LiveReaderTests`
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NEXUS_LIVE_TESTS"] == "1"))
struct LiveReaderTests {
    /// An example from BIP-143. Its coins do not exist, so the real network must refuse it.
    @Test(arguments: [BitcoinNetwork.testnet4, .signet])
    func realNetworkRefusesInvalidPayment(network: BitcoinNetwork) async throws {
        let transaction = try #require(SignedTransaction(hex: "01000000000101db6b1b20aa0fd7b23880be2ecbd4a98130974cf4748fb66092ac4d3ceb1a5477010000001716"
            + "001479091972186c449eb1ded22b78e40d009bdf0089feffffff02b8b4eb0b000000001976a914a457b684d7f0"
            + "d539a46a45bbc043f35b59d0d96388ac0008af2f000000001976a914fd270b1ee6abcaea97fea7ad0402e8bd8a"
            + "d6d77c88ac02473044022047ac8e878352d3ebbde1c94ce3a10d057c24175747116f8288e5d794d12d482f0220"
            + "217f36a485cae903c713331d877c1f64677e3622ad4010726870540656fe9dcb012103ad1d8e89212f0b92c74d"
            + "23bb710c00662ad1470198ac48c43f7d6f93a2a2687392040000"))
        let reader = EsploraReader(
            network: network, mempoolSpace: try #require(URL(string: "https://mempool.space")), client: HTTPClient()
        )
        await #expect(throws: NetworkError.rejected) { try await reader.broadcast(transaction) }
    }

    @Test(arguments: BitcoinNetwork.selectable)
    func readsRealData(network: BitcoinNetwork) async throws {
        let reader = EsploraReader(
            network: network, mempoolSpace: try #require(URL(string: "https://mempool.space")), client: HTTPClient()
        )
        #expect(try await reader.chainStatus().value.latestBlock.height > 0)
        #expect(try await reader.feeEstimates().value.nextBlock > 0)

        // The well-known example address from BIP-173.
        let text = network == .mainnet ? "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4" : addressText
        let address = try BitcoinAddress(text, network: network)
        let balance = try await reader.balance(of: address).value
        #expect(balance.transactionCount > 0)
        #expect(try await reader.unspentOutputs(of: address).value.total() == balance.total)
        let page = try await reader.transactions(of: address, after: nil).value
        let first = try #require(page.transactions.first)
        #expect(try await reader.transaction(first.id).value.id == first.id)
        if let next = page.next {
            let second = try await reader.transactions(of: address, after: next).value
            #expect(Set(second.transactions.map(\.id)).isDisjoint(with: page.transactions.map(\.id)))
        }
    }

    @Test func readsRealPrices() async throws {
        let reader = MempoolSpacePriceReader(
            serviceURL: try #require(URL(string: "https://mempool.space")), client: HTTPClient()
        )
        for currency in FiatCurrency.allCases {
            #expect(try await reader.price(in: currency) > 0)
        }
        #expect(try await reader.history(in: .eur).count > 1000)
    }
}
