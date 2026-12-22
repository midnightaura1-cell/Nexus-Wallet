import Foundation
import HummingbirdTesting
import Logging
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSecurity
import NexusSigning
import Testing
@testable import NexusBackend

/// Runs a real Bitcoin Core on a private regtest chain, whose coins are worthless.
///
///     NEXUS_BITCOIN_BIN=/path/to/bitcoin/bin swift test --filter BitcoinCoreTests
private let binaries = ProcessInfo.processInfo.environment["NEXUS_BITCOIN_BIN"].map { URL(filePath: $0) }

private final class Node: Sendable {
    let directory = FileManager.default.temporaryDirectory.appending(path: "nexus-node-\(UUID().uuidString)")
    let port: Int
    var cookie: URL { directory.appending(path: "regtest/.cookie") }
    var url: URL { get throws { try #require(URL(string: "http://127.0.0.1:\(port)")) } }

    init(port: Int) throws {
        self.port = port
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try start()
        try cli("createwallet", "test")
    }

    func start() throws {
        try run("bitcoind", [
            "-regtest", "-datadir=\(directory.path())", "-rpcport=\(port)", "-listen=0", "-daemonwait",
            "-fallbackfee=0.0001", ">/dev/null",
        ])
    }

    func stop() throws {
        try cli("stop")
        // The node removes this file as the last thing it does.
        let file = directory.appending(path: "regtest/bitcoind.pid").path()
        for _ in 0..<200 where FileManager.default.fileExists(atPath: file) { usleep(50_000) }
        usleep(200_000)
    }

    deinit {
        try? stop()
        try? FileManager.default.removeItem(at: directory)
    }

    @discardableResult
    func cli(_ arguments: String...) throws -> String {
        try run("bitcoin-cli", ["-regtest", "-datadir=\(directory.path())", "-rpcport=\(port)"] + arguments.map {
            "'\($0)'"
        })
    }

    /// Uses the shell, because `Process` on Linux can wait forever for a tool that has ended.
    @discardableResult
    private func run(_ tool: String, _ arguments: [String]) throws -> String {
        let path = try #require(binaries).appending(path: tool).path()
        let command = (["'\(path)'"] + arguments).joined(separator: " ") + " 2>/dev/null"
        let stream = try #require(popen(command, "r"))
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while case let count = fread(&buffer, 1, buffer.count, stream), count > 0 { output += buffer[..<count] }
        let status = pclose(stream)
        guard status == 0 else { throw ProviderError.rpc(code: Int(status)) }
        return String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func newAddress(_ type: String = "bech32") throws -> BitcoinAddress {
        try BitcoinAddress(try cli("getnewaddress", "", type), network: .regtest)
    }

    func id(_ text: String) throws -> TransactionID { try #require(TransactionID(text)) }

    func reader(directory: URL? = nil) throws -> CoreReader {
        try CoreReader(
            network: .regtest, url: url, credentialsFile: cookie, directory: directory, logger: Logger(label: "test")
        )
    }
}

// One at a time: waiting for the node's tools blocks a thread.
@Suite(.enabled(if: binaries != nil), .serialized)
struct BitcoinCoreTests {
    @Test func followsPaymentsFromMempoolToConfirmation() async throws {
        let node = try Node(port: 28501)
        let reader = try node.reader()
        await #expect(throws: ProviderError.unavailable) { try await reader.chainStatus() }

        try node.cli("generatetoaddress", "101", try node.newAddress().text)
        try await reader.update()
        let status = try await reader.chainStatus()
        #expect(status.value.latestBlock.height == 101)
        #expect(status.value.sync == .synced && status.value.progress == 1)
        #expect(status.source == "bitcoin-core")

        // Every kind of address, starting empty.
        for type in ["legacy", "p2sh-segwit", "bech32", "bech32m"] {
            let address = try node.newAddress(type)
            #expect(try await reader.balance(of: address).value
                == AddressBalance(confirmed: .zero, pending: .zero, transactionCount: 0))
            #expect(try await reader.unspentOutputs(of: address).value.isEmpty)
            let id = try node.id(try node.cli("sendtoaddress", address.text, "0.12345678"))
            try await reader.update()
            #expect(try await reader.balance(of: address).value
                == AddressBalance(confirmed: .zero, pending: Satoshis(12_345_678), transactionCount: 1))
            let output = try #require(try await reader.unspentOutputs(of: address).value.first)
            #expect(output.transactionID == id && output.confirmations == 0 && output.block == nil)
            #expect(try await reader.transaction(id).value.status == .pending)
        }
        #expect(try await reader.chainStatus().value.mempool?.transactionCount == 4)

        let address = try node.newAddress()
        let id = try node.id(try node.cli("sendtoaddress", address.text, "1"))
        for confirmations in 1...3 {
            try node.cli("-generate", "1")
            try await reader.update()
            #expect(try await reader.balance(of: address).value
                == AddressBalance(confirmed: Satoshis(100_000_000), pending: .zero, transactionCount: 1))
            #expect(try await reader.unspentOutputs(of: address).value.map(\.confirmations) == [confirmations])
            #expect(try await reader.transaction(id).value.confirmations == confirmations)
        }
        await #expect(throws: NetworkError.notFound) {
            try await reader.transaction(try node.id(String(repeating: "1", count: 64)))
        }
        try await matchesNode(reader, node)
    }

    @Test func tracksSpendingAndReplacement() async throws {
        let node = try Node(port: 28502)
        let reader = try node.reader()
        try node.cli("generatetoaddress", "101", try node.newAddress().text)
        let address = try node.newAddress()
        let funding = try node.id(try node.cli("sendtoaddress", address.text, "2"))
        try node.cli("-generate", "1")
        try await reader.update()
        let output = try #require(try await reader.unspentOutputs(of: address).value.first)

        // Spends exactly that output, and leaves the fee to the difference.
        func spend(to destination: BitcoinAddress, _ amount: String) throws -> TransactionID {
            let input = #"[{"txid":"\#(output.transactionID)","vout":\#(output.index),"sequence":1}]"#
            let raw = try node.cli("createrawtransaction", input, #"{"\#(destination.text)":\#(amount)}"#)
            let signed = try node.cli("signrawtransactionwithwallet", raw)
            let hex = try #require(try JSONSerialization.jsonObject(with: Data(signed.utf8)) as? [String: Any])["hex"]
            return try node.id(try node.cli("sendrawtransaction", try #require(hex as? String)))
        }
        let first = try node.newAddress(), second = try node.newAddress()
        let replaced = try spend(to: first, "1.9999")
        try await reader.update()
        #expect(try await reader.balance(of: address).value
            == AddressBalance(confirmed: Satoshis(200_000_000), pending: Satoshis(-200_000_000), transactionCount: 2))
        #expect(try await reader.unspentOutputs(of: address).value.isEmpty)
        #expect(try await reader.transaction(funding).value.outputs[output.index].spentBy == replaced)
        #expect(try await reader.transaction(replaced).value.fee == Satoshis(10_000))

        // A higher fee replaces it: the first payment disappears entirely.
        let replacement = try spend(to: second, "1.999")
        try await reader.update()
        #expect(try await reader.balance(of: first).value.transactionCount == 0)
        await #expect(throws: NetworkError.notFound) { try await reader.transaction(replaced) }
        #expect(try await reader.balance(of: second).value.pending == Satoshis(199_900_000))

        try node.cli("-generate", "1")
        try await reader.update()
        #expect(try await reader.balance(of: address).value
            == AddressBalance(confirmed: .zero, pending: .zero, transactionCount: 2))
        let spent = try await reader.transaction(funding).value.outputs[output.index]
        #expect(spent.isSpent == true && spent.spentBy == replacement)
        let history = try await reader.transactions(of: address, after: nil).value.transactions
        #expect(history.map(\.id) == [replacement, funding])
        #expect(try history.map { try AddressTransaction($0, for: address).netAmount.value }
            == [-200_000_000, 200_000_000])
        try await matchesNode(reader, node)
    }

    /// The whole path of a payment: new key, its address, coins, signature, server, node, block.
    @Test func sendsFromANewWallet() async throws {
        let node = try Node(port: 28506)
        let core = try node.reader()
        try node.cli("generatetoaddress", "101", try node.newAddress().text)

        let key = try WalletKey(RecoveryPhrase())
        let own = try BitcoinAddress(publicKeyHash: key.publicKeyHash, network: .regtest)
        for amount in ["0.4", "0.3", "0.2"] { try node.cli("sendtoaddress", own.text, amount) }
        try await core.update()

        let file = try TokenFile()
        let server = try BackendServer.application(
            readers: [.regtest: core], tokens: AccessTokens(file: file.url), lifetimes: .none,
            logger: Logger(label: "test")
        )
        try await server.test(.live) { client in
            let port = try #require(client.port)
            let url = try #require(URL(string: "http://localhost:\(port)"))
            let app = BackendReader(
                network: .regtest, connection: .init(url: url, accessToken: Sensitive(file.token)),
                client: HTTPClient()
            )
            func coins() async throws -> [UnspentOutput] { try await app.unspentOutputs(of: own).value }

            // Unconfirmed coins are not spent.
            let target = try node.newAddress("bech32m")
            let unconfirmed = try await coins()
            #expect(unconfirmed.count == 3)
            #expect(throws: PaymentError.insufficientFunds) {
                try Payment(to: target, amount: Satoshis(1000), from: unconfirmed, feeRate: 2)
            }
            try node.cli("-generate", "1")
            try await core.update()

            // Two inputs with change, then everything that is left, to every kind of address.
            let payment = try Payment(
                to: target, amount: Satoshis(60_000_000), from: try await coins(), feeRate: 2
            )
            #expect(payment.coins.count == 2 && payment.change != nil)
            let signed = try key.sign(payment)
            try await app.broadcast(signed)
            try await app.broadcast(signed) // Sending it twice pays once.
            try await core.update()
            let pending = try await app.transaction(signed.id).value
            #expect(pending.status == .pending && pending.fee == payment.fee)
            #expect((payment.virtualSize - 1...payment.virtualSize).contains(pending.virtualSize))
            #expect(try await app.balance(of: target).value.pending == Satoshis(60_000_000))

            // The same coins cannot be spent again without a higher fee.
            let double = try key.sign(Payment(
                to: try node.newAddress(), amount: Satoshis(60_000_000), from: payment.coins, feeRate: 2
            ))
            await #expect(throws: NetworkError.rejected) { try await app.broadcast(double) }

            for type in ["legacy", "p2sh-segwit", "bech32"] {
                try node.cli("-generate", "1")
                try await core.update()
                let next = try node.newAddress(type)
                let available = try await coins()
                let amount = type == "bech32"
                    ? try #require(Payment.maximum(from: available, feeRate: 1.5, to: next)) : Satoshis(1_000_000)
                let payment = try Payment(to: next, amount: amount, from: available, feeRate: 1.5)
                try await app.broadcast(key.sign(payment))
                try node.cli("-generate", "1")
                try await core.update()
                #expect(try await app.balance(of: next).value.confirmed == amount)
            }
            let balance = try await app.balance(of: own).value
            #expect(balance.total == .zero && balance.transactionCount == 7)
        }
    }

    @Test func followsReorganisationsAndRestarts() async throws {
        let node = try Node(port: 28503)
        let directory = node.directory.appending(path: "index")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var reader = try node.reader(directory: directory)
        try node.cli("generatetoaddress", "101", try node.newAddress().text)
        try await reader.update()

        let address = try node.newAddress()
        try node.cli("sendtoaddress", address.text, "3")
        try node.cli("-generate", "2")
        try await reader.update()
        #expect(try await reader.balance(of: address).value.confirmed == Satoshis(300_000_000))

        // The two blocks lose against a longer branch without the payment.
        try node.cli("invalidateblock", try node.cli("getblockhash", "102"))
        for _ in 0..<3 { try node.cli("generateblock", try node.newAddress().text, "[]") }
        try await reader.update()
        #expect(try await reader.chainStatus().value.latestBlock.height == 104)
        #expect(try await reader.balance(of: address).value
            == AddressBalance(confirmed: .zero, pending: Satoshis(300_000_000), transactionCount: 1))
        try node.cli("-generate", "1")

        // Continues from the saved index after a restart of both.
        try node.stop()
        await #expect(throws: ProviderError.unavailable) { try await reader.update() }
        try node.start()
        try node.cli("loadwallet", "test")
        reader = try node.reader(directory: directory)
        try await reader.update()
        #expect(try await reader.balance(of: address).value.confirmed == Satoshis(300_000_000))
        try await matchesNode(reader, node)

        // The file of one network is never used for another.
        #expect(throws: ProviderError.wrongNetwork) {
            try ChainIndex(path: directory.appending(path: "regtest.sqlite").path(), network: .signet)
        }
    }

    @Test func pagesThroughLongHistories() async throws {
        let node = try Node(port: 28504)
        let reader = try node.reader()
        let miner = try node.newAddress()
        try node.cli("generatetoaddress", "130", miner.text)
        try node.cli("sendtoaddress", miner.text, "1")
        try await reader.update()

        var ids: [TransactionID] = [], sizes: [Int] = []
        var cursor: TransactionID?
        repeat {
            let page = try await reader.transactions(of: miner, after: cursor).value
            ids += page.transactions.map(\.id)
            sizes.append(page.transactions.count)
            cursor = page.next
        } while cursor != nil
        #expect(sizes == [25, 25, 25, 25, 25, 6])
        #expect(Set(ids).count == 131)
        #expect(try await reader.transaction(ids[0]).value.status == .pending)
        await #expect(throws: ProviderError.unknownCursor) {
            try await reader.transactions(of: miner, after: try node.id(String(repeating: "2", count: 64)))
        }
        try await matchesNode(reader, node)
    }

    @Test func estimatesFeesOnlyWithData() async throws {
        let node = try Node(port: 28505)
        let reader = try node.reader()
        await #expect(throws: ProviderError.unavailable) { try await reader.feeEstimates() }
        try await reader.update()
        await #expect(throws: ProviderError.noFeeEstimate) { try await reader.feeEstimates() }
        await #expect(throws: ProviderError.wrongNetwork) {
            try await CoreReader(
                network: .signet, url: node.url, credentialsFile: node.cookie, directory: nil,
                logger: Logger(label: "test")
            ).update()
        }
        let wrong = node.directory.appending(path: "wrong")
        try Data("user:wrong".utf8).write(to: wrong)
        await #expect(throws: NetworkError.unauthorized) {
            try await CoreReader(
                network: .regtest, url: node.url, credentialsFile: wrong, directory: nil,
                logger: Logger(label: "test")
            ).update()
        }
    }

    /// Compares every unspent output of the wallet, and the total supply, with Bitcoin Core's own records.
    private func matchesNode(_ reader: CoreReader, _ node: Node) async throws {
        struct Unspent: Decodable { let txid: String, vout: Int, address: String, amount: Decimal, confirmations: Int }
        let list = try JSONDecoder().decode([Unspent].self, from: Data(
            try node.cli("listunspent", "0", "9999999", "[]", "true", #"{"include_immature_coinbase":true}"#).utf8
        ))
        #expect(!list.isEmpty)
        let expected = Dictionary(grouping: list, by: \.address)
        for (text, outputs) in expected {
            let found = try await reader.unspentOutputs(of: BitcoinAddress(text, network: .regtest)).value
            #expect(Set(found.map { "\($0.id) \($0.value.value) \($0.confirmations)" }) == Set(outputs.map {
                "\($0.txid):\($0.vout) \(Satoshis(bitcoin: $0.amount)?.value ?? -1) \($0.confirmations)"
            }))
            #expect(try await reader.balance(of: BitcoinAddress(text, network: .regtest)).value.total
                == found.total())
        }
    }
}
