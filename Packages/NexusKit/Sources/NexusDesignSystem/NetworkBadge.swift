#if canImport(SwiftUI)
import NexusCore
import SwiftUI

/// Names the active network. Mainnet stands out because its coins are real money.
public struct NetworkBadge: View {
    private let network: BitcoinNetwork

    public init(_ network: BitcoinNetwork) {
        self.network = network
    }

    public var body: some View {
        let color = network.hasRealValue ? Color.nexusWarning : Color.nexusAccent
        Text(network.displayName)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.small / 2)
            .overlay(Capsule().strokeBorder(color))
            .accessibilityLabel("Network: \(network.displayName)")
    }
}
#endif
