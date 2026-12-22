/// Decodes and encodes native SegWit addresses: Bech32 (BIP-173) and Bech32m (BIP-350).
struct SegwitAddress: Equatable {
    let prefix: String
    let version: UInt8
    let program: [UInt8]

    private static let alphabet = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"
    private static let digits: [Character: UInt8] = {
        return Dictionary(uniqueKeysWithValues: alphabet.enumerated().map { ($1, UInt8($0)) })
    }()

    init?(_ text: String) {
        // The spec forbids mixing upper and lower case.
        guard text.utf8.count <= 90, text.allSatisfy(\.isASCII),
              text == text.lowercased() || text == text.uppercased() else { return nil }
        let text = text.lowercased()

        guard let separator = text.lastIndex(of: "1") else { return nil }
        let prefix = String(text[..<separator])
        let encoded = text[text.index(after: separator)...]
        let values = encoded.compactMap { Self.digits[$0] }
        guard !prefix.isEmpty, values.count == encoded.count, values.count >= 7 else { return nil }

        let version = values[0]
        // Version 0 uses the Bech32 checksum constant, later versions Bech32m.
        let expectedChecksum: UInt32 = version == 0 ? 1 : 0x2bc8_30a3
        guard version <= 16,
              Self.checksum(prefix: prefix, values: values) == expectedChecksum,
              let program = Self.regroup(values[1..<(values.count - 6)]),
              (2...40).contains(program.count),
              version != 0 || program.count == 20 || program.count == 32 else { return nil }

        self.prefix = prefix
        self.version = version
        self.program = program
    }

    /// The address of a version 0 program.
    static func encode(prefix: String, program: [UInt8]) -> String {
        var values: [UInt8] = [0]
        var (buffer, bitCount) = (UInt32(0), UInt32(0))
        for byte in program {
            buffer = (buffer << 8 | UInt32(byte)) & 0xfff
            bitCount += 8
            while bitCount >= 5 {
                bitCount -= 5
                values.append(UInt8(buffer >> bitCount & 31))
            }
        }
        if bitCount > 0 { values.append(UInt8(buffer << (5 - bitCount) & 31)) }
        let checksum = checksum(prefix: prefix, values: values + [UInt8](repeating: 0, count: 6)) ^ 1
        values += (0..<6).map { UInt8(checksum >> (5 * (5 - UInt32($0))) & 31) }
        let characters = Array(alphabet)
        return prefix + "1" + String(values.map { characters[Int($0)] })
    }

    private static func checksum(prefix: String, values: [UInt8]) -> UInt32 {
        let generators: [UInt32] = [0x3b6a_57b2, 0x2650_8e6d, 0x1ea1_19fa, 0x3d42_33dd, 0x2a14_62b3]
        let expandedPrefix = prefix.utf8.map { $0 >> 5 } + [0] + prefix.utf8.map { $0 & 31 }
        var checksum: UInt32 = 1
        for value in expandedPrefix + values {
            let top = checksum >> 25
            checksum = (checksum & 0x1ff_ffff) << 5 ^ UInt32(value)
            for (bit, generator) in generators.enumerated() where top >> UInt32(bit) & 1 == 1 {
                checksum ^= generator
            }
        }
        return checksum
    }

    /// Converts 5-bit groups to bytes; padding must be shorter than 5 bits and all zero.
    private static func regroup(_ values: ArraySlice<UInt8>) -> [UInt8]? {
        var buffer: UInt32 = 0
        var bitCount: UInt32 = 0
        var bytes: [UInt8] = []
        for value in values {
            buffer = (buffer << 5 | UInt32(value)) & 0xfff
            bitCount += 5
            if bitCount >= 8 {
                bitCount -= 8
                bytes.append(UInt8(truncatingIfNeeded: buffer >> bitCount))
            }
        }
        guard bitCount < 5, buffer & ((1 << bitCount) - 1) == 0 else { return nil }
        return bytes
    }
}
