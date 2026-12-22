#if canImport(SwiftUI)
import NexusBitcoin
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

/// One watched address. Its numbers come from the shared portfolio.
struct AddressDetailView: View {
    let watched: WatchedAddress
    @Environment(WalletSession.self) private var session

    var body: some View {
        List {
            Section("Address") {
                Text(watched.address)
                    .font(.nexusCode)
                    .foregroundStyle(Color.nexusTextPrimary)
                    .textSelection(.enabled)
                CopyButton("Copy Address", text: watched.address)
            }
            .listRowBackground(Color.nexusSurface)
            LoadableView(state: session.portfolio.state, retry: session.portfolio.refreshBalances) { portfolio in
                if let holding = portfolio.holdings.first(where: { $0.id == watched.id }) {
                    details(of: holding)
                }
            }
            .listRowBackground(Color.nexusSurface)
        }
        .nexusListStyle()
        .refreshable { await session.portfolio.refreshBalances() }
        .navigationTitle(watched.label)
    }

    @ViewBuilder
    private func details(of holding: AddressHolding) -> some View {
        Section("Balance") {
            DetailRow("Confirmed") { AmountText(holding.balance.confirmed) }
                .accessibilityIdentifier("confirmed-balance")
            if holding.balance.pending != .zero {
                DetailRow("Pending") { AmountText(holding.balance.pending, isChange: true) }
            }
            DetailRow("Transactions", holding.balance.transactionCount.formatted())
        }
    }
}
#endif
