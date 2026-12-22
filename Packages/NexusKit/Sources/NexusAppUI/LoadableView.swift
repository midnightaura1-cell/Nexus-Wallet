#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// Shows a loading indicator, an error with a retry button, or the loaded content.
struct LoadableView<Value: Sendable, Content: View>: View {
    let state: Loadable<Value>
    let retry: @MainActor () async -> Void
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        switch state {
        case .loading: LoadingIndicator()
        case .failed(let message): ErrorState(message, retry: retry)
        case .loaded(let value): content(value)
        }
    }
}
#endif
