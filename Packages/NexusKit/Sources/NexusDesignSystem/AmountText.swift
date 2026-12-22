#if canImport(SwiftUI)
import NexusCore
import SwiftUI

extension EnvironmentValues {
    /// Unit used by every `AmountText`.
    @Entry public var bitcoinUnit = BitcoinUnit.bitcoin
    /// Replaces every amount with dots, for use in public.
    @Entry public var hidesAmounts = false
}

/// A bitcoin amount. Follows the unit and privacy settings.
public struct AmountText: View {
    private let amount: Satoshis
    private let isChange: Bool
    @Environment(\.bitcoinUnit) private var unit
    @Environment(\.hidesAmounts) private var hidesAmounts

    /// - Parameter isChange: Adds a plus sign and colour to positive amounts.
    public init(_ amount: Satoshis, isChange: Bool = false) {
        self.amount = amount
        self.isChange = isChange
    }

    public var body: some View {
        let isIncoming = isChange && amount > .zero
        MaskedText((isIncoming ? "+" : "") + unit.text(for: amount), isHidden: hidesAmounts)
            .foregroundStyle(isIncoming && !hidesAmounts ? Color.nexusPositive : Color.nexusTextPrimary)
    }
}

/// An amount of money in a national currency. Follows the privacy setting.
public struct FiatText: View {
    private let amount: Decimal
    private let currency: FiatCurrency
    @Environment(\.hidesAmounts) private var hidesAmounts

    public init(_ amount: Decimal, _ currency: FiatCurrency) {
        self.amount = amount
        self.currency = currency
    }

    public var body: some View {
        MaskedText(amount.formatted(.currency(code: currency.code)), isHidden: hidesAmounts)
    }
}

private struct MaskedText: View {
    let text: String
    let isHidden: Bool

    init(_ text: String, isHidden: Bool) {
        self.text = text
        self.isHidden = isHidden
    }

    var body: some View {
        Text(verbatim: isHidden ? "••••••" : text)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityLabel(isHidden ? "Amount hidden" : text)
    }
}
#endif
