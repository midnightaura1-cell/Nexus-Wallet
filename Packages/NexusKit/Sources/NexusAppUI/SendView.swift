#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
import NexusSigning
import SwiftUI

struct SendView: View {
    @Environment(WalletSession.self) private var session

    var body: some View {
        SendForm(network: session.network)
    }
}

private struct SendForm: View {
    @State private var model: SendModel
    @State private var review: TransactionReview?
    @State private var payment: PaymentModel?
    @Environment(WalletSession.self) private var session
    @Environment(\.bitcoinUnit) private var unit

    init(network: BitcoinNetwork) {
        _model = State(initialValue: SendModel(network: network))
    }

    var body: some View {
        FormPage {
            NoticeBanner(notice, kind: .information)
            InputField(
                "Recipient", prompt: "\(session.network.displayName) address", text: $model.recipient,
                kind: .address, error: model.recipientError, identifier: "send-recipient"
            ) {
                PasteButton(payloadType: String.self) { items in
                    guard let text = items.first else { return }
                    Task { @MainActor in model.recipient = text }
                }
                .labelStyle(.iconOnly)
            }
            InputField(
                "Amount in BTC", prompt: "0.00", text: $model.amountText, kind: .amount,
                error: model.amountError(available: available, fees: fees), identifier: "send-amount"
            ) {
                Button("Max") { model.useMaximum(available: available, fees: fees) }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.nexusAccent)
                    .frame(minWidth: Layout.minimumTarget, minHeight: Layout.minimumTarget)
                    .accessibilityLabel("Use maximum amount")
            }
            Card {
                DetailRow("Available") {
                    if let available { AmountText(available) } else { Text("Unavailable") }
                }
                Picker("Speed", selection: $model.feeSpeed) {
                    ForEach(FeeSpeed.allCases) { Text($0.rawValue).tag($0) }
                }
                DetailRow("Estimated fee") {
                    if let fee = model.estimatedFee(fees) { AmountText(fee) } else { Text("Unavailable") }
                }
            }
            Button("Review Payment") {
                model.coins = coins
                if hasWallet {
                    payment = model.payment(fees: fees).map(session.startPayment)
                } else {
                    review = model.review(available: available, fees: fees, unit: unit)
                }
            }
            .buttonStyle(.nexusPrimary)
            .accessibilityIdentifier("review")
        }
        .navigationTitle("Send")
        .navigationDestination(item: $review) { ReviewView(review: $0) }
        .navigationDestination(isPresented: Binding { @MainActor in
            payment != nil
        } set: { @MainActor isPresented in
            if !isPresented { payment = nil }
        }) {
            if let payment { PaymentView(model: payment) }
        }
        .task { await session.refreshCoins() }
        .onChange(of: coins, initial: true) { model.coins = coins }
    }

    private var hasWallet: Bool { session.wallet.address(on: session.network) != nil }
    private var coins: [UnspentOutput]? { hasWallet ? session.spendableCoins : nil }
    private var available: Satoshis? {
        hasWallet ? coins.flatMap { try? $0.total() } : session.portfolio.state.value?.confirmed
    }
    private var notice: String {
        if hasWallet { return "Pays with confirmed \(session.network.displayName) coins from My Wallet. They have no value." }
        if session.network == .mainnet {
            return "This version sends on Testnet4 and Signet only. You can check a payment here, but not send it."
        }
        return "To send, first create a wallet under Wallet › Bitcoin. You can already check a payment here."
    }
    private var fees: FeeEstimates? { session.status.state.value?.fees?.value }
}
#endif
