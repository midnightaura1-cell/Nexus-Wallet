#if canImport(SwiftUI)
import SwiftUI

/// Filled for the main action of a screen, outlined for everything else.
public struct NexusButtonStyle: ButtonStyle {
    public enum Kind: Sendable { case primary, secondary }

    private let kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    public init(_ kind: Kind) {
        self.kind = kind
    }

    public func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.control, style: .continuous)
        let isFilled = kind == .primary && isEnabled
        configuration.label
            .font(.nexusHeading)
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, Spacing.compact)
            .frame(maxWidth: .infinity, minHeight: Layout.minimumTarget)
            .background(isFilled ? Color.nexusAccent : Color.nexusSurfaceRaised, in: shape)
            .overlay { if !isFilled { shape.strokeBorder(Color.nexusStroke) } }
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(shape)
    }

    private var foreground: Color {
        guard isEnabled else { return .nexusTextSecondary }
        return kind == .primary ? .nexusBackground : .nexusTextPrimary
    }
}

extension ButtonStyle where Self == NexusButtonStyle {
    public static var nexusPrimary: NexusButtonStyle { NexusButtonStyle(.primary) }
    public static var nexusSecondary: NexusButtonStyle { NexusButtonStyle(.secondary) }
}

/// A round icon with a label below, for the row of actions under the balance.
public struct QuickActionButton: View {
    private let title: String
    private let systemImage: String
    private let action: @MainActor () -> Void

    public init(_ title: String, systemImage: String, action: @escaping @MainActor () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.small) {
                Image(systemName: systemImage)
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(Color.nexusAccent)
                    .frame(width: 48, height: 48)
                    .background(Color.nexusSurfaceRaised, in: Circle())
                    .overlay(Circle().strokeBorder(Color.nexusStroke))
                Text(title)
                    .font(.nexusCaption)
                    .foregroundStyle(Color.nexusTextPrimary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
