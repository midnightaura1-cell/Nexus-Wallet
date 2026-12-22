#if canImport(SwiftUI)
import NexusCore
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case security = "Security", network = "Network", privacy = "Privacy", application = "Application"

    var id: Self { self }

    var icon: String {
        switch self {
        case .security: "lock.shield"
        case .network: "network"
        case .privacy: "hand.raised"
        case .application: "slider.horizontal.3"
        }
    }

    var summary: String {
        switch self {
        case .security: "App Lock and authentication"
        case .network: "Bitcoin network and server"
        case .privacy: "Hidden amounts and data sharing"
        case .application: "Currency, units and version"
        }
    }

    @ViewBuilder @MainActor
    var screen: some View {
        switch self {
        case .security: SecuritySettings()
        case .network: NetworkSettings()
        case .privacy: PrivacySettings()
        case .application: ApplicationSettings()
        }
    }
}

struct SettingsView: View {
    var body: some View {
        List {
            Section {
                ForEach(SettingsPage.allCases) { page in
                    NavigationLink(value: page) {
                        Label {
                            VStack(alignment: .leading) {
                                Text(page.rawValue).foregroundStyle(Color.nexusTextPrimary)
                                Text(page.summary)
                                    .font(.nexusCaption)
                                    .foregroundStyle(Color.nexusTextSecondary)
                            }
                        } icon: {
                            Image(systemName: page.icon).foregroundStyle(Color.nexusAccent)
                        }
                        .frame(minHeight: Layout.minimumTarget)
                    }
                    .accessibilityIdentifier("settings-\(page.rawValue)")
                }
            }
            .listRowBackground(Color.nexusSurface)
        }
        .nexusListStyle()
        .navigationTitle("Settings")
    }
}

/// A grouped form that shows the last settings error on top.
private struct SettingsForm<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(AppModel.self) private var app

    var body: some View {
        Form {
            if let message = app.errorMessage {
                NoticeBanner(message, kind: .error)
            }
            content
                .listRowBackground(Color.nexusSurface)
        }
        .formStyle(.grouped)
        .nexusListStyle()
        .navigationTitle(title)
        .onDisappear { app.errorMessage = nil }
    }
}

private struct SecuritySettings: View {
    @Environment(AppModel.self) private var app

    private var keyState: String {
        switch app.wallet.state {
        case .loading: "Checking…"
        case .none: "None"
        case .ready: app.wallet.isTemporary ? "Until you quit" : "In the Keychain"
        case .failed: "Unknown"
        }
    }

    var body: some View {
        SettingsForm(title: "Security") {
            Section {
                Toggle("App Lock", isOn: Binding { @MainActor in
                    app.preferences.isAppLockEnabled
                } set: { @MainActor enabled in
                    Task { await app.setAppLock(enabled: enabled) }
                })
                .accessibilityIdentifier("app-lock")
                if app.preferences.isAppLockEnabled {
                    Picker("Lock after leaving", selection: Binding { @MainActor in
                        app.preferences.lockDelay
                    } set: { @MainActor delay in
                        Task { await app.setLockDelay(delay) }
                    }) {
                        Text("Immediately").tag(LockDelay.immediately)
                        Text("1 minute").tag(LockDelay.oneMinute)
                        Text("5 minutes").tag(LockDelay.fiveMinutes)
                    }
                }
            } header: {
                Text("Authentication")
            } footer: {
                Text("Opens with Face ID, Touch ID or your passcode. Changing these settings needs the same check.")
                    .foregroundStyle(Color.nexusTextSecondary)
            }
            Section {
                DetailRow("Wallet key on this device", keyState)
                DetailRow("Can sign and send", "Test networks only")
            } header: {
                Text("Keys")
            } footer: {
                Text("The key is made on this device and never sent to a server.")
                    .foregroundStyle(Color.nexusTextSecondary)
            }
        }
    }
}

private struct NetworkSettings: View {
    @Environment(AppModel.self) private var app
    @State private var isConnecting = false

    var body: some View {
        SettingsForm(title: "Network") {
            Section {
                Picker("Bitcoin network", selection: Binding { @MainActor in
                    app.preferences.network
                } set: { @MainActor network in
                    Task { await app.selectNetwork(network) }
                }) {
                    ForEach(BitcoinNetwork.selectable) { Text($0.displayName).tag($0) }
                }
                .accessibilityIdentifier("network-picker")
            } footer: {
                Text("Mainnet uses real bitcoin. Testnet4 and Signet coins have no value. Each has its own addresses.")
                    .foregroundStyle(Color.nexusTextSecondary)
            }
            BackendSection(isConnecting: $isConnecting)
        }
        .sheet(isPresented: $isConnecting) { ConnectBackendView() }
    }
}

private struct PrivacySettings: View {
    var body: some View {
        SettingsForm(title: "Privacy") {
            Section {
                DisplayToggle(title: "Hide amounts", keyPath: \.hidesAmounts)
            } footer: {
                Text("Replaces balances and amounts with dots.").foregroundStyle(Color.nexusTextSecondary)
            }
            Section {
                DisplayToggle(title: "Market prices", keyPath: \.showsMarketPrices)
            } footer: {
                Text("Downloads Bitcoin prices from mempool.space on Mainnet, also when you use your own backend. The request doesn’t include your addresses.")
                    .foregroundStyle(Color.nexusTextSecondary)
            }
            Section("What is shared") {
                Text("The server can see the addresses you look up and your IP address, and could link them.")
                    .foregroundStyle(Color.nexusTextPrimary)
                Text("Balances are saved on this device for up to a day, to show them without a connection.")
                    .foregroundStyle(Color.nexusTextPrimary)
                Text("NexusWallet has no analytics, tracking or accounts.")
                    .foregroundStyle(Color.nexusTextPrimary)
            }
        }
    }
}

private struct DisplayToggle: View {
    let title: String
    let keyPath: WritableKeyPath<DisplayPreferences, Bool> & Sendable
    @Environment(AppModel.self) private var app

    var body: some View {
        Toggle(title, isOn: Binding { @MainActor in
            app.preferences.display[keyPath: keyPath]
        } set: { @MainActor isOn in
            Task { await app.updateDisplay { $0[keyPath: keyPath] = isOn } }
        })
    }
}

private struct ApplicationSettings: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        SettingsForm(title: "Application") {
            Section {
                Picker("Currency", selection: Binding { @MainActor in
                    app.preferences.display.currency
                } set: { @MainActor currency in
                    Task { await app.updateDisplay { $0.currency = currency } }
                }) {
                    ForEach(FiatCurrency.allCases) { currency in
                        Text(verbatim: name(of: currency)).tag(currency)
                    }
                }
                Picker("Bitcoin unit", selection: Binding { @MainActor in
                    app.preferences.display.unit
                } set: { @MainActor unit in
                    Task { await app.updateDisplay { $0.unit = unit } }
                }) {
                    ForEach(BitcoinUnit.allCases) { Text($0.name).tag($0) }
                }
            }
            Section("About") {
                DetailRow("Version", app.dependencies.configuration.version)
            }
        }
    }

    private func name(of currency: FiatCurrency) -> String {
        let name = Locale.autoupdatingCurrent.localizedString(forCurrencyCode: currency.code)
        return name.map { "\(currency.code) · \($0)" } ?? currency.code
    }
}
#endif
