#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

struct AddAddressView: View {
    @Environment(WalletSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var label = ""
    @State private var isSaving = false

    var body: some View {
        let model = session.watchlist
        ModalSheet {
            FormPage {
                InputField(
                    "\(session.network.displayName) address", prompt: "Public address", text: $address,
                    kind: .address, error: model.errorMessage, identifier: "address-field"
                )
                InputField("Label", prompt: "Optional", text: $label, identifier: "label-field")
                NoticeBanner(
                    "Only enter public addresses. Never enter a recovery phrase or private key here.", kind: .information
                )
                Button("Save") { save() }
                    .buttonStyle(.nexusPrimary)
                    .disabled(address.isEmpty || isSaving)
                    .accessibilityIdentifier("save-address")
            }
            .navigationTitle("Add Address")
        }
        .onAppear { model.errorMessage = nil }
        .onDisappear { model.errorMessage = nil }
    }

    private func save() {
        isSaving = true
        Task {
            if await session.watchlist.add(address: address, label: label) {
                dismiss()
                await session.portfolio.refreshBalances()
            }
            isSaving = false
        }
    }
}

/// A scrolling column of fields that stays readable on wide windows.
struct FormPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) { content }
                .frame(maxWidth: Layout.readableWidth)
                .frame(maxWidth: .infinity)
                .padding(Spacing.medium)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.nexusBackground)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
#endif
