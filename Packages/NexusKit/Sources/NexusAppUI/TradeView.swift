#if canImport(SwiftUI)
import NexusCore
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// The Swap, Buy and Sell forms.
struct TradeView: View {
    @State private var model: TradeModel
    @State private var review: TransactionReview?
    @Environment(AppModel.self) private var app
    @Environment(WalletSession.self) private var session

    init(kind: TradeKind) {
        _model = State(initialValue: TradeModel(kind: kind))
    }

    var body: some View {
        FormPage {
            NoticeBanner(
                "\(model.kind.rawValue) isn’t available yet: no exchange provider is connected. "
                    + "You can check a request here, but no trade will be made.",
                kind: .information
            )
            Card {
                assetPicker(model.kind == .swap ? "From" : "Asset", selection: $model.asset)
                if model.kind == .swap {
                    HStack {
                        Spacer()
                        Button("Reverse", systemImage: "arrow.up.arrow.down") { model.reverse() }
                            .foregroundStyle(Color.nexusAccent)
                            .buttonStyle(.plain)
                            .frame(minHeight: Layout.minimumTarget)
                    }
                    assetPicker("To", selection: $model.target)
                }
                if let error = model.pairError { NoticeBanner(error, kind: .error) }
            }
            InputField(
                "Amount in \(amountUnit)", prompt: "0", text: $model.amountText, kind: .amount,
                error: model.amountError(context), identifier: "trade-amount"
            )
            Card {
                if model.kind != .buy {
                    DetailRow("Available") {
                        if !model.asset.isConnected {
                            Text("Not connected")
                        } else if let available = context.availableBitcoin {
                            AmountText(available)
                        } else {
                            Text("Unavailable")
                        }
                    }
                }
                DetailRow("Market estimate", model.estimate(context) ?? "Not available")
                DetailRow("Provider", "None connected")
            }
            Button("Review \(model.kind.rawValue)") { review = model.review(context) }
                .buttonStyle(.nexusPrimary)
                .accessibilityIdentifier("review")
        }
        .navigationTitle(model.kind.rawValue)
        .navigationDestination(item: $review) { ReviewView(review: $0) }
        .onChange(of: model.asset) { model.amountText = "" }
    }

    private func assetPicker(_ title: String, selection: Binding<Asset>) -> some View {
        Picker(title, selection: selection) {
            ForEach(Asset.allCases) { Text("\($0.name) (\($0.symbol))").tag($0) }
        }
        #if os(iOS)
        .pickerStyle(.navigationLink)
        .frame(minHeight: Layout.minimumTarget)
        #endif
    }

    private var amountUnit: String {
        model.kind == .buy ? context.currency.code : model.asset.symbol
    }

    private var context: TradeModel.Context {
        var price: Decimal?
        if case .loaded(let market) = session.portfolio.market { price = market.price }
        return TradeModel.Context(
            availableBitcoin: session.portfolio.state.value?.confirmed,
            bitcoinPrice: price,
            currency: app.preferences.display.currency
        )
    }
}
#endif
