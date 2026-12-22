import Foundation
import NexusBitcoin
import NexusCore
import NexusNetworking
import NexusSigning
import Observation

/// The last step of a payment: shows exactly what will be signed, then signs and sends it.
@MainActor
@Observable
public final class PaymentModel: Identifiable {
    public enum State: Equatable, Sendable {
        case ready
        case sending
        case sent(TransactionID)
        /// Not sent for certain, or `canRepeat` if it is unknown.
        case failed(message: String, canRepeat: Bool)
    }

    public private(set) var state: State = .ready
    public let payment: Payment
    private let session: WalletSession
    /// Kept after a failure, so that trying again can never pay twice.
    private var signed: SignedTransaction?

    init(payment: Payment, session: WalletSession) {
        self.payment = payment
        self.session = session
    }

    public func rows(unit: BitcoinUnit, locale: Locale = .autoupdatingCurrent) -> [TransactionReview.Row] {
        func text(_ amount: Satoshis) -> String { unit.text(for: amount, locale: locale) }
        let total = payment.amount.adding(payment.fee) ?? payment.amount
        return [
            .init("Send", text(payment.amount)),
            .init("To", payment.recipient.text),
            .init("Network", payment.recipient.network.displayName),
            .init("Network fee", text(payment.fee)),
            .init("Total", text(total)),
        ]
    }

    public func send() async {
        switch state {
        case .sending, .sent: return
        case .ready, .failed: break
        }
        guard let broadcaster = session.broadcaster else {
            state = .failed(message: "This server can’t send transactions.", canRepeat: false)
            return
        }
        state = .sending
        let transaction: SignedTransaction
        do {
            transaction = if let signed { signed } else { try await session.wallet.sign(payment) }
        } catch {
            state = .failed(message: AppError(error).message, canRepeat: false)
            return
        }

        let isFirstAttempt = signed == nil
        signed = transaction
        do {
            try await broadcaster.broadcast(transaction)
        } catch {
            switch error {
            case NetworkError.rejected where isFirstAttempt, NetworkError.unauthorized where isFirstAttempt:
                signed = nil // It certainly did not go out.
                state = .failed(message: AppError(error).message, canRepeat: false)
            default:
                session.wallet.reserve(payment.coins)
                state = .failed(
                    message: "It isn’t certain that the payment was sent. "
                        + "Trying again sends the same payment, so it can’t be paid twice.",
                    canRepeat: true
                )
            }
            return
        }
        session.wallet.reserve(payment.coins)
        state = .sent(transaction.id)
        await session.refreshChain()
    }
}
