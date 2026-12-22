#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
import SwiftUI

struct ActivityView: View {
    @Environment(AppModel.self) private var app
    @Environment(WalletSession.self) private var session
    @Environment(\.navigator) private var navigator
    @State private var filter = ActivityFilter.all
    @State private var search = ""

    var body: some View {
        LoadableView(state: session.portfolio.state, retry: session.portfolio.refreshBalances) { portfolio in
            if portfolio.holdings.isEmpty {
                EmptyState(
                    "No Activity", message: "Add an address in Wallet › Bitcoin to see its transactions.",
                    systemImage: "clock", actionTitle: "Open Wallet"
                ) { navigator.open(.wallet) }
            } else {
                list(portfolio.activity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nexusBackground)
        .navigationTitle("Activity")
        .toolbar { SessionToolbar() }
    }

    private func list(_ items: [ActivityItem]) -> some View {
        List {
            Section {
                Picker("Show", selection: $filter) {
                    ForEach(ActivityFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .listRowBackground(Color.clear)
            let sections = ActivitySection.sections(of: items, filter: filter, search: search)
            if sections.isEmpty {
                EmptyState(
                    "No Matches", message: "No loaded transactions match.", systemImage: "magnifyingglass"
                )
                .listRowBackground(Color.nexusSurface)
            }
            ForEach(sections) { section in
                Section(section.day?.formatted(date: .complete, time: .omitted) ?? "Pending") {
                    ForEach(section.items) { item in
                        NavigationLink(value: item) { ActivityRow(item: item) }
                    }
                }
                .listRowBackground(Color.nexusSurface)
            }
            Section {
            } footer: {
                Text("Shows the most recent transactions of each address.")
                    .foregroundStyle(Color.nexusTextSecondary)
            }
        }
        .nexusListStyle()
        .searchable(text: $search, prompt: "Transaction ID or label")
        .refreshable { await session.refresh(display: app.preferences.display) }
    }
}

struct ActivityRow: View {
    let item: ActivityItem

    var body: some View {
        HStack(spacing: Spacing.compact) {
            Image(systemName: item.direction == .received ? "arrow.down.left" : "arrow.up.right")
                .font(.system(.footnote, weight: .bold))
                .foregroundStyle(item.direction == .received ? Color.nexusPositive : Color.nexusTextSecondary)
                .frame(width: 32, height: 32)
                .background(Color.nexusSurfaceRaised, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(item.direction == .received ? "Received" : "Sent")
                    .foregroundStyle(Color.nexusTextPrimary)
                Text(item.date?.formatted(date: .abbreviated, time: .shortened) ?? "Pending")
                    .font(.nexusCaption)
                    .foregroundStyle(Color.nexusTextSecondary)
            }
            Spacer(minLength: Spacing.small)
            AmountText(item.netAmount, isChange: true).font(.nexusAmount)
        }
        .frame(minHeight: Layout.minimumTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct ActivityDetailView: View {
    let item: ActivityItem
    @Environment(WalletSession.self) private var session
    @State private var details: RemoteValue<BitcoinTransaction>

    init(item: ActivityItem, reader: any BlockchainReader) {
        self.item = item
        _details = State(initialValue: RemoteValue {
            guard let id = TransactionID(item.id) else { throw AppError.unexpected }
            return try await reader.transaction(id)
        })
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    AmountText(item.netAmount, isChange: true).font(.nexusBalance)
                    status
                }
                .padding(.vertical, Spacing.small)
            }
            .listRowBackground(Color.nexusSurface)
            Section("Details") {
                if let date = item.date {
                    DetailRow("Date", date.formatted(date: .long, time: .shortened))
                }
                if case .confirmed(let height, _) = item.status {
                    DetailRow("Block", height.formatted())
                }
                if let confirmations {
                    DetailRow("Confirmations", confirmations.formatted())
                }
                DetailRow("Network fee") { AmountText(item.fee) }
                DetailRow("Network", session.network.displayName)
                DetailRow("Address", item.addressLabels.formatted())
            }
            .listRowBackground(Color.nexusSurface)
            Section("Transaction ID") {
                Text(item.id)
                    .font(.nexusCode)
                    .foregroundStyle(Color.nexusTextPrimary)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("transaction-id")
                CopyButton("Copy Transaction ID", text: item.id)
            }
            .listRowBackground(Color.nexusSurface)
            LoadableView(state: details.state, retry: details.load) { observed in
                parts(of: observed.value)
                Section("Source") {
                    SourceRows(source: observed.source, observedAt: observed.observedAt)
                }
            }
            .listRowBackground(Color.nexusSurface)
        }
        .nexusListStyle()
        .task { await details.load() }
        .refreshable {
            await details.load()
            await session.refreshChain()
        }
        .navigationTitle(item.direction == .received ? "Received" : "Sent")
    }

    @ViewBuilder
    private func parts(of transaction: BitcoinTransaction) -> some View {
        Section("From") {
            ForEach(transaction.inputs.indices, id: \.self) { index in
                let input = transaction.inputs[index]
                part(
                    input.isCoinbase ? "Newly mined" : input.address ?? "No address",
                    value: input.value, note: nil
                )
            }
        }
        Section("To") {
            ForEach(transaction.outputs, id: \.index) { output in
                part(
                    output.address ?? "No address", value: output.value,
                    note: output.isSpent.map { $0 ? "Spent" : "Unspent" }
                )
            }
        }
        Section("Size") {
            DetailRow("Virtual size", "\(transaction.virtualSize.formatted()) vB")
        }
    }

    private func part(_ title: String, value: Satoshis?, note: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(verbatim: title)
                .font(.nexusCode)
                .foregroundStyle(Color.nexusTextPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            HStack {
                if let value { AmountText(value).font(.nexusCaption) }
                Spacer()
                if let note { Text(verbatim: note).font(.nexusCaption).foregroundStyle(Color.nexusTextSecondary) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var confirmations: Int? {
        item.confirmations(tipHeight: session.status.state.value?.tipHeight)
    }

    @ViewBuilder
    private var status: some View {
        switch item.status {
        case .pending:
            StatusBadge("Pending", systemImage: "hourglass", tone: .warning)
        case .confirmed:
            // Six blocks is the usual threshold for treating a payment as final.
            if let confirmations, confirmations < 6 {
                StatusBadge("Confirming, \(confirmations) of 6", systemImage: "hourglass", tone: .accent)
            } else {
                StatusBadge("Confirmed", systemImage: "checkmark", tone: .positive)
            }
        }
    }
}
#endif
