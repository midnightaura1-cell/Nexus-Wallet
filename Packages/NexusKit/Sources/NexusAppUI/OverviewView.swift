#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
import SwiftUI

struct OverviewView: View {
    private let network: BitcoinNetwork
    @State private var model: OverviewModel

    init(network: BitcoinNetwork, reader: any BlockchainReader) {
        self.network = network
        _model = State(initialValue: OverviewModel(reader: reader))
    }

    var body: some View {
        LoadableView(state: model.state, retry: model.refresh) { snapshot in
            ScrollView {
                VStack(spacing: Spacing.medium) {
                    Card {
                        Text("Latest block").foregroundStyle(Color.nexusTextSecondary)
                        Text(snapshot.tipHeight, format: .number)
                            .font(.largeTitle.bold())
                            .accessibilityIdentifier("tip-height")
                    }
                    Card {
                        Text("Fee estimates (sat/vB)").foregroundStyle(Color.nexusTextSecondary)
                        feeRow("Next block", snapshot.fees.nextBlock)
                        feeRow("About 30 minutes", snapshot.fees.halfHour)
                        feeRow("About 1 hour", snapshot.fees.hour)
                    }
                }
                .padding(Spacing.medium)
            }
            .refreshable { await model.refresh() }
        }
        .background(Color.nexusBackground)
        .navigationTitle("Overview")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { NetworkBadge(network) }
        }
        .task { await model.refresh() }
    }

    private func feeRow(_ title: LocalizedStringKey, _ rate: Double) -> some View {
        LabeledContent(title) {
            Text(rate, format: .number.precision(.fractionLength(0...1))).monospacedDigit()
        }
    }
}
#endif
