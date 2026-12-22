#if canImport(SwiftUI)
import SwiftUI

/// A graphite surface that groups related content.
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
        .cardSurface()
    }
}

extension View {
    /// The background and hairline edge of a card.
    public func cardSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous)
        return background(Color.nexusSurface, in: shape)
            .overlay(shape.strokeBorder(Color.nexusStroke))
    }

    /// Puts a `List` or `Form` on the midnight background. Give sections `.listRowBackground(Color.nexusSurface)`.
    public func nexusListStyle() -> some View {
        scrollContentBackground(.hidden)
            .background(Color.nexusBackground)
    }
}
#endif
