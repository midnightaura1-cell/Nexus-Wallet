#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// Shows which server answers, and connects or disconnects a NexusWallet backend.
struct BackendSection: View {
    @Environment(AppModel.self) private var app
    @Environment(WalletSession.self) private var session
    @Binding var isConnecting: Bool

    var body: some View {
        Section {
            if let backend = app.preferences.backendURL {
                DetailRow("Server", backend.host() ?? "Unknown")
                DetailRow("Type", "Your NexusWallet backend")
                if app.isTokenTemporary {
                    NoticeBanner(
                        "This build can’t use the Keychain, so the access token is forgotten when you quit.",
                        kind: .information
                    )
                }
                Button("Use Public Service") { Task { await app.disconnectBackend() } }
                    .foregroundStyle(Color.nexusAccent)
            } else {
                DetailRow("Server", app.dependencies.configuration.blockchainServiceURL.host() ?? "Unknown")
                DetailRow("Type", "Public service")
            }
            switch session.status.state {
            case .loading: DetailRow("Status", "Connecting…")
            case .failed: DetailRow("Status", "Not reachable")
            case .loaded(let snapshot):
                DetailRow("Status", snapshot.chain.value.sync.title)
                DetailRow("Latest block", snapshot.tipHeight.formatted())
            }
            Button(app.preferences.backendURL == nil ? "Connect Backend" : "Change Backend") { isConnecting = true }
                .foregroundStyle(Color.nexusAccent)
                .accessibilityIdentifier("connect-backend")
        } header: {
            Text("Connection")
        } footer: {
            Text("With your own backend, addresses are looked up there and not at a public service.")
                .foregroundStyle(Color.nexusTextSecondary)
        }
    }
}

struct ConnectBackendView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var token = ""
    @State private var isChecking = false

    var body: some View {
        ModalSheet {
            FormPage {
                InputField(
                    "Server address", prompt: "https://", text: $address, kind: .address,
                    identifier: "backend-address"
                )
                InputField(
                    "Access token", prompt: "From your backend", text: $token, kind: .secret,
                    error: app.errorMessage, identifier: "backend-token"
                )
                NoticeBanner(
                    "The app checks the server before saving. The token is kept in the Keychain.",
                    kind: .information
                )
                Button(isChecking ? "Checking…" : "Connect") { connect() }
                    .buttonStyle(.nexusPrimary)
                    .disabled(address.isEmpty || token.isEmpty || isChecking)
                    .accessibilityIdentifier("save-backend")
            }
            .navigationTitle("Connect Backend")
        }
        .onAppear { app.errorMessage = nil }
        .onDisappear { app.errorMessage = nil }
    }

    private func connect() {
        isChecking = true
        Task {
            if await app.connectBackend(address: address, token: token) { dismiss() }
            isChecking = false
        }
    }
}
#endif
