#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// Says whether the balance on screen is live, and how old it is.
struct FreshnessLabel: View {
    let portfolio: Portfolio

    var body: some View {
        if let observedAt = portfolio.observedAt {
            // Redrawn every 30 seconds, so data does not stay "live" when updates stop.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                HStack(spacing: Spacing.small) {
                    if portfolio.isLive(at: context.date) {
                        StatusBadge("Live", systemImage: "dot.radiowaves.left.and.right", tone: .positive)
                    } else {
                        StatusBadge("Saved data", systemImage: "clock.arrow.circlepath", tone: .warning)
                    }
                    Text("Updated \(observedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.nexusCaption)
                        .foregroundStyle(Color.nexusTextSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("freshness")
            }
        }
    }
}
#endif
