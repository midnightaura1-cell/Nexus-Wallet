/// A checked request, ready to show on a review screen.
///
/// Nothing can submit this review, and `unavailableReason` says why: there is no
/// key to pay with, or no provider to trade with. Real payments use `PaymentModel`.
public struct TransactionReview: Hashable, Sendable {
    public struct Row: Hashable, Identifiable, Sendable {
        public let label: String
        public let value: String

        public var id: String { label }

        init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }

    public let title: String
    public let rows: [Row]
    public let unavailableReason: String
    /// Label of the disabled final button, such as "Send Bitcoin".
    public let actionTitle: String
}
