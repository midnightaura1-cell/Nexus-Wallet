#if canImport(SwiftUI)
import NexusCore
import SwiftUI

/// A small outlined label. The text carries the meaning; colour only supports it.
public struct StatusBadge: View {
    public enum Tone: Sendable { case neutral, accent, positive, warning }

    private let title: String
    private let systemImage: String?
    private let tone: Tone

    public init(_ title: String, systemImage: String? = nil, tone: Tone = .neutral) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
    }

    public var body: some View {
        HStack(spacing: Spacing.tight) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            Text(title)
        }
        .font(.system(.caption, weight: .semibold))
        .foregroundStyle(color)
        .fixedSize()
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.tight)
        .overlay(Capsule().strokeBorder(color.opacity(0.5)))
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch tone {
        case .neutral: .nexusTextSecondary
        case .accent: .nexusAccent
        case .positive: .nexusPositive
        case .warning: .nexusWarning
        }
    }
}

/// Names the active network. Mainnet stands out because its coins are real money.
public struct NetworkBadge: View {
    private let network: BitcoinNetwork

    public init(_ network: BitcoinNetwork) {
        self.network = network
    }

    public var body: some View {
        StatusBadge(network.displayName, tone: network.hasRealValue ? .warning : .accent)
            .accessibilityLabel("Network: \(network.displayName)")
    }
}
#endif
