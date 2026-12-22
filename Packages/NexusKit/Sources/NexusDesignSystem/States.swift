#if canImport(SwiftUI)
import SwiftUI

public struct LoadingIndicator: View {
    private let title: String

    public init(_ title: String = "Loading") {
        self.title = title
    }

    public var body: some View {
        HStack(spacing: Spacing.compact) {
            ProgressView().controlSize(.small)
            Text(title)
                .font(.nexusCaption)
                .foregroundStyle(Color.nexusTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.large)
        .accessibilityElement(children: .combine)
    }
}

/// Explains why there is nothing here and what to do about it.
public struct EmptyState: View {
    private let title: String
    private let message: String
    private let systemImage: String
    private let actionTitle: String?
    private let action: @MainActor () -> Void

    public init(
        _ title: String, message: String, systemImage: String, actionTitle: String? = nil,
        action: @escaping @MainActor () -> Void = {}
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        StateLayout(title: title, message: message, systemImage: systemImage, color: .nexusTextSecondary) {
            if let actionTitle {
                Button(actionTitle) { action() }
                    .buttonStyle(.nexusSecondary)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .accessibilityIdentifier("empty-state")
    }
}

/// Says what went wrong and offers to try again.
public struct ErrorState: View {
    private let message: String
    private let retry: @MainActor () async -> Void

    public init(_ message: String, retry: @escaping @MainActor () async -> Void) {
        self.message = message
        self.retry = retry
    }

    public var body: some View {
        StateLayout(
            title: "Couldn’t Load", message: message, systemImage: "exclamationmark.triangle", color: .nexusWarning
        ) {
            Button("Try Again") { Task { await retry() } }
                .buttonStyle(.nexusSecondary)
                .fixedSize(horizontal: true, vertical: false)
        }
        .accessibilityIdentifier("error-state")
    }
}

private struct StateLayout<Actions: View>: View {
    let title: String
    let message: String
    let systemImage: String
    let color: Color
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: Spacing.compact) {
            Image(systemName: systemImage)
                .font(.title)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(title)
                .font(.nexusHeading)
                .foregroundStyle(Color.nexusTextPrimary)
            Text(message)
                .font(.nexusCaption)
                .foregroundStyle(Color.nexusTextSecondary)
                .frame(maxWidth: 360)
            actions
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(Spacing.large)
        .accessibilityElement(children: .contain)
    }
}

/// An inline message. Uses an icon as well as colour.
public struct NoticeBanner: View {
    public enum Kind: Sendable { case information, error }

    private let message: String
    private let kind: Kind

    public init(_ message: String, kind: Kind) {
        self.message = message
        self.kind = kind
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(systemName: kind == .error ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .foregroundStyle(kind == .error ? Color.nexusWarning : Color.nexusAccent)
                .accessibilityHidden(true)
            Text(message)
                .foregroundStyle(Color.nexusTextPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.nexusCaption)
        .padding(Spacing.compact)
        .background(
            Color.nexusSurfaceRaised,
            in: RoundedRectangle(cornerRadius: CornerRadius.control, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(kind == .error ? "error-message" : "notice")
    }
}
#endif
