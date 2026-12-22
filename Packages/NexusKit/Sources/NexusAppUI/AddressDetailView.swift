#if canImport(SwiftUI)
import NexusBitcoin
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

struct AddressDetailView: View {
    @State private var model: AddressDetailModel

    init(watched: WatchedAddress, reader: any BlockchainReader) {
        _model = State(initialValue: AddressDetailModel(watched: watched, reader: reader))
    }

    var body: some View {
        LoadableView(state: model.state, retry: model.refresh) { snapshot in
            List {
                Section("Confirmed balance") {
                    AmountText(snapshot.balance.confirmed)
                        .font(.title.bold())
                        .accessibilityIdentifier("confirmed-balance")
                    if snapshot.balance.pending != .zero {
                        LabeledContent("Pending") { AmountText(snapshot.balance.pending, isChange: true) }
                    }
                }
                Section("Address") {
                    Text(model.watched.address)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
                Section("Recent transactions") {
                    if snapshot.transactions.isEmpty {
                        Text("No transactions yet").foregroundStyle(Color.nexusTextSecondary)
                    }
                    ForEach(snapshot.transactions) { TransactionRow(transaction: $0) }
                }
            }
            .refreshable { await model.refresh() }
        }
        .navigationTitle(model.watched.label)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { NetworkBadge(model.watched.network) }
        }
        .task { await model.refresh() }
    }
}

private struct TransactionRow: View {
    let transaction: AddressTransaction

    var body: some View {
        VStack(alignment: .leading) {
            AmountText(transaction.netAmount, isChange: true)
            Group {
                switch transaction.status {
                case .pending: Text("Pending")
                case .confirmed(_, let date): Text(date, format: .dateTime)
                }
            }
            .font(.caption)
            .foregroundStyle(Color.nexusTextSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
