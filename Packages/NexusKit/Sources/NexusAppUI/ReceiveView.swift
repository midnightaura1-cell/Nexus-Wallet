#if canImport(SwiftUI)
import CoreImage
import CoreImage.CIFilterBuiltins
import NexusDesignSystem
import NexusFeatures
import NexusStorage
import SwiftUI

/// Shows a watched address as text and QR code.
struct ReceiveView: View {
    @Environment(WalletSession.self) private var session
    @State private var selection: WatchedAddress.ID?
    @State private var isAdding = false

    var body: some View {
        FormPage {
            LoadableView(state: session.watchlist.state, retry: session.watchlist.load) { addresses in
                if let watched = addresses.first(where: { $0.id == selection }) ?? addresses.first {
                    content(watched, of: addresses)
                } else {
                    EmptyState(
                        "No Address to Share",
                        message: "Add an address you control to receive bitcoin to it.",
                        systemImage: "qrcode", actionTitle: "Add Address"
                    ) { isAdding = true }
                }
            }
        }
        .navigationTitle("Receive")
        .sheet(isPresented: $isAdding) { AddAddressView() }
    }

    @ViewBuilder
    private func content(_ watched: WatchedAddress, of addresses: [WatchedAddress]) -> some View {
        if addresses.count > 1 {
            Picker("Address", selection: Binding { @MainActor in
                watched.id
            } set: { @MainActor id in
                selection = id
            }) {
                ForEach(addresses) { Text($0.label).tag($0.id) }
            }
        }
        Card {
            VStack(spacing: Spacing.medium) {
                HStack {
                    Text(watched.label).font(.nexusHeading).foregroundStyle(Color.nexusTextPrimary)
                    Spacer()
                    NetworkBadge(watched.network)
                }
                if let code = QRCode.image(for: "bitcoin:\(watched.address)") {
                    Image(decorative: code, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(Spacing.compact)
                        .background(.white, in: RoundedRectangle(cornerRadius: CornerRadius.control))
                        .frame(maxWidth: 240)
                        .accessibilityElement()
                        .accessibilityLabel("QR code for \(watched.label)")
                        .accessibilityAddTraits(.isImage)
                }
                Text(watched.address)
                    .font(.nexusCode)
                    .foregroundStyle(Color.nexusTextPrimary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("receive-address")
            }
        }
        NoticeBanner(
            "Only share this address if you hold its private key in another wallet. "
                + "NexusWallet can’t spend what arrives here.",
            kind: .information
        )
        VStack(spacing: Spacing.compact) {
            CopyButton("Copy Address", text: watched.address).buttonStyle(.nexusPrimary)
            ShareLink("Share", item: watched.address).buttonStyle(.nexusSecondary)
        }
    }
}

private enum QRCode {
    static func image(for text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
#endif
