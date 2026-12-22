import NexusCore
import Testing
@testable import NexusBitcoin

@Suite struct BitcoinAddressTests {
    // SegWit vectors are from BIP-173 and BIP-350.
    @Test(arguments: [
        ("1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa", .mainnet),
        ("3J98t1WpEZ73CNmQviecrnyiWrnqRhWNLy", .mainnet),
        ("bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", .mainnet),
        ("bc1p0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vqzk5jj0", .mainnet),
        ("mipcBbFg9gMiCh81Kj8tqqdgoZub1ZJRfn", .testnet4),
        ("2MzQwSSnBHWHqSAqtTVQ6v47XtaisrJa1Vc", .signet),
        ("tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx", .testnet4),
        ("tb1pqqqqp399et2xygdj5xreqhjjvcmzhxw4aywxecjdzew6hylgvsesf3hn0c", .signet),
    ] as [(String, BitcoinNetwork)])
    func acceptsValidAddresses(text: String, network: BitcoinNetwork) throws {
        #expect(try BitcoinAddress("  \(text)\n", network: network).text == text)
        let otherNetwork: BitcoinNetwork = network == .mainnet ? .testnet4 : .mainnet
        #expect(throws: BitcoinAddress.ValidationError.wrongNetwork) {
            try BitcoinAddress(text, network: otherNetwork)
        }
    }

    @Test func normalizesUppercaseSegwit() throws {
        let address = try BitcoinAddress("BC1QW508D6QEJXTDG4Y5R3ZARVARY0C5XW7KV8F3T4", network: .mainnet)
        #expect(address.text == "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4")
    }

    @Test(arguments: [
        "", "1", "bc1", "hello world", "₿",
        "1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNb", // one wrong character
        "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t5", // one wrong character
        "bc1qW508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", // mixed case
        // Invalid vectors from BIP-350:
        "tc1p0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vq5zuyut", // unknown prefix
        "bc1p0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vqh2y7hd", // Bech32 instead of Bech32m
        "tb1q0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vq24jc47", // Bech32m instead of Bech32
        "bc1p38j9r5y49hruaue7wxjce0updqjuyyx0kh56v8s25huc6995vvpql3jow4", // invalid character
        "BC130XLXVLHEMJA6C4DQV22UAPCTQUPFHLXM9H8Z3K2E72Q4K9HCZ7VQ7ZWS8R", // version 17
        "bc1pw5dgrnzv", // 1-byte program
        "BC1QR508D6QEJXTDG4Y5R3ZARVARYV98GJ9P", // 16-byte version 0 program
        "tb1p0xlxvlhemja6c4dqv22uapctqupfhlxm9h8z3k2e72q4k9hcz7vpggkg4j", // non-zero padding
        "bc1gmk9yu", // empty data
    ])
    func rejectsInvalidAddresses(text: String) {
        for network in BitcoinNetwork.allCases {
            #expect(throws: BitcoinAddress.ValidationError.malformed) {
                try BitcoinAddress(text, network: network)
            }
        }
    }

    @Test(arguments: [
        ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        ("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
         "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
    ])
    func sha256MatchesNISTVectors(message: String, expected: String) {
        let hex = SHA256Digest.hash(Array(message.utf8)).map { byte in
            String(byte >> 4, radix: 16) + String(byte & 15, radix: 16)
        }.joined()
        #expect(hex == expected)
    }
}
