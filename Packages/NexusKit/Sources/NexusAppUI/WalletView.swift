#if canImport(SwiftUI)
import NexusCore
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

/// All assets. On the Mac the selected asset is shown beside the list.
struct WalletView: View {
    #if os(macOS)
    @State private var selection: Asset? = .bitcoin

    var body: some View {
        HStack(spacing: 0) {
            List(Asset.allCases, selection: $selection) { asset in
                AssetRow(asset) { AssetValue(asset: asset) }
                    .padding(.vertical, Spacing.tight)
                    .accessibilityIdentifier("asset-\(asset.symbol)")
            }
            .nexusListStyle()
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 340)
            Divider()
            AssetDetailView(asset: selection ?? .bitcoin)
                .id(selection)
                .frame(maxWidth: .infinity)
        }
        .background(Color.nexusBackground)
        .navigationTitle("Wallet")
        .toolbar { SessionToolbar() }
    }
    #else
    @Environment(AppModel.self) private var app
    @Environment(WalletSession.self) private var session

    var body: some View {
        List {
            Section {
                ForEach(Asset.allCases) { asset in
                    NavigationLink(value: asset) {
                        AssetRow(asset) { AssetValue(asset: asset) }
                    }
                    .accessibilityIdentifier("asset-\(asset.symbol)")
                }
            } footer: {
                Text("Only Bitcoin is connected in this version.")
                    .foregroundStyle(Color.nexusTextSecondary)
            }
            .listRowBackground(Color.nexusSurface)
        }
        .nexusListStyle()
        .refreshable { await session.refresh(display: app.preferences.display) }
        .navigationTitle("Wallet")
        .toolbar { SessionToolbar() }
    }
    #endif
}

struct AssetDetailView: View {
    let asset: Asset
    @Environment(WalletSession.self) private var session
    @State private var isAddingAddress = false
    @State private var walletSheet: WalletSheet?

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.compact) {
                    HStack(spacing: Spacing.compact) {
                        AssetIcon(asset)
                        Text(asset.name)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Color.nexusTextPrimary)
                            .accessibilityAddTraits(.isHeader)
                    }
                    AssetValue(asset: asset)
                    if !asset.isConnected {
                        NoticeBanner(
                            "NexusWallet can’t read \(asset.name) balances yet, so none is shown.", kind: .information
                        )
                    }
                }
                .padding(.vertical, Spacing.small)
            }
            .listRowBackground(Color.nexusSurface)

            if asset == .bitcoin { OwnWalletSection(sheet: $walletSheet) }
            if asset == .bitcoin { WatchedAddressesSection(isAdding: $isAddingAddress) }

            Section("Token information") {
                DetailRow("Symbol", asset.symbol)
                DetailRow(
                    "Network",
                    asset == .bitcoin ? "Bitcoin \(session.network.displayName)" : asset.networkSummary
                )
                DetailRow("Decimal places", asset.decimals.formatted())
                DetailRow("Smallest unit", asset.smallestUnit)
                DetailRow("Mainnet address", asset.addressFormat)
            }
            .listRowBackground(Color.nexusSurface)
        }
        .nexusListStyle()
        // On the list, because a sheet on a section is attached to each of its rows.
        .sheet(isPresented: $isAddingAddress) { AddAddressView() }
        .sheet(item: $walletSheet) { $0.screen }
        #if os(iOS)
        .navigationTitle(asset.name)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

private struct WatchedAddressesSection: View {
    @Environment(WalletSession.self) private var session
    @Binding var isAdding: Bool

    var body: some View {
        Section {
            if let message = session.watchlist.errorMessage, !isAdding {
                NoticeBanner(message, kind: .error)
            }
            LoadableView(state: session.watchlist.state, retry: session.watchlist.load) { addresses in
                if addresses.isEmpty {
                    Text("No addresses on \(session.network.displayName) yet.")
                        .foregroundStyle(Color.nexusTextSecondary)
                }
                ForEach(addresses) { watched in
                    NavigationLink(value: watched) {
                        VStack(alignment: .leading) {
                            Text(watched.label).foregroundStyle(Color.nexusTextPrimary)
                            Text(watched.address)
                                .font(.nexusCode)
                                .foregroundStyle(Color.nexusTextSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    .accessibilityIdentifier("watched-address")
                    // The wallet's own address stays as long as the wallet does.
                    .contextMenu {
                        if !isOwn(watched) { Button("Remove", role: .destructive) { remove(watched) } }
                    }
                    .swipeActions {
                        if !isOwn(watched) { Button("Remove", role: .destructive) { remove(watched) } }
                    }
                }
            }
            Button("Add Address", systemImage: "plus") {
                session.watchlist.errorMessage = nil
                isAdding = true
            }
            .foregroundStyle(Color.nexusAccent)
            .accessibilityIdentifier("add-address")
        } header: {
            Text("Watched addresses")
        }
        .listRowBackground(Color.nexusSurface)
    }

    private func isOwn(_ watched: WatchedAddress) -> Bool {
        watched.address == session.wallet.address(on: session.network)?.text
    }

    private func remove(_ watched: WatchedAddress) {
        Task {
            await session.watchlist.remove(watched)
            await session.portfolio.refreshBalances()
        }
    }
}
#endif
