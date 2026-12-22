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
            Text("NexusWallet is locked").font(.title2.bold())
            if let message = app.errorMessage {
                ErrorBanner(message)
            }
            Button("Unlock") { Task { await app.unlock() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("unlock")
        }
        .padding(Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nexusBackground)
    }
}
#endif
