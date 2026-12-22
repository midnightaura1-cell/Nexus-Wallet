import Foundation
import NexusBitcoin
import NexusCore
import NexusSecurity
import Testing
@testable import NexusSigning

private func bytes(_ hex: String) throws -> [UInt8] { try #require([UInt8](hex: hex)) }
/// The published example phrase of BIP-39. Never use it for anything of value.
private let example = String(repeating: "abandon ", count: 11) + "about"

/// Made once, because it takes seconds in debug builds on Linux.
private let sharedKey = Result { try WalletKey(RecoveryPhrase(Sensitive(example))) }
private func exampleKey() throws -> WalletKey { try sharedKey.get() }

private func coin(
    _ value: Int64, id: Character = "a", index: Int = 0, address: String, isConfirmed: Bool = true
) throws -> UnspentOutput {
    UnspentOutput(
        transactionID: try #require(TransactionID(String(repeating: id, count: 64))), index: index,
        address: address, value: Satoshis(value),
        block: isConfirmed ? BlockReference(height: 5, time: .now) : nil, tipHeight: 9
    )
}

@Suite struct KeyTests {
    /// https://homes.esat.kuleuven.be/~bosselae/ripemd160.html
    @Test(arguments: [
        ("", "9c1185a5c5e9fc54612808977ee8f548b2258d31"),
        ("abc", "8eb208f7e05d987a9b044a8e98c6b087f15a0bfc"),
        ("abcdefghijklmnopqrstuvwxyz", "f71c27109c692c1b56bbdceb5b9d2865b3708dbc"),
        (String(repeating: "1234567890", count: 8), "9b752e45573d4b39f4dbd3323cab82bf63326bfb"),
    ])
    func ripemd160(text: String, hash: String) {
        #expect(Hashing.ripemd160(Array(text.utf8)).hexText == hash)
    }

    /// The English vectors linked from BIP-39, whose passphrase is "TREZOR".
    @Test func phraseVectors() throws {
        let file = try #require(Bundle.module.url(forResource: "bip39-vectors", withExtension: "json"))
        let vectors = try JSONDecoder().decode([[String]].self, from: Data(contentsOf: file))
        #expect(vectors.count == 24)
        for vector in vectors {
            #expect(RecoveryPhrase(entropy: try bytes(vector[0])).text.reveal() == vector[1])
            #expect(try RecoveryPhrase(Sensitive(vector[1])).seed(passphrase: "TREZOR").hexText == vector[2])
        }
    }

    @Test func refusesWrongPhrases() throws {
        func parse(_ text: String) throws { _ = try RecoveryPhrase(Sensitive(text)) }
        try parse("  " + example.uppercased() + "\n")
        #expect(throws: RecoveryPhrase.ValidationError.wordCount) { try parse("abandon about") }
        #expect(throws: RecoveryPhrase.ValidationError.unknownWord(position: 2)) {
            try parse(example.replacingOccurrences(of: "abandon abandon", with: "abandon abandom", options: .anchored))
        }
        #expect(throws: RecoveryPhrase.ValidationError.checksum) { try parse(String(repeating: "abandon ", count: 12)) }
    }

    @Test func newPhrasesAreValidAndDifferent() throws {
        let phrases = (0..<20).map { _ in RecoveryPhrase() }
        #expect(Set(phrases.map { $0.text.reveal() }).count == 20)
        for phrase in phrases {
            #expect(phrase.words.reveal().count == 12)
            #expect(try RecoveryPhrase(phrase.text).text.reveal() == phrase.text.reveal())
        }
        #expect(!"\(phrases[0])".contains(phrases[0].words.reveal()[0] + "\""))
    }

    /// Test vectors of BIP-84, which are for mainnet.
    @Test func derivesPublishedKeys() throws {
        let seed = try RecoveryPhrase(Sensitive(example)).seed()
        func key(_ change: UInt32, _ index: UInt32) throws -> WalletKey {
            let hardened = WalletKey.hardened
            return try WalletKey(seed: seed, path: [84 | hardened, hardened, hardened, change, index])
        }
        #expect(try key(0, 0).publicKey.hexText
            == "0330d54fd0dd420a6e5f8d3624f5f3482cae350f79d5f0753bf5beef9c2d91af3c")
        #expect(try key(0, 1).publicKey.hexText
            == "03e775fd51f0dfb8cd865d9ff1cca2a158cf651fe997fdc9fee9c1d3b5e995ea77")
        #expect(try key(1, 0).publicKey.hexText
            == "03025324888e429ab8e3dbaf1f7802648b9cd01e9b418485c5fa4c1b9b5700e1a6")
    }

    @Test func makesTestAddressesOnly() throws {
        let hash = try exampleKey().publicKeyHash
        #expect(try BitcoinAddress(publicKeyHash: hash, network: .testnet4).text
            == "tb1q6rz28mcfaxtmd6v789l9rrlrusdprr9pqcpvkl")
        #expect(try BitcoinAddress(publicKeyHash: hash, network: .regtest).text.hasPrefix("bcrt1q"))
        #expect(throws: SigningError.mainnetDisabled) { try BitcoinAddress(publicKeyHash: hash, network: .mainnet) }
    }

    /// The signature for the second input of BIP-143's native P2WPKH example.
    @Test func signsPublishedExample() throws {
        let key = try WalletKey(
            secret: try bytes("619c335025c7f4012e556c2a58b2506e30b8511b53ade95ea316fd8c3286feb9")
        )
        #expect(key.publicKey.hexText == "025476c2e83188368da1ff3e292e7acafcdb3566bb0ad253f62fc70f07aeee6357")
        let hash = try bytes("c37af31116d1b27caf68aae9e3ac82f1477929014d5b917657d0eb49478cb670")
        #expect(try key.sign(hash).hexText == "304402203609e17b84f6a7d30c80bfa610b5b4542f32a8a0d5447a12fb1366d7f01cc44a"
            + "0220573a954c4518331561406f90300e8f3358f51928d43c212a8caed02de67eebee01")
    }
}

@Suite struct PaymentTests {
    private let recipient = "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx"

    private func setUp() throws -> (key: WalletKey, own: BitcoinAddress, recipient: BitcoinAddress) {
        let key = try exampleKey()
        return (
            key, try BitcoinAddress(publicKeyHash: key.publicKeyHash, network: .testnet4),
            try BitcoinAddress(recipient, network: .testnet4)
        )
    }

    @Test func givesChangeAndAddsUp() throws {
        let (key, own, recipient) = try setUp()
        let coins = [
            try coin(10_000, id: "a", address: own.text), try coin(50_000, id: "b", index: 3, address: own.text),
            try coin(900_000, id: "c", address: own.text, isConfirmed: false),
        ]
        let payment = try Payment(to: recipient, amount: Satoshis(20_000), from: coins, feeRate: 2.5)
        #expect(payment.coins.map(\.value.value) == [50_000]) // Largest confirmed coin only.
        #expect(payment.virtualSize == 141)
        #expect(payment.fee == Satoshis(353))
        #expect(payment.change == Satoshis(50_000 - 20_000 - 353))

        let signed = try key.sign(payment)
        #expect(signed.hex.contains("0014751e76e8199196d454941c45d1b3a323f1433bd6")) // The recipient's script.
        #expect(!signed.hex.contains(example))
        #expect(SignedTransaction(hex: signed.hex.uppercased())?.id == signed.id)
        #expect(SignedTransaction(hex: String(signed.hex.dropLast(2))) == nil)
        #expect(SignedTransaction(hex: signed.hex + "00") == nil)
        #expect(SignedTransaction(hex: "") == nil && SignedTransaction(hex: "zz") == nil)
    }

    @Test func leavesOutTinyChange() throws {
        let (_, own, recipient) = try setUp()
        let coins = [try coin(10_500, address: own.text)]
        let payment = try Payment(to: recipient, amount: Satoshis(10_000), from: coins, feeRate: 1)
        #expect(payment.change == nil && payment.fee == Satoshis(500) && payment.virtualSize == 110)
    }

    @Test func sendsTheMaximum() throws {
        let (_, own, recipient) = try setUp()
        let coins = try [30_000, 20_000, 10_000].map { try coin($0, id: "a", index: Int($0), address: own.text) }
        let maximum = try #require(Payment.maximum(from: coins, feeRate: 3, to: recipient))
        let payment = try Payment(to: recipient, amount: maximum, from: coins, feeRate: 3)
        #expect(payment.coins.count == 3 && payment.change == nil)
        #expect(payment.fee.adding(maximum) == Satoshis(60_000))
        #expect(throws: PaymentError.insufficientFunds) {
            try Payment(to: recipient, amount: Satoshis(maximum.value + 1), from: coins, feeRate: 3)
        }
        #expect(Payment.maximum(from: [], feeRate: 3) == nil)
    }

    @Test func refusesUnusableRequests() throws {
        let (key, own, recipient) = try setUp()
        let coins = [try coin(100_000, address: own.text)]
        #expect(throws: PaymentError.amountTooSmall) {
            try Payment(to: recipient, amount: Satoshis(545), from: coins, feeRate: 1)
        }
        for rate in [0, -1, 1001, .nan, .infinity] {
            #expect(throws: PaymentError.unusableFeeRate) {
                try Payment(to: recipient, amount: Satoshis(1000), from: coins, feeRate: rate)
            }
        }
        // Coins of another address, and any mainnet payment, are never signed.
        let foreign = try Payment(
            to: recipient, amount: Satoshis(1000), from: [try coin(100_000, address: recipient.text)], feeRate: 1
        )
        #expect(throws: SigningError.foreignCoins) { try key.sign(foreign) }
        let mainnet = try BitcoinAddress("bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", network: .mainnet)
        let real = try Payment(to: mainnet, amount: Satoshis(1000), from: coins, feeRate: 1)
        #expect(throws: SigningError.mainnetDisabled) { try key.sign(real) }
    }
}
