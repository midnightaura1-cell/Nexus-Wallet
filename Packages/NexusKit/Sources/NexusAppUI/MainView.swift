#if canImport(SwiftUI)
import NexusCore
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

/// A form that opens as a sheet on iPhone and as a sidebar page on the Mac.
enum TransactionFlow: String, CaseIterable, Identifiable {
    case receive = "Receive", send = "Send", swap = "Swap", buy = "Buy", sell = "Sell"

    var id: Self { self }

    var icon: String {
        switch self {
        case .receive: "arrow.down.left"
        case .send: "arrow.up.right"
        case .swap: "arrow.left.arrow.right"
        case .buy: "plus"
        case .sell: "minus"
        }
    }

    @ViewBuilder @MainActor
    var screen: some View {
        switch self {
        case .receive: ReceiveView()
        case .send: SendView()
        case .swap: TradeView(kind: .swap)
        case .buy: TradeView(kind: .buy)
        case .sell: TradeView(kind: .sell)
        }
    }
}

/// A top-level page.
enum Page: Hashable {
    case dashboard, wallet, activity, settings
    case flow(TransactionFlow)

    static let main: [Page] = [.dashboard, .wallet, .activity]

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .wallet: "Wallet"
        case .activity: "Activity"
        case .settings: "Settings"
        case .flow(let flow): flow.rawValue
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .wallet: "wallet.pass"
        case .activity: "clock"
        case .settings: "gearshape"
        case .flow(let flow): flow.icon
        }
    }

    @ViewBuilder @MainActor
    var screen: some View {
        switch self {
        case .dashboard: DashboardView()
        case .wallet: WalletView()
        case .activity: ActivityView()
        case .settings: SettingsView()
        case .flow(let flow): flow.screen
        }
    }
}

/// Lets any screen open another part of the app without knowing how it is presented.
struct Navigator {
    var open: @MainActor (Page) -> Void = { _ in }
}

extension EnvironmentValues {
    @Entry var navigator = Navigator()
}

/// The unlocked app for one network.
struct MainView: View {
    let app: AppModel
    @State private var session: WalletSession
    @Environment(\.scenePhase) private var scenePhase

    private struct Activity: Equatable {
        let session: ObjectIdentifier
        let isActive: Bool
    }

    init(app: AppModel) {
        self.app = app
        _session = State(initialValue: WalletSession(
            network: app.preferences.network, reader: app.reader, wallet: app.wallet,
            dependencies: app.dependencies
        ))
    }

    var body: some View {
        PageNavigation()
            .environment(app)
            .environment(session)
            .environment(\.bitcoinUnit, app.preferences.display.unit)
            .environment(\.hidesAmounts, app.preferences.display.hidesAmounts)
            .task(id: Activity(session: ObjectIdentifier(session), isActive: scenePhase != .background)) {
                // Cancelled in the background and when the session is replaced.
                guard scenePhase != .background else { return }
                await session.keepFresh { app.preferences.display }
            }
            .onChange(of: app.readerVersion) {
                session = WalletSession(
                    network: app.preferences.network, reader: app.reader, wallet: app.wallet,
                    dependencies: app.dependencies
                )
            }
            .onChange(of: app.preferences.display) { old, new in
                if old.currency != new.currency || old.showsMarketPrices != new.showsMarketPrices {
                    Task { await session.portfolio.refreshMarket(display: new) }
                }
            }
    }
}

#if os(macOS)
/// Sidebar navigation.
private struct PageNavigation: View {
    @State private var page: Page? = .dashboard

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                Section("Portfolio") { rows(Page.main) }
                Section("Transact") { rows(TransactionFlow.allCases.map(Page.flow)) }
                Section("App") { rows([.settings]) }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
        } detail: {
            NavigationStack {
                (page ?? .dashboard).screen.appDestinations()
            }
            .id(page)
            .background(Color.nexusBackground)
        }
        .environment(\.navigator, Navigator { page = $0 })
    }

    private func rows(_ pages: [Page]) -> some View {
        ForEach(pages, id: \.self) { page in
            Label(page.title, systemImage: page.icon)
                .accessibilityIdentifier("page-\(page.title)")
        }
    }
}
#else
/// Tab navigation, with transaction forms as sheets.
private struct PageNavigation: View {
    @Environment(WalletSession.self) private var session
    @State private var page = Page.dashboard
    @State private var flow: TransactionFlow?

    var body: some View {
        TabView(selection: $page) {
            ForEach(Page.main + [.settings], id: \.self) { page in
                NavigationStack {
                    page.screen.appDestinations()
                }
                // Forget screens opened for another network, but stay in Settings.
                .id(page == .settings ? nil : session.network)
                .tabItem { Label(page.title, systemImage: page.icon) }
                .tag(page)
            }
        }
        .environment(\.navigator, Navigator { target in
            if case .flow(let flow) = target { self.flow = flow } else { page = target }
        })
        .sheet(item: $flow) { flow in
            ModalSheet { flow.screen }
        }
    }
}
#endif

extension View {
    /// Screens that can be pushed from anywhere.
    fileprivate func appDestinations() -> some View {
        navigationDestination(for: Asset.self) { AssetDetailView(asset: $0) }
            .navigationDestination(for: WatchedAddress.self) { AddressDetailView(watched: $0) }
            .navigationDestination(for: ActivityItem.self) { ActivityDestination(item: $0) }
            .navigationDestination(for: UnspentOutputsRoute.self) { UnspentOutputsDestination(route: $0) }
            .navigationDestination(for: SettingsPage.self) { $0.screen }
    }
}

// These hand the current reader to screens that load data of their own.

private struct ActivityDestination: View {
    let item: ActivityItem
    @Environment(WalletSession.self) private var session

    var body: some View { ActivityDetailView(item: item, reader: session.reader) }
}

private struct UnspentOutputsDestination: View {
    let route: UnspentOutputsRoute
    @Environment(WalletSession.self) private var session

    var body: some View { UnspentOutputsView(watched: route.watched, reader: session.reader) }
}
#endif
