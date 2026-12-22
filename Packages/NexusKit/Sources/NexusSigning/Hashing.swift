#if canImport(CryptoKit)
import CryptoKit
import Foundation
#endif

/// The hash functions that keys need besides SHA-256.
enum Hashing {
    static func hmacSHA512(key: [UInt8], _ message: [UInt8]) -> [UInt8] {
        #if canImport(CryptoKit)
        Array(HMAC<SHA512>.authenticationCode(for: message, using: SymmetricKey(data: key)))
        #else
        portableHMAC(key: key, message)
        #endif
    }

    /// PBKDF2 with HMAC-SHA512 and one block of output, as BIP-39 uses it.
    static func pbkdf2(password: [UInt8], salt: [UInt8], rounds: Int) -> [UInt8] {
        var block = hmacSHA512(key: password, salt + [0, 0, 0, 1])
        var result = block
        for _ in 1..<rounds {
            block = hmacSHA512(key: password, block)
            for index in result.indices { result[index] ^= block[index] }
        }
        return result
    }

    /// RIPEMD-160, which Apple's libraries do not offer.
    /// https://homes.esat.kuleuven.be/~bosselae/ripemd160.html
    static func ripemd160(_ message: [UInt8]) -> [UInt8] {
        var padded = message + [0x80]
        while padded.count % 64 != 56 { padded.append(0) }
        let bitCount = UInt64(message.count) * 8
        for shift in stride(from: UInt64(0), to: 64, by: 8) {
            padded.append(UInt8(truncatingIfNeeded: bitCount >> shift))
        }

        var h: [UInt32] = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0]
        for start in stride(from: 0, to: padded.count, by: 64) {
            var words = [UInt32](repeating: 0, count: 16)
            for index in 0..<64 {
                words[index / 4] |= UInt32(padded[start + index]) << UInt32(index % 4 * 8)
            }
            let left = line(h, words, leftWords, leftShifts, leftConstants, isReversed: false)
            let right = line(h, words, rightWords, rightShifts, rightConstants, isReversed: true)
            let previous = h
            for index in 0..<5 {
                h[index] = previous[(index + 1) % 5] &+ left[(index + 2) % 5] &+ right[(index + 3) % 5]
            }
        }
        return h.flatMap { word in withUnsafeBytes(of: word.littleEndian) { Array($0) } }
    }

    private static func line(
        _ start: [UInt32], _ words: [UInt32], _ order: [Int], _ shifts: [UInt32], _ constants: [UInt32],
        isReversed: Bool
    ) -> [UInt32] {
        var (a, b, c, d, e) = (start[0], start[1], start[2], start[3], start[4])
        for step in 0..<80 {
            let mixed = switch isReversed ? 4 - step / 16 : step / 16 {
            case 0: b ^ c ^ d
            case 1: (b & c) | (~b & d)
            case 2: (b | ~c) ^ d
            case 3: (b & d) | (c & ~d)
            default: b ^ (c | ~d)
            }
            let sum = a &+ mixed &+ words[order[step]] &+ constants[step / 16]
            let next = rotate(sum, shifts[step]) &+ e
            (a, e, d, c, b) = (e, d, rotate(c, 10), b, next)
        }
        return [a, b, c, d, e]
    }

    private static func rotate(_ value: UInt32, _ count: UInt32) -> UInt32 {
        value << count | value >> (32 - count)
    }

    private static let leftConstants: [UInt32] = [0, 0x5a827999, 0x6ed9eba1, 0x8f1bbcdc, 0xa953fd4e]
    private static let rightConstants: [UInt32] = [0x50a28be6, 0x5c4dd124, 0x6d703ef3, 0x7a6d76e9, 0]
    private static let leftWords = [
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
        7, 4, 13, 1, 10, 6, 15, 3, 12, 0, 9, 5, 2, 14, 11, 8,
        3, 10, 14, 4, 9, 15, 8, 1, 2, 7, 0, 6, 13, 11, 5, 12,
        1, 9, 11, 10, 0, 8, 12, 4, 13, 3, 7, 15, 14, 5, 6, 2,
        4, 0, 5, 9, 7, 12, 2, 10, 14, 1, 3, 8, 11, 6, 15, 13,
    ]
    private static let rightWords = [
        5, 14, 7, 0, 9, 2, 11, 4, 13, 6, 15, 8, 1, 10, 3, 12,
        6, 11, 3, 7, 0, 13, 5, 10, 14, 15, 8, 12, 4, 9, 1, 2,
        15, 5, 1, 3, 7, 14, 6, 9, 11, 8, 12, 2, 10, 0, 4, 13,
        8, 6, 4, 1, 3, 11, 15, 0, 5, 12, 2, 13, 9, 7, 10, 14,
        12, 15, 10, 4, 1, 5, 8, 7, 6, 2, 13, 14, 0, 3, 9, 11,
    ]
    private static let leftShifts: [UInt32] = [
        11, 14, 15, 12, 5, 8, 7, 9, 11, 13, 14, 15, 6, 7, 9, 8,
        7, 6, 8, 13, 11, 9, 7, 15, 7, 12, 15, 9, 11, 7, 13, 12,
        11, 13, 6, 7, 14, 9, 13, 15, 14, 8, 13, 6, 5, 12, 7, 5,
        11, 12, 14, 15, 14, 15, 9, 8, 9, 14, 5, 6, 8, 6, 5, 12,
        9, 15, 5, 11, 6, 8, 13, 12, 5, 12, 13, 14, 11, 8, 5, 6,
    ]
    private static let rightShifts: [UInt32] = [
        8, 9, 9, 11, 13, 15, 15, 5, 7, 7, 8, 11, 14, 14, 12, 6,
        9, 13, 15, 7, 12, 8, 9, 11, 7, 7, 12, 7, 6, 15, 13, 11,
        9, 7, 15, 11, 8, 6, 6, 14, 12, 13, 5, 14, 13, 13, 7, 5,
        15, 5, 8, 11, 14, 14, 6, 14, 6, 9, 12, 9, 12, 5, 15, 8,
        8, 5, 12, 9, 12, 5, 14, 6, 8, 13, 6, 5, 15, 13, 11, 11,
    ]
}

#if !canImport(CryptoKit)
// Lets the package run its tests on Linux. Never compiled into the apps.
extension Hashing {
    static func portableHMAC(key: [UInt8], _ message: [UInt8]) -> [UInt8] {
        let short = key.count > 128 ? sha512(key) : key
        let padded = short + [UInt8](repeating: 0, count: 128 - short.count)
        return sha512(padded.map { $0 ^ 0x5c } + sha512(padded.map { $0 ^ 0x36 } + message))
    }

    private static func sha512(_ message: [UInt8]) -> [UInt8] {
        var state: [UInt64] = primes.prefix(8).map { fraction(root: 2, of: $0) }
        var padded = message + [0x80]
        while padded.count % 128 != 120 { padded.append(0) }
        let bitCount = UInt64(message.count) * 8
        for shift in stride(from: 56, through: 0, by: -8) {
            padded.append(UInt8(truncatingIfNeeded: bitCount >> UInt64(shift)))
        }
        var w = [UInt64](repeating: 0, count: 80)
        for start in stride(from: 0, to: padded.count, by: 128) {
            for i in 0..<16 { w[i] = (0..<8).reduce(0) { $0 << 8 | UInt64(padded[start + i * 8 + $1]) } }
            for i in 16..<80 {
                let s0 = rotate(w[i - 15], 1) ^ rotate(w[i - 15], 8) ^ (w[i - 15] >> 7)
                let s1 = rotate(w[i - 2], 19) ^ rotate(w[i - 2], 61) ^ (w[i - 2] >> 6)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }
            var (a, b, c, d) = (state[0], state[1], state[2], state[3])
            var (e, f, g, h) = (state[4], state[5], state[6], state[7])
            for i in 0..<80 {
                let s1 = rotate(e, 14) ^ rotate(e, 18) ^ rotate(e, 41)
                let t1 = h &+ s1 &+ ((e & f) ^ (~e & g)) &+ roundConstants[i] &+ w[i]
                let s0 = rotate(a, 28) ^ rotate(a, 34) ^ rotate(a, 39)
                let t2 = s0 &+ ((a & b) ^ (a & c) ^ (b & c))
                (h, g, f, e, d, c, b, a) = (g, f, e, d &+ t1, c, b, a, t1 &+ t2)
            }
            for (i, value) in [a, b, c, d, e, f, g, h].enumerated() { state[i] = state[i] &+ value }
        }
        return state.flatMap { word in
            stride(from: UInt64(56), through: 0, by: -8).map { UInt8(truncatingIfNeeded: word >> $0) }
        }
    }

    private static func rotate(_ value: UInt64, _ count: UInt64) -> UInt64 {
        value >> count | value << (64 - count)
    }

    // The constants are the first 64 bits of the fractions of roots of primes, so
    // they are computed here instead of listed.
    private static let primes = (2...409).filter { n in !(2..<n).contains { n % $0 == 0 } }
    private static let roundConstants = primes.map { fraction(root: 3, of: $0) }

    /// The largest x with x^root <= prime * 2^(64 * root), without its whole part.
    private static func fraction(root: Int, of prime: Int) -> UInt64 {
        let target = [UInt64](repeating: 0, count: root) + [UInt64(prime)] // Least significant word first.
        var (whole, low) = (UInt64(0), UInt64(0))
        for bit in stride(from: 67, through: 0, by: -1) {
            var (nextWhole, nextLow) = (whole, low)
            if bit >= 64 { nextWhole |= 1 << UInt64(bit - 64) } else { nextLow |= 1 << UInt64(bit) }
            let candidate = [nextLow, nextWhole]
            let power = (1..<root).reduce(candidate) { product, _ in multiply(product, candidate) }
            if !isGreater(power, target) { (whole, low) = (nextWhole, nextLow) }
        }
        return low
    }

    private static func multiply(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
        var result = [UInt64](repeating: 0, count: a.count + b.count)
        for i in a.indices {
            var carry: UInt64 = 0
            for j in b.indices {
                let (high, low) = a[i].multipliedFullWidth(by: b[j])
                let (first, overflow1) = result[i + j].addingReportingOverflow(low)
                let (second, overflow2) = first.addingReportingOverflow(carry)
                result[i + j] = second
                carry = high + (overflow1 ? 1 : 0) + (overflow2 ? 1 : 0)
            }
            result[i + b.count] = carry
        }
        return result
    }

    private static func isGreater(_ a: [UInt64], _ b: [UInt64]) -> Bool {
        for i in stride(from: max(a.count, b.count) - 1, through: 0, by: -1) {
            let (x, y) = (i < a.count ? a[i] : 0, i < b.count ? b[i] : 0)
            if x != y { return x > y }
        }
        return false
    }
}
#endif
