import Foundation
import NexusBitcoin
import NexusCore
import NexusSigning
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

/// The Send form. Validates and prepares a payment, which `PaymentModel` then sends.
/// Without a wallet it only prepares a review that says why nothing can be sent.
@MainActor
@Observable
public final class SendModel {
    public var recipient = ""
    public var amountText = ""
    public var feeSpeed = FeeSpeed.standard
    /// Set after the first attempt to continue, so empty fields are not flagged too early.
    public private(set) var didAttemptReview = false

    /// What the wallet can spend. `nil` without a wallet, or if its coins are unknown.
    public var coins: [UnspentOutput]?

    public let network: BitcoinNetwork
    private let locale: Locale

    /// Size of a typical payment: one SegWit input, a recipient and change.
    static let typicalVirtualSize = 141.0
    static let dustLimit = Payment.dustLimit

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

    /// The network fee: exact once the payment is complete, before that for a
    /// typical one. `nil` if there is no usable fee rate.
    public func estimatedFee(_ fees: FeeEstimates?) -> Satoshis? {
        if let coins, let rate = fees.map(feeSpeed.rate), let amount = try? parsedAmount(),
           let address = try? BitcoinAddress(recipient, network: network),
           let payment = try? Payment(to: address, amount: amount, from: coins, feeRate: rate) {
            return payment.fee
        }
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
        let maximum: Satoshis? = if let coins {
            fees.map(feeSpeed.rate).flatMap {
                Payment.maximum(from: coins, feeRate: $0, to: try? BitcoinAddress(recipient, network: network))
            }
        } else {
            estimatedFee(fees).flatMap { available?.subtracting($0) }
        }
        guard let rest = maximum, rest >= Self.dustLimit else { return }
        amountText = rest.bitcoin.formatted(
            .number.precision(.fractionLength(0...8)).grouping(.never).locale(locale)
        )
    }

    /// Checks everything and chooses the coins. Returns `nil` and shows field errors
    /// if something is wrong.
    public func payment(fees: FeeEstimates?) -> Payment? {
        didAttemptReview = true
        guard let coins, let rate = fees.map(feeSpeed.rate),
              let address = try? BitcoinAddress(recipient, network: network),
              let amount = try? checkedAmount(available: try? coins.total(), fees: fees) else { return nil }
        return try? Payment(to: address, amount: amount, from: coins, feeRate: rate)
    }

    /// The same without a wallet. Returns `nil` and shows field errors if something is wrong.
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
            unavailableReason: "NexusWallet can’t send this payment, because it has no key for your addresses here.",
            actionTitle: "Send Bitcoin"
        )
    }

    private struct FieldError: Error { let message: String }

    private func parsedAmount() throws(FieldError) -> Satoshis {
        let typed: Decimal
        do {
            typed = try AmountInput.parse(amountText, maxDecimals: Asset.bitcoin.decimals, locale: locale)
        } catch {
            throw FieldError(message: error.message)
        }
        guard let amount = Satoshis(bitcoin: typed) else {
            throw FieldError(message: AmountInputError.invalid.message)
        }
        return amount
    }

    private func checkedAmount(
        available: Satoshis?, fees: FeeEstimates?
    ) throws(FieldError) -> Satoshis {
        let amount = try parsedAmount()
        guard amount >= Self.dustLimit else {
            throw FieldError(message: "The smallest amount you can send is \(Self.dustLimit.value) sats.")
        }
        guard let available else {
            throw FieldError(message: "Your balance isn’t available, so this amount can’t be checked.")
        }
        guard let fee = estimatedFee(fees) else {
            throw FieldError(message: "Network fees aren’t available, so this amount can’t be checked.")
        }
        if let coins {
            guard let rate = fees.map(feeSpeed.rate), let address = try? BitcoinAddress(recipient, network: network) else {
                // Without a recipient the exact fee is unknown.
                guard amount <= available else {
                    throw FieldError(message: "This is more than you can spend.")
                }
                return amount
            }
            do {
                _ = try Payment(to: address, amount: amount, from: coins, feeRate: rate)
                return amount
            } catch {
                throw FieldError(message: "This is more than you can spend after the network fee.")
            }
        }
        guard let total = amount.adding(fee), total <= available else {
            throw FieldError(message: "This is more than your balance after the network fee.")
        }
        return amount
    }
}
