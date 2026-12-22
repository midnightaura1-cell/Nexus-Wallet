import Foundation
import NexusBitcoin
import NexusSecurity

/// Twelve to 24 words from which every key of a wallet is made (BIP-39).
/// Whoever has them can spend the wallet's coins.
public struct RecoveryPhrase: Sendable {
    public enum ValidationError: Error, Equatable, Sendable {
        case wordCount
        /// A word is not in the list. Holds its position, never the word.
        case unknownWord(position: Int)
        /// Every word exists, but together they contain a mistake.
        case checksum
    }

    public let words: Sensitive<[String]>

    /// Makes a new phrase of 12 words from the system's secure random generator.
    public init() {
        var generator = SystemRandomNumberGenerator()
        self.init(entropy: (0..<16).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    init(entropy: [UInt8]) {
        let checksumBits = entropy.count / 4
        let bits = Self.bits(entropy) + Self.bits(SHA256Digest.hash(entropy)).prefix(checksumBits)
        words = Sensitive(stride(from: 0, to: bits.count, by: 11).map { start in
            WordList.english[bits[start..<(start + 11)].reduce(0) { $0 << 1 | ($1 ? 1 : 0) }]
        })
    }

    /// Reads a phrase somebody typed. Upper case and extra spaces do not matter.
    public init(_ text: Sensitive<String>) throws(ValidationError) {
        let words = text.reveal().lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard [12, 15, 18, 21, 24].contains(words.count) else { throw .wordCount }
        var bits: [Bool] = []
        for (position, word) in words.enumerated() {
            guard let index = WordList.english.firstIndex(of: word) else {
                throw .unknownWord(position: position + 1)
            }
            bits += (0..<11).map { index >> (10 - $0) & 1 == 1 }
        }
        let entropyBits = bits.count * 32 / 33
        let entropy = stride(from: 0, to: entropyBits, by: 8).map { start in
            bits[start..<(start + 8)].reduce(UInt8(0)) { $0 << 1 | ($1 ? 1 : 0) }
        }
        let checksum = Self.bits(SHA256Digest.hash(entropy)).prefix(bits.count - entropyBits)
        guard bits.suffix(from: entropyBits).elementsEqual(checksum) else { throw .checksum }
        self.words = Sensitive(words)
    }

    public var text: Sensitive<String> { words.map { $0.joined(separator: " ") } }

    /// - Parameter passphrase: The optional extra word of BIP-39. The app does not use one.
    func seed(passphrase: String = "") -> [UInt8] {
        Hashing.pbkdf2(
            password: Array(text.reveal().decomposedStringWithCompatibilityMapping.utf8),
            salt: Array(("mnemonic" + passphrase).decomposedStringWithCompatibilityMapping.utf8), rounds: 2048
        )
    }

    private static func bits(_ bytes: [UInt8]) -> [Bool] {
        bytes.flatMap { byte in (0..<8).map { byte >> (7 - $0) & 1 == 1 } }
    }
}
