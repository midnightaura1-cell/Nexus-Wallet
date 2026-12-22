#if canImport(SwiftUI)
import NexusCore
import SwiftUI

/// A neutral graphite token mark. Not an official logo.
public struct AssetIcon: View {
    private let asset: Asset
    @ScaledMetric(relativeTo: .body) private var size = 40

    public init(_ asset: Asset) {
        self.asset = asset
    }

    public var body: some View {
        mark
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(asset.isConnected ? Color.nexusAccent : Color.nexusTextSecondary)
            .frame(width: size, height: size)
            .background(Color.nexusSurfaceRaised, in: Circle())
            .overlay(Circle().strokeBorder(Color.nexusStroke))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var mark: some View {
        switch asset {
        case .bitcoin: Image(systemName: "bitcoinsign")
        case .ethereum: Text(verbatim: "Ξ")
        case .solana: Text(verbatim: "◎")
        case .cosmos: Image(systemName: "atom")
        }
    }
}

/// An asset in a list, with its value or status on the right.
public struct AssetRow<Value: View>: View {
    private let asset: Asset
    private let value: Value

    public init(_ asset: Asset, @ViewBuilder value: () -> Value) {
        self.asset = asset
        self.value = value()
    }

    public var body: some View {
        HStack(spacing: Spacing.compact) {
            AssetIcon(asset)
            VStack(alignment: .leading) {
                Text(asset.name)
                    .font(.nexusHeading)
                    .foregroundStyle(Color.nexusTextPrimary)
                Text(asset.symbol)
                    .font(.nexusCaption)
                    .foregroundStyle(Color.nexusTextSecondary)
            }
            Spacer(minLength: Spacing.small)
            VStack(alignment: .trailing) { value }
        }
        .frame(minHeight: Layout.minimumTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// An asset on the dashboard.
public struct AssetCard<Value: View>: View {
    private let asset: Asset
    private let value: Value

    public init(_ asset: Asset, @ViewBuilder value: () -> Value) {
        self.asset = asset
        self.value = value()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.compact) {
            HStack(spacing: Spacing.compact) {
                AssetIcon(asset)
                VStack(alignment: .leading) {
                    Text(asset.name)
                        .font(.nexusHeading)
                        .foregroundStyle(Color.nexusTextPrimary)
                    Text(asset.symbol)
                        .font(.nexusCaption)
                        .foregroundStyle(Color.nexusTextSecondary)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: Spacing.tight) { value }
        }
        .padding(Spacing.medium)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
#endif
