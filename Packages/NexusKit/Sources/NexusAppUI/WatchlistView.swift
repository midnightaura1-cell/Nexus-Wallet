#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

struct WatchlistView: View {
    private let reader: any BlockchainReader
    @State private var model: WatchlistModel
    @State private var isAdding = false

    init(network: BitcoinNetwork, reader: any BlockchainReader, dependencies: AppDependencies) {
        self.reader = reader
        _model = State(initialValue: WatchlistModel(
            network: network, repository: dependencies.watchlist, logger: dependencies.logger
        ))
    }

    var body: some View {
        LoadableView(state: model.state, retry: model.load) { addresses in
            if addresses.isEmpty {
                ContentUnavailableView(
                    "No Addresses",
                    systemImage: "eye",
                    description: Text("Add a public \(model.network.displayName) address to follow its balance.")
                )
            } else {
                list(of: addresses)
            }
        }
        .navigationTitle("Watchlist")
        .navigationDestination(for: WatchedAddress.self) { watched in
            AddressDetailView(watched: watched, reader: reader)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Address", systemImage: "plus") {
                    model.errorMessage = nil
                    isAdding = true
                }
                .accessibilityIdentifier("add-address")
            }
        }
        .sheet(isPresented: $isAdding) { AddAddressView(model: model) }
        .task { await model.load() }
    }

    private func list(of addresses: [WatchedAddress]) -> some View {
        List {
            if let message = model.errorMessage, !isAdding {
                ErrorBanner(message)
            }
            ForEach(addresses) { watched in
                NavigationLink(value: watched) {
                    VStack(alignment: .leading) {
                        Text(watched.label)
                        Text(watched.address)
                            .font(.caption.monospaced())
                            .foregroundStyle(Color.nexusTextSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .contextMenu {
                    Button("Remove", role: .destructive) { remove(watched) }
                }
                .swipeActions {
                    Button("Remove", role: .destructive) { remove(watched) }
                }
            }
        }
    }

    private func remove(_ watched: WatchedAddress) {
        Task { await model.remove(watched) }
    }
}
#endif
