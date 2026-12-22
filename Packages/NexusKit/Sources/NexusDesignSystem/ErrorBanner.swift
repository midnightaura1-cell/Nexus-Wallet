#if canImport(SwiftUI)
import SwiftUI

/// An inline error message. Uses an icon as well as colour.
public struct ErrorBanner: View {
    private let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.callout)
            .foregroundStyle(Color.nexusWarning)
            .accessibilityIdentifier("error-message")
    }
}
#endif
