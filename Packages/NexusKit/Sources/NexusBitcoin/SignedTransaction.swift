import NexusNetworking

/// A complete transaction, ready to be sent to the network.
public struct SignedTransaction: Hashable, Sendable {
    /// Larger ones are not relayed by Bitcoin nodes.
    public static let maximumBytes = 400_000

    public let hex: String
    /// Computed from the transaction itself, so it is known before anyone else sees it.
    public let id: TransactionID

    /// Checks that the text is one well-formed transaction, but not whether it is valid.
    public init?(hex: String) {
        let hex = hex.lowercased()
        guard hex.utf8.count <= Self.maximumBytes * 2, let bytes = [UInt8](hex: hex),
              let core = Self.withoutWitness(bytes),
              let id = TransactionID(Array(SHA256Digest.doubleHash(core).reversed()).hexText) else { return nil }
        self.hex = hex
        self.id = id
    }

    /// The part of the transaction that its ID is made of.
    private static func withoutWitness(_ bytes: [UInt8]) -> [UInt8]? {
        var parser = Parser(bytes: bytes)
        guard let version = parser.take(4) else { return nil }
        let hasWitness = bytes.count > 6 && bytes[4] == 0 && bytes[5] == 1
        if hasWitness { _ = parser.take(2) }
        let start = parser.position
        guard let inputs = parser.count(), inputs > 0 else { return nil }
        for _ in 0..<inputs {
            guard parser.take(36) != nil, parser.takeCounted(), parser.take(4) != nil else { return nil }
        }
        guard let outputs = parser.count(), outputs > 0 else { return nil }
        for _ in 0..<outputs {
            guard parser.take(8) != nil, parser.takeCounted() else { return nil }
        }
        let body = bytes[start..<parser.position]
        if hasWitness {
            for _ in 0..<inputs {
                guard let items = parser.count() else { return nil }
                for _ in 0..<items { guard parser.takeCounted() else { return nil } }
            }
        }
        guard let lockTime = parser.take(4), parser.position == bytes.count else { return nil }
        return Array(version + body + lockTime)
    }

    private struct Parser {
        let bytes: [UInt8]
        var position = 0

        mutating func take(_ count: Int) -> ArraySlice<UInt8>? {
            guard count >= 0, count <= bytes.count - position else { return nil }
            defer { position += count }
            return bytes[position..<(position + count)]
        }

        /// A number that cannot be larger than what is left.
        mutating func count() -> Int? {
            guard let first = take(1)?.first else { return nil }
            let size = switch first {
            case 253: 2
            case 254: 4
            case 255: 8
            default: 0
            }
            guard size > 0 else { return Int(first) }
            guard let value = take(size)?.reversed().reduce(UInt64(0), { $0 << 8 | UInt64($1) }) else { return nil }
            return value <= UInt64(bytes.count) ? Int(value) : nil
        }

        mutating func takeCounted() -> Bool { count().map { take($0) != nil } ?? false }
    }
}

/// Hands a signed transaction to the Bitcoin network. Separate from
/// `BlockchainReader`, so code that only reads cannot send.
public protocol TransactionBroadcaster: Sendable {
    /// Sending the same transaction again is harmless.
    /// - Throws: `NetworkError.rejected` if the network does not accept it.
    func broadcast(_ transaction: SignedTransaction) async throws
}

/// What the backend answers after a broadcast.
public struct BroadcastReceipt: Codable, Sendable {
    public let txid: TransactionID
    public init(txid: TransactionID) { self.txid = txid }
}

extension [UInt8] {
    package init?(hex: String) {
        let digits = Array(hex.utf8).map { byte -> UInt8? in
            switch byte {
            case 48...57: byte - 48
            case 97...102: byte - 87
            case 65...70: byte - 55
            default: nil
            }
        }
        guard digits.count.isMultiple(of: 2) else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(digits.count / 2)
        for index in stride(from: 0, to: digits.count, by: 2) {
            guard let high = digits[index], let low = digits[index + 1] else { return nil }
            bytes.append(high << 4 | low)
        }
        self = bytes
    }

    package var hexText: String {
        let digits = Array("0123456789abcdef".utf8)
        return String(decoding: flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 15)]] }, as: UTF8.self)
    }
}
