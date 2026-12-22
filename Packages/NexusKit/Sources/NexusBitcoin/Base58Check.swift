/// Decodes the Base58Check format used by legacy (P2PKH and P2SH) addresses.
enum Base58Check {
    private static let digits: [Character: Int] = {
        let alphabet = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
        return Dictionary(uniqueKeysWithValues: alphabet.enumerated().map { ($1, $0) })
    }()

    /// Returns version byte plus payload, or `nil` if the text or checksum is invalid.
    static func decode(_ text: String) -> [UInt8]? {
        // Big-endian base-256 number, built one base-58 digit at a time.
        var bytes: [UInt8] = []
        for character in text {
            guard var carry = digits[character] else { return nil }
            for index in bytes.indices.reversed() {
                carry += Int(bytes[index]) * 58
                bytes[index] = UInt8(carry & 0xff)
                carry >>= 8
            }
            while carry > 0 {
                bytes.insert(UInt8(carry & 0xff), at: 0)
                carry >>= 8
            }
        }
        let leadingZeros = text.prefix { $0 == "1" }.count
        bytes.insert(contentsOf: repeatElement(0, count: leadingZeros), at: 0)

        guard bytes.count > 4 else { return nil }
        let payload = Array(bytes.dropLast(4))
        guard SHA256Digest.doubleHash(payload).prefix(4) == bytes.suffix(4) else { return nil }
        return payload
    }
}
