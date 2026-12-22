/// An amount of bitcoin in satoshis (1 BTC = 100,000,000 sats).
///
/// Amounts are always integers. Floating point is never used for money.
public struct Satoshis: Hashable, Comparable, Codable, Sendable {
    public static let perBitcoin: Int64 = 100_000_000
    public static let zero = Satoshis(0)

    public let value: Int64

    public init(_ value: Int64) {
        self.value = value
    }

    public static func < (lhs: Satoshis, rhs: Satoshis) -> Bool {
        lhs.value < rhs.value
    }

    /// Adds two amounts, returning `nil` on overflow (amounts can come from a server).
    public func adding(_ other: Satoshis) -> Satoshis? {
        let (sum, overflow) = value.addingReportingOverflow(other.value)
        return overflow ? nil : Satoshis(sum)
    }

    /// Subtracts an amount, returning `nil` on overflow.
    public func subtracting(_ other: Satoshis) -> Satoshis? {
        let (difference, overflow) = value.subtractingReportingOverflow(other.value)
        return overflow ? nil : Satoshis(difference)
    }

    /// Exact decimal BTC text with eight decimals, for example `-0.00012345`.
    public var bitcoinText: String {
        let magnitude = value.magnitude
        let unit = UInt64(Self.perBitcoin)
        let fraction = String(magnitude % unit)
        let padding = String(repeating: "0", count: 8 - fraction.count)
        return "\(value < 0 ? "-" : "")\(magnitude / unit).\(padding)\(fraction)"
    }
}
