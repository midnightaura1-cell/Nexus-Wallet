#if canImport(SwiftUI)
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
        }
        .nexusListStyle()
        .navigationTitle(item.direction == .received ? "Received" : "Sent")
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
