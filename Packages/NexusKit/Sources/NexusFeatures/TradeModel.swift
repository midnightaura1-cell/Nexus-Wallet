import Foundation
import NexusCore
import Observation

public enum TradeKind: String, Sendable {
    case swap = "Swap", buy = "Buy", sell = "Sell"
}

/// The Swap, Buy and Sell forms. Validates and prepares a review; it cannot trade.
///
/// No quote, rate or provider is ever made up. Estimates appear only when they
/// come from a real market price.
@MainActor
@Observable
public final class TradeModel {
    /// What the form needs to know about the wallet right now.
    public struct Context: Sendable {
        public let availableBitcoin: Satoshis?
        /// Real price of 1 BTC in `currency`, if known.
        public let bitcoinPrice: Decimal?
        public let currency: FiatCurrency

        public init(availableBitcoin: Satoshis?, bitcoinPrice: Decimal?, currency: FiatCurrency) {
            self.availableBitcoin = availableBitcoin
            self.bitcoinPrice = bitcoinPrice
            self.currency = currency
        }
    }

    public let kind: TradeKind
    /// The asset being bought or sold, or given in a swap.
    public var asset = Asset.bitcoin
    /// The asset received in a swap.
    public var target = Asset.ethereum
    public var amountText = ""
    public private(set) var didAttemptReview = false
    private let locale: Locale

    public init(kind: TradeKind, locale: Locale = .autoupdatingCurrent) {
        self.kind = kind
        self.locale = locale
    }

    /// Swaps the two sides and clears the amount, which was in the old asset.
    public func reverse() {
        (asset, target) = (target, asset)
        amountText = ""
        didAttemptReview = false
    }

    public var pairError: String? {
        kind == .swap && asset == target ? "Choose two different assets." : nil
    }

    public func amountError(_ context: Context) -> String? {
        guard didAttemptReview || !amountText.isEmpty else { return nil }
        do {
            _ = try checkedAmount(context)
            return nil
        } catch {
            return error.message
        }
    }

    /// Market estimate of what the amount is worth, before any fee.
    public func estimate(_ context: Context) -> String? {
        guard asset == .bitcoin, kind != .swap, let price = context.bitcoinPrice, price > 0,
              let amount = try? parsedAmount(context) else { return nil }
        switch kind {
        case .buy: return assetText(amount / price, .bitcoin)
        case .sell: return fiatText(amount * price, context.currency)
        case .swap: return nil
        }
    }

    public func review(_ context: Context) -> TransactionReview? {
        didAttemptReview = true
        guard pairError == nil, let amount = try? checkedAmount(context) else { return nil }
        let estimate = estimate(context).map { "About \($0)" } ?? "Not available"
        let rows: [TransactionReview.Row] = switch kind {
        case .swap: [
            .init("You give", assetText(amount, asset)),
            .init("You receive", "\(target.name) (\(target.symbol))"),
            .init("Quote", "Not available"),
        ]
        case .buy: [
            .init("You pay", fiatText(amount, context.currency)),
            .init("You receive", "\(asset.name) (\(asset.symbol))"),
            .init("Market estimate, before fees", estimate),
        ]
        case .sell: [
            .init("You sell", assetText(amount, asset)),
            .init("You receive", context.currency.code),
            .init("Market estimate, before fees", estimate),
        ]
        }
        return TransactionReview(
            title: "Review \(kind.rawValue)",
            rows: rows + [.init("Provider", "None connected")],
            unavailableReason: "NexusWallet can’t \(kind.rawValue.lowercased()) yet. "
                + "No exchange provider is connected, so there is no real quote to accept.",
            actionTitle: kind == .swap ? "Swap" : "\(kind.rawValue) \(asset.name)"
        )
    }

    private struct FieldError: Error { let message: String }

    private func parsedAmount(_ context: Context) throws(AmountInputError) -> Decimal {
        let decimals = kind == .buy ? context.currency.decimals : asset.decimals
        return try AmountInput.parse(amountText, maxDecimals: decimals, locale: locale)
    }

    private func checkedAmount(_ context: Context) throws(FieldError) -> Decimal {
        let amount: Decimal
        do {
            amount = try parsedAmount(context)
        } catch {
            throw FieldError(message: error.message)
        }
        if kind == .buy { return amount }
        guard asset.isConnected else {
            throw FieldError(message: "\(asset.name) isn’t connected yet, so your balance can’t be checked.")
        }
        guard let available = context.availableBitcoin else {
            throw FieldError(message: "Your balance isn’t available, so this amount can’t be checked.")
        }
        guard amount <= available.bitcoin else {
            throw FieldError(message: "This is more than your balance.")
        }
        return amount
    }

    private func assetText(_ amount: Decimal, _ asset: Asset) -> String {
        let style = Decimal.FormatStyle.number.precision(.fractionLength(0...asset.decimals))
            .rounded(rule: .down).locale(locale)
        return "\(amount.formatted(style)) \(asset.symbol)"
    }

    private func fiatText(_ amount: Decimal, _ currency: FiatCurrency) -> String {
        amount.formatted(.currency(code: currency.code).locale(locale))
    }
}
