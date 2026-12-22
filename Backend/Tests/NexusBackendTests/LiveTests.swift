import Foundation
import HummingbirdTesting
import Logging
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import Testing
@testable import NexusBackend

/// The whole path of the apps with real data: app reader, this server, public provider.
///
///     NEXUS_LIVE_TESTS=1 swift test --filter LiveTests
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NEXUS_LIVE_TESTS"] == "1"))
struct LiveTests {
    @Test(arguments: BitcoinNetwork.selectable)
    func servesRealData(network: BitcoinNetwork) async throws {
        let path = network == .mainnet ? "api" : "\(network.rawValue)/api"
        let provider = EsploraReader(
            network: network, apiURL: try #require(URL(string: "https://mempool.space/\(path)")), client: HTTPClient()
        )
        let file = try TokenFile()
        let app = try BackendServer.application(
            readers: [network: provider], tokens: AccessTokens(file: file.url), logger: Logger(label: "test")
        )
        try await app.test(.live) { client in
            let port = try #require(client.port)
            let url = try #require(URL(string: "http://localhost:\(port)"))
            let reader = BackendReader(
                network: network, connection: .init(url: url, accessToken: Sensitive(file.token)), client: HTTPClient()
            )
            let status = try await reader.chainStatus()
            #expect(status.value.latestBlock.height > 0 && status.source == "mempool.space")
            #expect(try await reader.feeEstimates().value.nextBlock > 0)
            // The example address of BIP-173.
            let text = network == .mainnet
                ? "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4" : "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"
            let address = try BitcoinAddress(text, network: network)
            let balance = try await reader.balance(of: address).value
            #expect(try await reader.unspentOutputs(of: address).value.total() == balance.total)
            let first = try #require(try await reader.transactions(of: address, after: nil).value.transactions.first)
            #expect(try await reader.transaction(first.id).value.id == first.id)
        }
    }
}
