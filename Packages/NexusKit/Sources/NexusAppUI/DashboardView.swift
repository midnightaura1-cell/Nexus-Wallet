#if canImport(SwiftUI)
import NexusBitcoin
import NexusCore
import NexusDesignSystem
import NexusFeatures
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var app
    @Environment(WalletSession.self) private var session
    @Environment(\.navigator) private var navigator
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0
    @State private var isAddingAddress = false

    var body: some View {
        ScrollView {
            Group {
                if width >= Layout.wideWidth {
                    HStack(alignment: .top, spacing: Spacing.large) {
                        VStack(spacing: Spacing.large) { summary; assets }
                            .frame(maxWidth: .infinity)
                        VStack(spacing: Spacing.large) { PerformanceSection(); activity; NetworkStatusCard() }
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(spacing: Spacing.large) {
                        summary
                        assets
                        PerformanceSection()
                        activity
                        NetworkStatusCard()
                    }
                }
            }
            .padding(Spacing.medium)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Color.nexusBackground)
        .navigationTitle("Dashboard")
        .toolbar { SessionToolbar() }
        .refreshable { await session.refresh(display: app.preferences.display) }
        .sheet(isPresented: $isAddingAddress) { AddAddressView() }
    }

    private var summary: some View {
        VStack(spacing: Spacing.large) {
            Card {
                LoadableView(state: session.portfolio.state, retry: session.portfolio.refreshBalances) { portfolio in
                    if portfolio.holdings.isEmpty {
                        EmptyState(
                            "No Addresses Yet",
                            message: "Add a public Bitcoin address to see its balance and activity here.",
                            systemImage: "eye",
                            actionTitle: "Add Address"
                        ) { isAddingAddress = true }
                    } else {
                        BalanceSummary(portfolio: portfolio)
                    }
                }
            }
            LazyVGrid(columns: actionColumns, spacing: Spacing.medium) {
                ForEach(TransactionFlow.allCases) { flow in
                    QuickActionButton(flow.rawValue, systemImage: flow.icon) { navigator.open(.flow(flow)) }
                        .accessibilityIdentifier("action-\(flow.rawValue)")
                }
            }
        }
    }

    private var actionColumns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 2 : TransactionFlow.allCases.count
        return Array(repeating: GridItem(.flexible(), spacing: Spacing.small, alignment: .top), count: count)
    }

    private var assets: some View {
        VStack(spacing: Spacing.compact) {
            SectionHeader("Assets")
            let count = typeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.compact), count: count),
                spacing: Spacing.compact
            ) {
                ForEach(Asset.allCases) { asset in
                    NavigationLink(value: asset) {
                        AssetCard(asset) { AssetValue(asset: asset) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("asset-\(asset.symbol)")
                }
            }
        }
    }

    private var activity: some View {
        VStack(spacing: Spacing.compact) {
            SectionHeader("Recent Activity") {
                Button("See All") { navigator.open(.activity) }
                    .buttonStyle(.plain)
                    .font(.nexusCaption)
                    .foregroundStyle(Color.nexusAccent)
            }
            Card {
                LoadableView(state: session.portfolio.state, retry: session.portfolio.refreshBalances) { portfolio in
                    if portfolio.activity.isEmpty {
                        EmptyState(
                            "No Activity", message: "Transactions of your addresses appear here.",
                            systemImage: "clock"
                        )
                    }
                    ForEach(portfolio.activity.prefix(5)) { item in
                        NavigationLink(value: item) { ActivityRow(item: item) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// The large balance at the top of the dashboard.
private struct BalanceSummary: View {
    let portfolio: Portfolio
    @Environment(WalletSession.self) private var session

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Total value")
                .font(.nexusCaption)
                .foregroundStyle(Color.nexusTextSecondary)
            if case .loaded(let market) = session.portfolio.market,
               let value = session.portfolio.value(of: portfolio.confirmed) {
                FiatText(value, market.currency)
                    .font(.nexusBalance)
                    .foregroundStyle(Color.nexusTextPrimary)
                    .accessibilityIdentifier("total-value")
                AmountText(portfolio.confirmed).font(.nexusAmount)
            } else {
                AmountText(portfolio.confirmed)
                    .font(.nexusBalance)
                    .accessibilityIdentifier("total-value")
                Text(marketNote)
                    .font(.nexusCaption)
                    .foregroundStyle(Color.nexusTextSecondary)
            }
            if portfolio.pending != .zero {
                HStack {
                    StatusBadge("Unconfirmed", systemImage: "hourglass")
                    AmountText(portfolio.pending, isChange: true).font(.nexusAmount)
                }
            }
            FreshnessLabel(portfolio: portfolio)
            Text("Bitcoin only. Other assets aren’t connected yet.")
                .font(.nexusCaption)
                .foregroundStyle(Color.nexusTextSecondary)
            if let error = session.portfolio.refreshError {
                NoticeBanner("Showing earlier data. \(error)", kind: .error)
            }
        }
    }

    private var marketNote: String {
        switch session.portfolio.market {
        case .testNetwork: "\(session.network.displayName) coins have no market value."
        case .turnedOff: "Market prices are turned off in Settings."
        case .loading: "Loading market price…"
        case .failed: "The market price isn’t available right now."
        case .loaded: ""
        }
    }
}

private struct PerformanceSection: View {
    @Environment(WalletSession.self) private var session
    @Environment(\.hidesAmounts) private var hidesAmounts
    @State private var range = PerformanceRange.month

    var body: some View {
        VStack(spacing: Spacing.compact) {
            SectionHeader("Performance")
            Card {
                Picker("Time range", selection: $range) {
                    ForEach(PerformanceRange.allCases) { range in
                        Text(range.rawValue).tag(range).accessibilityLabel(range.name)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                content
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let performance = session.portfolio.performance(over: range) {
            PerformanceChart(
                points: performance.points.map { ChartPoint(date: $0.date, value: $0.value) }, format: format
            )
            if !hidesAmounts {
                DetailRow(range.name, (performance.change > 0 ? "+" : "") + format(performance.change))
                    .font(.nexusAmount)
            }
            Text(performance.isTruncated
                ? "Includes money moved in and out. Starts at the oldest transaction loaded."
                : "Includes money moved in and out.")
                .font(.nexusCaption)
                .foregroundStyle(Color.nexusTextSecondary)
        } else if case .loading = session.portfolio.state {
            LoadingIndicator()
        } else if session.portfolio.market == .loading {
            LoadingIndicator()
        } else {
            EmptyState(
                "No Chart Yet", message: "A chart appears once there is confirmed activity and price history.",
                systemImage: "chart.xyaxis.line"
            )
        }
    }

    private func format(_ value: Double) -> String {
        if case .loaded(let market) = session.portfolio.market {
            return value.formatted(.currency(code: market.currency.code))
        }
        return "\(value.formatted(.number.precision(.fractionLength(2...8)))) BTC"
    }
}

struct NetworkStatusCard: View {
    @Environment(WalletSession.self) private var session

    var body: some View {
        VStack(spacing: Spacing.compact) {
            SectionHeader("Network Status")
            Card {
                LoadableView(state: session.status.state, retry: session.status.refresh) { snapshot in
                    DetailRow(session.network.displayName) {
                        StatusBadge(
                            snapshot.chain.value.sync.title,
                            systemImage: snapshot.chain.value.sync == .synced ? "checkmark" : "hourglass",
                            tone: snapshot.chain.value.sync == .synced ? .positive : .warning
                        )
                    }
                    DetailRow("Latest block", snapshot.tipHeight.formatted())
                        .accessibilityIdentifier("tip-height")
                    if let mempool = snapshot.chain.value.mempool {
                        DetailRow("Waiting transactions", mempool.transactionCount.formatted())
                    }
                    if let fees = snapshot.fees {
                        DetailRow(FeeSpeed.fast.rawValue, rate(fees.value.nextBlock))
                        DetailRow(FeeSpeed.standard.rawValue, rate(fees.value.halfHour))
                        DetailRow(FeeSpeed.economy.rawValue, rate(fees.value.hour))
                    } else {
                        DetailRow("Fees", "Unavailable")
                    }
                    SourceRows(source: snapshot.chain.source, observedAt: snapshot.chain.observedAt)
                }
            }
        }
    }

    private func rate(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...1)))) sat/vB"
    }
}

/// Network badge, privacy toggle and refresh, shared by the main pages.
struct SessionToolbar: ToolbarContent {
    @Environment(AppModel.self) private var app
    @Environment(WalletSession.self) private var session

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            let isHidden = app.preferences.display.hidesAmounts
            Button(isHidden ? "Show Amounts" : "Hide Amounts", systemImage: isHidden ? "eye.slash" : "eye") {
                Task { await app.updateDisplay { $0.hidesAmounts.toggle() } }
            }
            .accessibilityIdentifier("toggle-amounts")
            Button("Refresh", systemImage: "arrow.clockwise") {
                Task { await session.refresh(display: app.preferences.display) }
            }
            .keyboardShortcut("r")
        }
        #if os(iOS)
        ToolbarItem(placement: .topBarLeading) { NetworkBadge(session.network) }
        #else
        ToolbarItem(placement: .navigation) { NetworkBadge(session.network) }
        #endif
    }
}

extension ChainStatus.Sync {
    var title: String {
        switch self {
        case .synced: "Synced"
        case .syncing: "Syncing"
        case .stale: "Out of date"
        }
    }
}
#endif
