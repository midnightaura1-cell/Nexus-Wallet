#if canImport(SwiftUI)
import NexusCore
import SwiftUI

/// Shows an amount in BTC with aligned digits.
public struct AmountText: View {
    private let amount: Satoshis
    private let isChange: Bool

    /// - Parameter isChange: Adds a plus sign and colour to positive amounts.
    public init(_ amount: Satoshis, isChange: Bool = false) {
        self.amount = amount
        self.isChange = isChange
    }

    public var body: some View {
        Text(verbatim: "\(isIncoming ? "+" : "")\(amount.bitcoinText) BTC")
            .monospacedDigit()
            .foregroundStyle(isIncoming ? Color.nexusPositive : Color.nexusTextPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var isIncoming: Bool { isChange && amount > .zero }
}
#endif
