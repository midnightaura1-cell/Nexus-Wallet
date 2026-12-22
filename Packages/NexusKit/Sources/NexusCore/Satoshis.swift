import Foundation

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

    /// Returns `nil` if the amount is not a whole number of satoshis or is out of range.
    public init?(bitcoin: Decimal) {
        var scaled = bitcoin * Decimal(Self.perBitcoin)
        var whole = Decimal()
        NSDecimalRound(&whole, &scaled, 0, .plain)
        guard whole == scaled, whole.magnitude <= Decimal(Int64.max) else { return nil }
        guard let value = Int64(whole.description) else { return nil }
        self.value = value
    }

    /// The exact amount in BTC.
    public var bitcoin: Decimal { Decimal(value) / Decimal(Self.perBitcoin) }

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
}

/// Coded as a plain number of satoshis.
extension Satoshis {
    public init(from decoder: any Decoder) throws {
        self.init(try decoder.singleValueContainer().decode(Int64.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// How bitcoin amounts are written.
public enum BitcoinUnit: String, CaseIterable, Identifiable, Sendable {
    case bitcoin, satoshis

    public var id: Self { self }

    public var name: String { self == .bitcoin ? "BTC" : "sats" }

    /// For example `0.00012345 BTC` or `12,345 sats`.
    public func text(for amount: Satoshis, locale: Locale = .autoupdatingCurrent) -> String {
        let number = switch self {
        case .bitcoin:
            amount.bitcoin.formatted(.number.precision(.fractionLength(2...8)).locale(locale))
        case .satoshis:
            amount.value.formatted(.number.locale(locale))
        }
        return "\(number) \(name)"
    }
}
