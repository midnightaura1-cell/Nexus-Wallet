import Foundation
import Hummingbird
import HummingbirdTesting
import Logging
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import Testing
@testable import NexusBackend

private let testAddress = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
private let mainAddress = "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4"
/// The signed transaction of BIP-143's first example.
private let signedExample = "01000000000102fff7f7881a8099afa6940d42d1e7f6362bec38171ea3edf433541db4e4ad969f000000004948"
    + "30450221008b9d1dc26ba6a9cb62127b02742fa9d754cd3bebf337f7a55d114c8e5cdd30be022040529b194ba3"
    + "f9281a99f2b1c0a19c0489bc22ede944ccf4ecbab4cc618ef3ed01eeffffffef51e1b804cc89d182d279655c3a"
    + "a89e815b1b309fe287d9b2b55d57b90ec68a0100000000ffffffff02202cb206000000001976a9148280b37df3"
    + "78db99f66f85c95a783a76ac7a6d5988ac9093510d000000001976a9143bde42dbee7e4dbe6a21b2d50ce2f016"
    + "7faa815988ac000247304402203609e17b84f6a7d30c80bfa610b5b4542f32a8a0d5447a12fb1366d7f01cc44a"
    + "0220573a954c4518331561406f90300e8f3358f51928d43c212a8caed02de67eebee0121025476c2e83188368d"
    + "a1ff3e292e7acafcdb3566bb0ad253f62fc70f07aeee635711000000"
private let txid = String(repeating: "a", count: 64)

/// Fails, or answers with a fixed status after a moment.
private actor FixtureReader: BlockchainReader, TransactionBroadcaster {
    var error: (any Error)?
    private(set) var calls = 0
    private(set) var sent: [TransactionID] = []

    init(error: (any Error)? = nil) { self.error = error }

    private func answer<Value: Sendable>(_ value: Value, subject: String? = nil) async throws -> Observed<Value> {
        calls += 1
        try await Task.sleep(for: .milliseconds(20))
        if let error { throw error }
        return Observed(value, network: .testnet4, source: "fixture", subject: subject)
    }

    func broadcast(_ transaction: SignedTransaction) async throws {
        if let error { throw error }
        sent.append(transaction.id)
    }

    func chainStatus() async throws -> Observed<ChainStatus> {
        let block = ChainStatus.Block(height: 5, hash: BitcoinNetwork.testnet4.genesisHash, time: .now)
        return try await answer(ChainStatus(latestBlock: block, sync: .synced, progress: 1, mempool: nil))
    }
    func feeEstimates() async throws -> Observed<FeeEstimates> {
        try await answer(FeeEstimates(nextBlock: 3, halfHour: 2, hour: 1))
    }
    func balance(of address: BitcoinAddress) async throws -> Observed<AddressBalance> {
        try await answer(
            AddressBalance(confirmed: Satoshis(7), pending: Satoshis(-2), transactionCount: 2), subject: address.text
        )
    }
    func unspentOutputs(of address: BitcoinAddress) async throws -> Observed<[UnspentOutput]> {
        try await answer([], subject: address.text)
    }
    func transactions(
        of address: BitcoinAddress, after cursor: TransactionID?
    ) async throws -> Observed<TransactionPage> {
        try await answer(TransactionPage(transactions: [], next: cursor), subject: address.text)
    }
    func transaction(_ id: TransactionID) async throws -> Observed<BitcoinTransaction> {
        throw NetworkError.notFound
    }
}

/// Collects everything that is logged.
private final class LogStore: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = ""
    var text: String { lock.withLock { storage } }
    func add(_ line: String) { lock.withLock { storage += line + "\n" } }

    var logger: Logger {
        var logger = Logger(label: "test") { _ in Handler(store: self) }
        logger.logLevel = .trace
        return logger
    }

    private struct Handler: LogHandler {
        let store: LogStore
        var metadata: Logger.Metadata = [:]
        var logLevel: Logger.Level = .trace
        subscript(metadataKey key: String) -> Logger.Metadata.Value? {
            get { metadata[key] }
            set { metadata[key] = newValue }
        }
        func log(event: Logging.LogEvent) {
            store.add("\(event.level) \(event.message) \(metadata) \(event.metadata ?? [:])")
        }
    }
}

struct TokenFile {
    let url = FileManager.default.temporaryDirectory.appending(path: "nexus-\(UUID().uuidString)/tokens")
    let token: String
    init() throws { token = try AccessTokens.create(name: "phone", file: url) }
}

@Suite struct APITests {
    private struct Reply {
        let status: Int
        let json: [String: Any]
        let retryAfter: String?
        var code: String? { (json["error"] as? [String: Any])?["code"] as? String }
        var data: [String: Any]? { json["data"] as? [String: Any] }
    }

    private struct Client {
        let test: any TestClientProtocol
        let token: String

        func get(_ path: String, token: String? = nil) async throws -> Reply {
            try await send(.get, path, token: token)
        }

        func post(_ path: String, _ text: String, token: String? = nil) async throws -> Reply {
            try await send(.post, path, token: token, body: ByteBuffer(string: text))
        }

        private func send(
            _ method: HTTPRequest.Method, _ path: String, token: String?, body: ByteBuffer? = nil
        ) async throws -> Reply {
            let response = try await test.execute(
                uri: path.hasPrefix("/") ? path : "/api/v1/bitcoin/\(path)", method: method,
                headers: token == "" ? [:] : [.authorization: "Bearer \(token ?? self.token)"], body: body
            )
            let json = try JSONSerialization.jsonObject(with: Data(buffer: response.body)) as? [String: Any]
            return Reply(
                status: response.status.code, json: json ?? [:], retryAfter: response.headers[.retryAfter]
            )
        }
    }

    private func withClient(
        _ readers: [BitcoinNetwork: any BlockchainReader], limit: Int = 1000, log: LogStore = LogStore(),
        lifetimes: CachingReader.Lifetimes = .init(), _ body: @escaping @Sendable (Client) async throws -> Void
    ) async throws {
        let file = try TokenFile()
        let app = try BackendServer.application(
            readers: readers, tokens: AccessTokens(file: file.url), requestsPerMinute: limit,
            lifetimes: lifetimes, logger: log.logger
        )
        try await app.test(.router) { try await body(Client(test: $0, token: file.token)) }
    }

    @Test func everyEndpointAnswers() async throws {
        try await withClient([.testnet4: FixtureReader()]) { client in
            for path in ["network", "blocks/latest", "fees", "address/\(testAddress)/balance",
                         "address/\(testAddress)/utxos", "address/\(testAddress)/transactions"] {
                let reply = try await client.get(path + "?network=testnet4")
                #expect(reply.status == 200, "\(path)")
                #expect(reply.json["network"] as? String == "testnet4")
                #expect(reply.json["source"] as? String == "fixture")
                #expect(reply.json["observedAt"] is String)
            }
            let balance = try await client.get("address/\(testAddress)/balance")
            #expect(balance.data?["confirmed"] as? Int == 7)
            #expect(balance.data?["unconfirmed"] as? Int == -2)
            #expect(balance.data?["total"] as? Int == 5)
            #expect(try await client.get("blocks/latest").data?["height"] as? Int == 5)
            #expect(try await client.get("transaction/\(txid)").code == "not_found")
            #expect(try await client.get("/health", token: "").status == 200)
        }
    }

    @Test(arguments: [
        ("address/nonsense/balance?network=testnet4", "invalid_address"),
        ("address/tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsq/utxos?network=testnet4", "invalid_address"),
        ("address/\(mainAddress)/balance?network=testnet4", "wrong_network"),
        ("address/\(testAddress)/balance?network=mainnet", "wrong_network"),
        ("address/\(testAddress)/balance", "network_required"),
        ("network?network=signet", "unknown_network"), ("fees?network=dogecoin", "unknown_network"),
        ("transaction/123?network=testnet4", "invalid_txid"),
        ("address/\(testAddress)/transactions?network=testnet4&after=x", "invalid_txid"),
    ])
    func rejectsInvalidRequests(path: String, code: String) async throws {
        let reader = FixtureReader()
        try await withClient([.testnet4: reader, .mainnet: reader]) { client in
            let reply = try await client.get(path)
            #expect(reply.status == 400)
            #expect(reply.code == code)
        }
        #expect(await reader.calls == 0)
    }

    @Test func passesOnSignedTransactions() async throws {
        let reader = FixtureReader()
        let log = LogStore()
        try await withClient([.testnet4: reader, .mainnet: reader], log: log) { client in
            let balance = "address/\(testAddress)/balance?network=testnet4"
            _ = try await client.get(balance)
            #expect(try await client.get(balance).json["cached"] as? Bool == true)

            let reply = try await client.post("transactions?network=testnet4", signedExample)
            #expect(reply.status == 200)
            #expect(reply.data?["txid"] as? String
                == "e8151a2af31c368a35053ddd4bdb285a8595c769a3ad83e0fa02314a602d4609")
            // The payment changes balances, so remembered ones are dropped.
            #expect(try await client.get(balance).json["cached"] as? Bool == false)

            for text in ["", "zz", String(signedExample.dropLast(2)), signedExample + "00"] {
                #expect(try await client.post("transactions?network=testnet4", text).code == "invalid_transaction")
            }
            #expect(try await client.post("transactions?network=mainnet", signedExample).code == "sending_disabled")
            #expect(try await client.post("transactions?network=testnet4", signedExample, token: "x").status == 401)
        }
        #expect(await reader.sent.count == 1)
        #expect(!log.text.contains(signedExample.prefix(40)))

        try await withClient([.testnet4: FixtureReader(error: NetworkError.rejected)]) { client in
            let reply = try await client.post("transactions", signedExample)
            #expect(reply.status == 400 && reply.code == "transaction_rejected")
        }
    }

    @Test func requiresAToken() async throws {
        let reader = FixtureReader()
        try await withClient([.testnet4: reader]) { client in
            for token in ["", "wrong", "nxs_"] {
                let reply = try await client.get("network", token: token)
                #expect(reply.status == 401)
                #expect(reply.code == "unauthorized")
            }
            // Guessing runs into a limit, which does not lock out the real client.
            for _ in 0..<60 { _ = try await client.get("network", token: "guess") }
            #expect(try await client.get("network", token: "guess").status == 429)
            #expect(try await client.get("network").status == 200)
        }
        #expect(await reader.calls == 1)
    }

    @Test func limitsRequests() async throws {
        try await withClient([.testnet4: FixtureReader()], limit: 3) { client in
            for _ in 0..<3 { #expect(try await client.get("fees").status == 200) }
            let reply = try await client.get("fees")
            #expect(reply.status == 429)
            #expect(reply.retryAfter.flatMap(Int.init).map { (1...20).contains($0) } == true)
        }
    }

    @Test(arguments: [
        (NetworkError.timedOut as any Error & Sendable, 504, "timeout"),
        (NetworkError.unreachable, 503, "provider_unavailable"),
        (NetworkError.unexpectedStatus(500), 503, "provider_unavailable"),
        (NetworkError.rateLimited, 503, "busy"), (NetworkError.invalidResponse, 502, "bad_provider_response"),
        (NetworkError.networkMismatch, 502, "bad_provider_response"),
        (NetworkError.unauthorized, 502, "bad_provider_response"),
        (ProviderError.syncing, 503, "syncing"), (ProviderError.noFeeEstimate, 503, "fees_unavailable"),
        (ProviderError.tooManyOutputs, 422, "address_too_large"), (DatabaseError(code: 1), 500, "internal"),
    ])
    func explainsProviderFailures(error: any Error & Sendable, status: Int, code: String) async throws {
        try await withClient([.testnet4: FixtureReader(error: error)]) { client in
            let reply = try await client.get("address/\(testAddress)/balance")
            #expect(reply.status == status)
            #expect(reply.code == code)
            #expect(reply.data == nil) // Never a zero balance in place of an error.
            #expect(try await client.get("/health", token: "").status == 503)
        }
    }

    @Test func cachesForAMoment() async throws {
        let reader = FixtureReader()
        try await withClient([.testnet4: reader]) { client in
            let path = "address/\(testAddress)/balance"
            async let one = client.get(path)
            async let two = client.get(path)
            let live = try await [one, two]
            #expect(live.allSatisfy { $0.status == 200 })
            let cached = try await client.get(path)
            #expect(cached.json["cached"] as? Bool == true)
            #expect(live.contains { $0.json["observedAt"] as? String == cached.json["observedAt"] as? String })
        }
        #expect(await reader.calls == 1)
    }

    @Test func failuresAreNotCached() async throws {
        let reader = FixtureReader(error: NetworkError.timedOut)
        try await withClient([.testnet4: reader]) { client in
            _ = try await client.get("fees")
            _ = try await client.get("fees")
        }
        #expect(await reader.calls == 2)
    }

    @Test func logsNeitherAddressesNorTokens() async throws {
        let log = LogStore()
        try await withClient([.testnet4: FixtureReader()], log: log) { client in
            _ = try await client.get("address/\(testAddress)/balance")
            _ = try await client.get("transaction/\(txid)")
            _ = try await client.get("nowhere/\(testAddress)")
            _ = try await client.get("network", token: "stolen-token")
            #expect(!log.text.contains(client.token))
        }
        #expect(log.text.contains("/address/{address}/balance"))
        #expect(log.text.contains("phone"))
        for secret in [testAddress, txid, "stolen-token"] { #expect(!log.text.contains(secret)) }
    }

    /// The reader of the apps against the real server, over HTTP.
    @Test func appsCanReadThroughTheServer() async throws {
        let file = try TokenFile()
        let app = try BackendServer.application(
            readers: [.testnet4: FixtureReader()], tokens: AccessTokens(file: file.url), logger: LogStore().logger
        )
        try await app.test(.live) { client in
            let port = try #require(client.port)
            let url = try #require(URL(string: "http://localhost:\(port)"))
            func reader(_ token: String, _ network: BitcoinNetwork = .testnet4) -> BackendReader {
                BackendReader(
                    network: network, connection: .init(url: url, accessToken: Sensitive(token)),
                    client: HTTPClient(configuration: NetworkConfiguration(maxAttempts: 1))
                )
            }
            let address = try BitcoinAddress(testAddress, network: .testnet4)
            #expect(try await reader(file.token).balance(of: address).value.total == Satoshis(5))
            #expect(try await reader(file.token).chainStatus().value.latestBlock.height == 5)
            await #expect(throws: NetworkError.unauthorized) { try await reader("x").chainStatus() }
            await #expect(throws: NetworkError.unexpectedStatus(400)) {
                try await reader(file.token, .mainnet).chainStatus()
            }
        }
    }
}

@Suite struct AccessTokenTests {
    @Test func storesOnlyHashesAndRevokesAtOnce() throws {
        let file = try TokenFile()
        let text = try String(contentsOf: file.url, encoding: .utf8)
        #expect(!text.contains(file.token) && !text.contains(file.token.dropFirst(4)))
        let mode = try FileManager.default.attributesOfItem(atPath: file.url.path())[.posixPermissions] as? Int
        #expect(mode == 0o600)

        let tokens = try AccessTokens(file: file.url)
        #expect(tokens.name(for: file.token) == "phone")
        let second = try AccessTokens.create(name: "mac", file: file.url)
        #expect(second != file.token)
        #expect(tokens.name(for: second) == "mac")
        #expect(throws: SettingsError.self) { try AccessTokens.create(name: "mac", file: file.url) }
        #expect(throws: SettingsError.self) { try AccessTokens.create(name: "a b", file: file.url) }

        try FileManager.default.removeItem(at: file.url)
        #expect(tokens.name(for: file.token) == nil)
        #expect(throws: SettingsError.self) { try AccessTokens(file: file.url) }
    }
}

@Suite struct ConfigurationTests {
    @Test func readsProviders() throws {
        let configuration = try BackendConfiguration(environment: [
            "NEXUS_MAINNET": "esplora:https://example.com/api", "NEXUS_REGTEST": "core:http://127.0.0.1:18443",
            "NEXUS_REGTEST_RPC_AUTH_FILE": "/secret", "NEXUS_PORT": "9000",
        ])
        #expect(configuration.host == "127.0.0.1" && configuration.port == 9000)
        #expect(configuration.providers[.mainnet] == .esplora(try #require(URL(string: "https://example.com/api"))))
        #expect(configuration.providers.count == 2)
    }

    @Test(arguments: [
        ["NEXUS_MAINNET": "https://example.com"], ["NEXUS_MAINNET": "esplora:http://example.com"],
        ["NEXUS_SIGNET": "core:http://127.0.0.1:1"], ["NEXUS_PORT": "x"], ["NEXUS_RATE_LIMIT": "0"],
        ["NEXUS_SIGNET": "core:http://user:password@127.0.0.1:1", "NEXUS_SIGNET_RPC_AUTH_FILE": "/a"],
    ])
    func rejectsMistakes(environment: [String: String]) {
        #expect(throws: SettingsError.self) { try BackendConfiguration(environment: environment) }
    }

    @Test func refusesToIndexMainnet() {
        #expect(throws: SettingsError.self) {
            try CoreReader(
                network: .mainnet, url: URL(filePath: "/"), credentialsFile: URL(filePath: "/"), directory: nil,
                logger: Logger(label: "test")
            )
        }
    }
}
