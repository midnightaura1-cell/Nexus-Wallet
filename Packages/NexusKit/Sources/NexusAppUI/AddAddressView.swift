#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

struct AddAddressView: View {
    let model: WatchlistModel
    @State private var address = ""
    @State private var label = ""
    @State private var isSaving = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("\(model.network.displayName) address", text: $address)
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .accessibilityIdentifier("address-field")
                    TextField("Label (optional)", text: $label)
                        .accessibilityIdentifier("label-field")
                } footer: {
                    Text("Only enter public addresses. Never enter a recovery phrase or private key.")
                }
                if let message = model.errorMessage {
                    ErrorBanner(message)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add Address")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(address.isEmpty || isSaving)
                        .accessibilityIdentifier("save-address")
                }
            }
        }
        .frame(minWidth: 320, minHeight: 280)
        .onDisappear { model.errorMessage = nil }
    }

    private func save() {
        isSaving = true
        Task {
            if await model.add(address: address, label: label) { dismiss() }
            isSaving = false
        }
    }
}
#endif
