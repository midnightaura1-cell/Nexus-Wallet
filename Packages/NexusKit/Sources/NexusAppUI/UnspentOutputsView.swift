#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

/// The separate amounts that make up the balance of an address.
struct UnspentOutputsView: View {
    let watched: WatchedAddress
    @State private var outputs: RemoteValue<[UnspentOutput]>

    init(watched: WatchedAddress, reader: any BlockchainReader) {
        self.watched = watched
        _outputs = State(initialValue: RemoteValue {
            try await reader.unspentOutputs(of: BitcoinAddress(watched.address, network: watched.network))
        })
    }

    var body: some View {
        List {
            LoadableView(state: outputs.state, retry: outputs.load) { observed in
                if observed.value.isEmpty {
                    EmptyState(
                        "No Unspent Outputs", message: "This address holds no bitcoin right now.",
                        systemImage: "tray"
                    )
                } else {
                    Section {
                        DetailRow("Outputs", observed.value.count.formatted())
                        if let total = try? observed.value.total() {
                            DetailRow("Total") { AmountText(total) }
                        }
                        SourceRows(source: observed.source, observedAt: observed.observedAt)
                    }
                    .listRowBackground(Color.nexusSurface)
                    Section("Outputs") {
                        ForEach(observed.value) { row($0) }
                    }
                    .listRowBackground(Color.nexusSurface)
                }
            }
            .listRowBackground(Color.nexusSurface)
        }
        .nexusListStyle()
        .navigationTitle("Unspent Outputs")
        .task { await outputs.load() }
        .refreshable { await outputs.load() }
    }

    private func row(_ output: UnspentOutput) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            AmountText(output.value).font(.nexusAmount)
            Text(verbatim: output.id)
                .font(.nexusCode)
                .foregroundStyle(Color.nexusTextSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(output.block == nil ? "Unconfirmed" : "\(output.confirmations.formatted()) confirmations")
                .font(.nexusCaption)
                .foregroundStyle(Color.nexusTextSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Where data came from and when.
struct SourceRows: View {
    let source: String
    let observedAt: Date

    var body: some View {
        DetailRow("Source", source)
        DetailRow("Updated", observedAt.formatted(date: .abbreviated, time: .standard))
    }
}
#endif
