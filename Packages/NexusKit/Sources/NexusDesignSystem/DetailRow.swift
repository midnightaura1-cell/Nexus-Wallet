#if canImport(SwiftUI)
import SwiftUI

/// A label and its value. Moves the value below the label when space is short.
public struct DetailRow<Value: View>: View {
    private let label: String
    private let value: Value

    public init(_ label: String, @ViewBuilder value: () -> Value) {
        self.label = label
        self.value = value()
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
                labelText
                Spacer(minLength: Spacing.medium)
                value.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: Spacing.tight) {
                labelText
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color.nexusTextPrimary)
        .accessibilityElement(children: .combine)
    }

    private var labelText: some View {
        Text(label).foregroundStyle(Color.nexusTextSecondary)
    }
}

extension DetailRow where Value == Text {
    public init(_ label: String, _ value: String) {
        self.init(label) { Text(verbatim: value) }
    }
}
#endif
