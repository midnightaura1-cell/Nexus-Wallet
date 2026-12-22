#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import NexusSecurity
import NexusSigning
import SwiftUI

enum WalletSheet: String, Identifiable {
    case create, restore, phrase

    var id: Self { self }

    @ViewBuilder @MainActor
    var screen: some View {
        switch self {
        case .create: CreateWalletView()
        case .restore: RestoreWalletView()
        case .phrase: RecoveryPhraseView()
        }
    }
}

/// Creates, restores or manages the wallet whose key is on this device.
struct OwnWalletSection: View {
    @Environment(WalletSession.self) private var session
    @Binding var sheet: WalletSheet?
    @State private var isRemoving = false

    var body: some View {
        let wallet = session.wallet
        Section {
            if let message = wallet.errorMessage, sheet == nil {
                NoticeBanner(message, kind: .error)
            }
            switch wallet.state {
            case .loading:
                LoadingIndicator()
            case .failed(let message):
                ErrorState(message) { await wallet.load() }
            case .none where session.network == .mainnet:
                Text("Create a wallet on Testnet4 or Signet. On Mainnet this version only watches addresses.")
                    .foregroundStyle(Color.nexusTextSecondary)
            case .none:
                button("Create Wallet", "plus.circle", "create-wallet") { sheet = .create }
                button("Restore Wallet", "arrow.counterclockwise", "restore-wallet") { sheet = .restore }
            case .ready:
                ready(wallet)
            }
        } header: {
            Text("Your wallet")
        }
        .listRowBackground(Color.nexusSurface)
        .confirmationDialog(
            "Remove the wallet from this device?", isPresented: $isRemoving, titleVisibility: .visible
        ) {
            Button("Remove Wallet", role: .destructive) { Task { _ = await wallet.remove() } }
        } message: {
            Text("Without its recovery phrase nobody can ever spend its coins again.")
        }
    }

    @ViewBuilder
    private func ready(_ wallet: WalletModel) -> some View {
        if let address = wallet.address(on: session.network) {
            VStack(alignment: .leading, spacing: Spacing.tight) {
                Text("Address").foregroundStyle(Color.nexusTextSecondary)
                Text(address.text)
                    .font(.nexusCode)
                    .foregroundStyle(Color.nexusTextPrimary)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("wallet-address")
            }
        } else {
            Text("Your wallet works on Testnet4 and Signet only.").foregroundStyle(Color.nexusTextSecondary)
        }
        if wallet.isTemporary {
            NoticeBanner(
                "This build can’t use the Keychain, so the key is forgotten when you quit. "
                    + "Restore it with your recovery phrase.",
                kind: .information
            )
        }
        button("Show Recovery Phrase", "eye", "show-phrase") { sheet = .phrase }
        button("Remove Wallet", "trash", "remove-wallet") { isRemoving = true }
    }

    private func button(
        _ title: String, _ image: String, _ identifier: String, action: @escaping @MainActor () -> Void
    ) -> some View {
        Button(title, systemImage: image) {
            session.wallet.errorMessage = nil
            action()
        }
        .foregroundStyle(Color.nexusAccent)
        .accessibilityIdentifier(identifier)
    }
}

/// Shows a new phrase and saves the wallet once its owner has written it down.
private struct CreateWalletView: View {
    @Environment(WalletSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var phrase = RecoveryPhrase()
    @State private var isWrittenDown = false
    @State private var isSaving = false

    var body: some View {
        ModalSheet {
            FormPage {
                Text("Write these 12 words on paper, in order. They are the only way to get your wallet back, and anyone who has them can spend its coins.")
                    .foregroundStyle(Color.nexusTextPrimary)
                WordGrid(phrase: phrase)
                Toggle("I wrote down all 12 words", isOn: $isWrittenDown)
                    .foregroundStyle(Color.nexusTextPrimary)
                    .accessibilityIdentifier("phrase-written")
                if let message = session.wallet.errorMessage { NoticeBanner(message, kind: .error) }
                Button("Create Wallet") { save() }
                    .buttonStyle(.nexusPrimary)
                    .disabled(!isWrittenDown || isSaving)
                    .accessibilityIdentifier("save-wallet")
            }
            .navigationTitle("Create Wallet")
        }
    }

    private func save() {
        isSaving = true
        Task {
            if await session.wallet.save(phrase, on: session.network) {
                dismiss()
                await session.walletDidChange()
            }
            isSaving = false
        }
    }
}

private struct RestoreWalletView: View {
    @Environment(WalletSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?
    @State private var isSaving = false

    var body: some View {
        ModalSheet {
            FormPage {
                InputField(
                    "Recovery phrase", prompt: "12 to 24 words", text: $text, kind: .address,
                    error: error ?? session.wallet.errorMessage, identifier: "phrase-field"
                )
                NoticeBanner(
                    "Use a wallet made for test coins, not one that holds real bitcoin. The app uses its first "
                        + "native SegWit address (m/84'/1'/0'/0/0).",
                    kind: .information
                )
                Button("Restore Wallet") { save() }
                    .buttonStyle(.nexusPrimary)
                    .disabled(text.isEmpty || isSaving)
                    .accessibilityIdentifier("save-wallet")
            }
            .navigationTitle("Restore Wallet")
        }
        .onDisappear { text = "" }
    }

    private func save() {
        let phrase: RecoveryPhrase
        do {
            phrase = try RecoveryPhrase(Sensitive(text))
            error = nil
        } catch {
            self.error = AppError(error).message
            return
        }
        isSaving = true
        Task {
            if await session.wallet.save(phrase, on: session.network) {
                dismiss()
                await session.walletDidChange()
            }
            isSaving = false
        }
    }
}

/// Shows the saved phrase after authentication.
private struct RecoveryPhraseView: View {
    @Environment(WalletSession.self) private var session
    @State private var phrase: RecoveryPhrase?

    var body: some View {
        ModalSheet {
            FormPage {
                if let phrase {
                    Text("Anyone who sees these words can spend your coins.")
                        .foregroundStyle(Color.nexusTextPrimary)
                    WordGrid(phrase: phrase)
                } else if let message = session.wallet.errorMessage {
                    ErrorState(message) { await reveal() }
                } else {
                    LoadingIndicator("Waiting for authentication")
                }
            }
            .navigationTitle("Recovery Phrase")
        }
        .task { await reveal() }
        .onDisappear {
            phrase = nil
            session.wallet.errorMessage = nil
        }
    }

    private func reveal() async {
        session.wallet.errorMessage = nil
        phrase = await session.wallet.revealPhrase()
    }
}

/// Numbered words. Not selectable, so they do not end up in the clipboard.
private struct WordGrid: View {
    let phrase: RecoveryPhrase

    var body: some View {
        let words = Array(phrase.words.reveal().enumerated())
        Card {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], spacing: Spacing.compact) {
                ForEach(words, id: \.offset) { index, word in
                    HStack(spacing: Spacing.small) {
                        Text("\(index + 1).").foregroundStyle(Color.nexusTextSecondary)
                        Text(verbatim: word).foregroundStyle(Color.nexusTextPrimary)
                    }
                    .font(.nexusCode)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("phrase-word")
                }
            }
        }
    }
}
#endif
