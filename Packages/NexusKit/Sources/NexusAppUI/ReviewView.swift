#if canImport(SwiftUI)
import NexusDesignSystem
import NexusFeatures
import SwiftUI

/// The last step of every transaction form. Its button stays disabled because
/// nothing in the app can carry the request out.
struct ReviewView: View {
    let review: TransactionReview

    var body: some View {
        FormPage {
            Card {
                ForEach(review.rows) { row in
                    DetailRow(row.label, row.value)
                    if row != review.rows.last { Divider() }
                }
            }
            NoticeBanner(review.unavailableReason, kind: .information)
            Button(review.actionTitle) {}
                .buttonStyle(.nexusPrimary)
                .disabled(true)
                .accessibilityHint("Not available yet")
                .accessibilityIdentifier("submit")
        }
        .navigationTitle(review.title)
    }
}
#endif
