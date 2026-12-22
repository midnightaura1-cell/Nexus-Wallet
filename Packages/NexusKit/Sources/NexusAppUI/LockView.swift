#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

struct LockView: View {
    let app: AppModel

    var body: some View {
        VStack(spacing: Spacing.large) {
            Image(systemName: "lock.shield")
                .font(.system(size: 56))
                .foregroundStyle(Color.nexusAccent)
                .accessibilityHidden(true)
            Text("NexusWallet is locked").font(.title2.weight(.semibold)).foregroundStyle(Color.nexusTextPrimary)
            if let message = app.errorMessage {
                NoticeBanner(message, kind: .error)
            }
            Button("Unlock") { Task { await app.unlock() } }
                .buttonStyle(.nexusPrimary)
                .frame(maxWidth: 280)
                .accessibilityIdentifier("unlock")
        }
        .padding(Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nexusBackground)
    }
}
#endif
