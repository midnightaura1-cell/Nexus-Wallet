#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// Shows a finished payment, sends it and says what came of it.
struct PaymentView: View {
    let model: PaymentModel
    @Environment(\.bitcoinUnit) private var unit

    var body: some View {
        let rows = model.rows(unit: unit)
        FormPage {
            Card {
                ForEach(rows) { row in
                    DetailRow(row.label, row.value)
                    if row != rows.last { Divider() }
                }
            }
            switch model.state {
            case .ready:
                NoticeBanner("A payment can’t be undone. Compare the address with your recipient’s.", kind: .information)
                sendButton("Send Bitcoin")
            case .sending:
                LoadingIndicator("Sending")
            case .sent(let id):
                sent(id)
            case .failed(let message, let canRepeat):
                NoticeBanner(message, kind: .error)
                sendButton(canRepeat ? "Send the Same Payment Again" : "Try Again")
            }
        }
        .navigationTitle(isSent ? "Payment Sent" : "Review Payment")
    }

    private var isSent: Bool {
        if case .sent = model.state { true } else { false }
    }

    private func sendButton(_ title: String) -> some View {
        Button(title) { Task { await model.send() } }
            .buttonStyle(.nexusPrimary)
            .accessibilityIdentifier("send-payment")
    }

    @ViewBuilder
    private func sent(_ id: TransactionID) -> some View {
        NoticeBanner(
            "The network accepted the payment. It counts once a block confirms it; follow it in Activity.",
            kind: .information
        )
        Card {
            VStack(alignment: .leading, spacing: Spacing.compact) {
                Text("Transaction ID").foregroundStyle(Color.nexusTextSecondary)
                Text(id.text)
                    .font(.nexusCode)
                    .foregroundStyle(Color.nexusTextPrimary)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("sent-transaction")
            }
        }
        CopyButton("Copy Transaction ID", text: id.text).buttonStyle(.nexusSecondary)
    }
}
#endif
