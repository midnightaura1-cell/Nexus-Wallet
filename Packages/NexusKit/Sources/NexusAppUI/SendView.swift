#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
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
    @Environment(WalletSession.self) private var session
    @Environment(\.bitcoinUnit) private var unit

    init(network: BitcoinNetwork) {
        _model = State(initialValue: SendModel(network: network))
    }

    var body: some View {
        FormPage {
            NoticeBanner(
                "Sending isn’t available yet. You can check a payment here, but nothing will be sent.",
                kind: .information
            )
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
                review = model.review(available: available, fees: fees, unit: unit)
            }
            .buttonStyle(.nexusPrimary)
            .accessibilityIdentifier("review")
        }
        .navigationTitle("Send")
        .navigationDestination(item: $review) { ReviewView(review: $0) }
    }

    private var available: Satoshis? { session.portfolio.state.value?.confirmed }
    private var fees: FeeEstimates? { session.status.state.value?.fees?.value }
}
#endif
