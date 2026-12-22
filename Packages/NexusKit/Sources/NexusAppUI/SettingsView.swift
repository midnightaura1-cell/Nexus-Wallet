#if canImport(SwiftUI)
import NexusCore
import NexusDesignSystem
import NexusFeatures
import SwiftUI

struct SettingsView: View {
    let app: AppModel

    var body: some View {
        Form {
            if let message = app.errorMessage {
                ErrorBanner(message)
            }
            Section {
                Picker("Bitcoin network", selection: network) {
                    ForEach(BitcoinNetwork.allCases) { Text($0.displayName).tag($0) }
                }
                .accessibilityIdentifier("network-picker")
            } footer: {
                Text("""
                NexusWallet is read-only. Balances come from mempool.space, which can see the \
                addresses you look up and your IP address.
                """)
            }
            Section {
                Toggle("App Lock", isOn: appLock)
                    .accessibilityIdentifier("app-lock")
            } footer: {
                Text("Requires Face ID, Touch ID or your passcode to open the app.")
            }
            Section {
                LabeledContent("Version") { Text(verbatim: app.dependencies.configuration.version) }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }

    private var network: Binding<BitcoinNetwork> {
        Binding { @MainActor in
            app.preferences.network
        } set: { @MainActor network in
            Task { await app.selectNetwork(network) }
        }
    }

    private var appLock: Binding<Bool> {
        Binding { @MainActor in
            app.preferences.isAppLockEnabled
        } set: { @MainActor enabled in
            Task { await app.setAppLock(enabled: enabled) }
        }
    }
}
#endif
