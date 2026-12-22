import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import Testing

private func makeReader(
    _ network: BitcoinNetwork, transport: (any HTTPTransport)? = nil
) throws -> MempoolSpaceReader {
    MempoolSpaceReader(
        network: network,
        serviceURL: try #require(URL(string: "https://mempool.space")),
        client: HTTPClient(configuration: NetworkConfiguration(maxAttempts: 1), transport: transport)
    )
}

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

@Suite struct MempoolSpaceReaderTests {
    private let addressText = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
    private let base = "https://mempool.space/testnet4/api/"

    private func reader(_ path: String, _ body: String) throws -> MempoolSpaceReader {
        try makeReader(.testnet4, transport: FixtureTransport(bodies: [base + path: body]))
    }

    @Test func usesTheRightServerPathForEachNetwork() async throws {
        let transport = FixtureTransport(bodies: [
            "https://mempool.space/api/blocks/tip/height": "1",
            "https://mempool.space/testnet4/api/blocks/tip/height": "2",
            "https://mempool.space/signet/api/blocks/tip/height": "3",
        ])
        for (network, height) in [(BitcoinNetwork.mainnet, 1), (.testnet4, 2), (.signet, 3)] {
            let reader = try makeReader(network, transport: transport)
            #expect(try await reader.tipHeight() == height)
        }
    }

    @Test func readsFees() async throws {
        let body = #"{"fastestFee":2.5,"halfHourFee":1,"hourFee":1,"economyFee":1,"minimumFee":1}"#
        let fees = try await reader("v1/fees/recommended", body).feeEstimates()
        #expect(fees == FeeEstimates(nextBlock: 2.5, halfHour: 1, hour: 1))
    }

    @Test func readsBalance() async throws {
        let body = """
        {"chain_stats":{"funded_txo_sum":5000,"spent_txo_sum":1000,"tx_count":3},
         "mempool_stats":{"funded_txo_sum":0,"spent_txo_sum":700,"tx_count":1}}
        """
        let address = try BitcoinAddress(addressText, network: .testnet4)
        let balance = try await reader("address/\(addressText)", body).balance(of: address)
        #expect(balance == AddressBalance(confirmed: Satoshis(4000), pending: Satoshis(-700), transactionCount: 4))
    }

    @Test func overflowingServerValuesAreAnErrorNotACrash() async throws {
        let stats = #"{"funded_txo_sum":-9223372036854775808,"spent_txo_sum":1,"tx_count":1}"#
        let address = try BitcoinAddress(addressText, network: .testnet4)
        let reader = try reader("address/\(addressText)", #"{"chain_stats":\#(stats),"mempool_stats":\#(stats)}"#)
        await #expect(throws: NetworkError.invalidResponse) { try await reader.balance(of: address) }
    }

    @Test func computesNetAmountPerTransaction() async throws {
        // Spends 1000, gets 300 change; then a coinbase reward of 50 that is confirmed.
        let body = """
        [{"txid":"aa","fee":100,"status":{"confirmed":false},
          "vin":[{"prevout":{"scriptpubkey_address":"\(addressText)","value":1000}}],
          "vout":[{"scriptpubkey_address":"other","value":600},
                  {"scriptpubkey_address":"\(addressText)","value":300},{"value":0}]},
         {"txid":"bb","fee":0,"status":{"confirmed":true,"block_height":7,"block_time":1700000000},
          "vin":[{"prevout":null}],
          "vout":[{"scriptpubkey_address":"\(addressText)","value":50}]}]
        """
        let address = try BitcoinAddress(addressText, network: .testnet4)
        let transactions = try await reader("address/\(addressText)/txs", body).recentTransactions(of: address)
        #expect(transactions == [
            AddressTransaction(id: "aa", netAmount: Satoshis(-700), fee: Satoshis(100), status: .pending),
            AddressTransaction(
                id: "bb", netAmount: Satoshis(50), fee: .zero,
                status: .confirmed(height: 7, date: Date(timeIntervalSince1970: 1_700_000_000))
            ),
        ])
    }

    @Test func refusesAddressesFromAnotherNetwork() async throws {
        let address = try BitcoinAddress("bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", network: .mainnet)
        let reader = try reader("unused", "")
        await #expect(throws: BitcoinAddress.ValidationError.wrongNetwork) { try await reader.balance(of: address) }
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
    @Test(arguments: BitcoinNetwork.allCases)
    func readsRealData(network: BitcoinNetwork) async throws {
        let reader = try makeReader(network)
        #expect(try await reader.tipHeight() > 0)
        #expect(try await reader.feeEstimates().nextBlock > 0)

        // The well-known example address from BIP-173.
        let text = network == .mainnet
            ? "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4" : "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
        let address = try BitcoinAddress(text, network: network)
        #expect(try await reader.balance(of: address).confirmed >= .zero)
        _ = try await reader.recentTransactions(of: address)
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
