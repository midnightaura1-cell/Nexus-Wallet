#if canImport(SwiftUI)
import NexusFeatures
import SwiftUI

/// Top-level navigation: a tab bar on iOS and a sidebar on macOS.
struct MainView: View {
    enum Section: String, CaseIterable, Identifiable {
        case overview = "Overview"
        case watchlist = "Watchlist"
        case settings = "Settings"

        var id: Self { self }

        var icon: String {
            switch self {
            case .overview: "chart.bar"
            case .watchlist: "eye"
            case .settings: "gearshape"
            }
        }
    }

    let app: AppModel
    @State private var selection: Section? = .overview

    var body: some View {
        #if os(macOS)
        NavigationSplitView {
            List(Section.allCases, selection: $selection) { section in
                Label(section.rawValue, systemImage: section.icon)
                    .accessibilityIdentifier("section-\(section.rawValue)")
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 200)
        } detail: {
            NavigationStack { content(for: selection ?? .overview) }
                .id(selection)
        }
        #else
        TabView(selection: $selection) {
            ForEach(Section.allCases) { section in
                NavigationStack { content(for: section) }
                    .tabItem { Label(section.rawValue, systemImage: section.icon) }
                    .tag(Optional(section))
            }
        }
        #endif
    }

    /// `id(network)` gives each network fresh screens, so data from two networks never mixes.
    @ViewBuilder
    private func content(for section: Section) -> some View {
        let network = app.preferences.network
        switch section {
        case .overview:
            OverviewView(network: network, reader: app.reader).id(network)
        case .watchlist:
            WatchlistView(network: network, reader: app.reader, dependencies: app.dependencies)
                .id(network)
        case .settings:
            SettingsView(app: app)
        }
    }
}
#endif
