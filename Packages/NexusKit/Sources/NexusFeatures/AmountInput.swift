import Foundation

/// Why typed text is not a usable amount.
public enum AmountInputError: Error, Equatable, Sendable {
    case empty
    case invalid
    case tooManyDecimals(allowed: Int)
    case notPositive

    public var message: String {
        switch self {
        case .empty: "Enter an amount."
        case .invalid: "Enter a number, without spaces or thousands separators."
        case .tooManyDecimals(0): "Use a whole number."
        case .tooManyDecimals(let allowed): "Use no more than \(allowed) decimal places."
        case .notPositive: "Enter an amount greater than zero."
        }
    }
}

public enum AmountInput {
    /// Reads an amount typed by a person.
    ///
    /// Only the locale's own decimal separator is accepted. Guessing would be
    /// dangerous: "1.234" is one thousand in German and just over one in English.
    public static func parse(
        _ text: String, maxDecimals: Int, locale: Locale = .autoupdatingCurrent
    ) throws(AmountInputError) -> Decimal {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw .empty }

        let parts = text.components(separatedBy: locale.decimalSeparator ?? ".")
        guard parts.count <= 2, parts.contains(where: { !$0.isEmpty }) else { throw .invalid }
        // Keyboards in some languages type non-ASCII digits.
        var digits: [String] = []
        for part in parts {
            let values = part.compactMap(\.wholeNumberValue)
            guard values.count == part.count, values.allSatisfy({ (0...9).contains($0) }) else { throw .invalid }
            digits.append(values.map(String.init).joined())
        }
        let decimals = digits.count == 2 ? digits[1] : ""
        guard decimals.count <= maxDecimals else { throw .tooManyDecimals(allowed: maxDecimals) }
        // Decimal is exact up to 38 digits.
        guard digits[0].count <= 18,
              let amount = Decimal(string: "0\(digits[0]).\(decimals)0", locale: Locale(identifier: "en_US_POSIX"))
        else { throw .invalid }
        guard amount > 0 else { throw .notPositive }
        return amount
    }
}
