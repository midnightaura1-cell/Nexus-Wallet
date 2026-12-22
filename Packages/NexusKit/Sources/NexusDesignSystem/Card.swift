#if canImport(SwiftUI)
import SwiftUI

/// A raised surface that groups related content.
public struct Card<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.medium)
        .background(Color.nexusSurface, in: RoundedRectangle(cornerRadius: CornerRadius.card))
    }
}
#endif
