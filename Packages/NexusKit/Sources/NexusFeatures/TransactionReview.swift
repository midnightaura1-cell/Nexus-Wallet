/// A checked request, ready to show on a review screen.
///
/// Reviewing is where Phase 2 stops. Nothing can submit a review: there is no
/// signing, broadcasting or trading code, and `unavailableReason` says so.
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
