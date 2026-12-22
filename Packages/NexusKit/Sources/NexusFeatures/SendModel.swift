import Foundation
import NexusBitcoin
import NexusCore
import Observation

public enum FeeSpeed: String, CaseIterable, Identifiable, Sendable {
    case fast = "Next block", standard = "About 30 minutes", economy = "About 1 hour"

    public var id: Self { self }

    func rate(in fees: FeeEstimates) -> Double {
        switch self {
        case .fast: fees.nextBlock
        case .standard: fees.halfHour
        case .economy: fees.hour
        }
    }
}

/// The Send form. Validates and prepares a review; it cannot send.
@MainActor
@Observable
public final class SendModel {
    public var recipient = ""
    public var amountText = ""
    public var feeSpeed = FeeSpeed.standard
    /// Set after the first attempt to continue, so empty fields are not flagged too early.
    public private(set) var didAttemptReview = false

    public let network: BitcoinNetwork
    private let locale: Locale

    /// Size of a typical payment: one SegWit input, a recipient and change.
    static let typicalVirtualSize = 141.0
    /// Bitcoin nodes refuse to relay outputs smaller than this.
    static let dustLimit = Satoshis(546)

    public init(network: BitcoinNetwork, locale: Locale = .autoupdatingCurrent) {
        self.network = network
        self.locale = locale
    }

    public var recipientError: String? {
        guard didAttemptReview || !recipient.isEmpty else { return nil }
        guard !recipient.isEmpty else { return "Enter the recipient’s address." }
        do {
            _ = try BitcoinAddress(recipient, network: network)
            return nil
        } catch {
            return AppError(error).message
        }
    }

    /// Estimated network fee, or `nil` if there is no usable fee rate.
    public func estimatedFee(_ fees: FeeEstimates?) -> Satoshis? {
        guard let rate = fees.map(feeSpeed.rate), rate > 0, rate < 100_000 else { return nil }
        return Satoshis(Int64((rate * Self.typicalVirtualSize).rounded(.up)))
    }

    public func amountError(available: Satoshis?, fees: FeeEstimates?) -> String? {
        guard didAttemptReview || !amountText.isEmpty else { return nil }
        do {
            _ = try checkedAmount(available: available, fees: fees)
            return nil
        } catch {
            return error.message
        }
    }

    /// Fills in everything that is left after the fee.
    public func useMaximum(available: Satoshis?, fees: FeeEstimates?) {
        guard let available, let fee = estimatedFee(fees),
              let rest = available.subtracting(fee), rest >= Self.dustLimit else { return }
        amountText = rest.bitcoin.formatted(
            .number.precision(.fractionLength(0...8)).grouping(.never).locale(locale)
        )
    }

    /// Checks everything. Returns `nil` and shows field errors if something is wrong.
    public func review(available: Satoshis?, fees: FeeEstimates?, unit: BitcoinUnit) -> TransactionReview? {
        didAttemptReview = true
        guard let address = try? BitcoinAddress(recipient, network: network),
              let amount = try? checkedAmount(available: available, fees: fees),
              let fee = estimatedFee(fees), let total = amount.adding(fee) else { return nil }
        return TransactionReview(
            title: "Review Payment",
            rows: [
                .init("Send", unit.text(for: amount, locale: locale)),
                .init("To", address.text),
                .init("Network", network.displayName),
                .init("Estimated fee", "\(unit.text(for: fee, locale: locale)) · \(feeSpeed.rawValue)"),
                .init("Estimated total", unit.text(for: total, locale: locale)),
            ],
            unavailableReason: "NexusWallet can’t send yet. It holds no private keys, so it can’t sign this payment.",
            actionTitle: "Send Bitcoin"
        )
    }

    private struct FieldError: Error { let message: String }

    private func checkedAmount(
        available: Satoshis?, fees: FeeEstimates?
    ) throws(FieldError) -> Satoshis {
        let typed: Decimal
        do {
            typed = try AmountInput.parse(amountText, maxDecimals: Asset.bitcoin.decimals, locale: locale)
        } catch {
            throw FieldError(message: error.message)
        }
        guard let amount = Satoshis(bitcoin: typed) else {
            throw FieldError(message: AmountInputError.invalid.message)
        }
        guard amount >= Self.dustLimit else {
            throw FieldError(message: "The smallest amount you can send is \(Self.dustLimit.value) sats.")
        }
        guard let available else {
            throw FieldError(message: "Your balance isn’t available, so this amount can’t be checked.")
        }
        guard let fee = estimatedFee(fees) else {
            throw FieldError(message: "Network fees aren’t available, so this amount can’t be checked.")
        }
        guard let total = amount.adding(fee), total <= available else {
            throw FieldError(message: "This is more than your balance after the network fee.")
        }
        return amount
    }
}
