#if canImport(SwiftUI)
import SwiftUI

/// A labelled text field that shows its own validation error.
public struct InputField<Accessory: View>: View {
    public enum Kind: Sendable { case text, address, amount, secret }

    private let title: String
    private let prompt: String
    private let kind: Kind
    private let error: String?
    private let identifier: String
    private let accessory: Accessory
    @Binding private var text: String
    @FocusState private var isFocused: Bool

    /// - Parameter identifier: Accessibility identifier for UI tests.
    public init(
        _ title: String, prompt: String = "", text: Binding<String>, kind: Kind = .text, error: String? = nil,
        identifier: String, @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.prompt = prompt
        _text = text
        self.kind = kind
        self.error = error
        self.identifier = identifier
        self.accessory = accessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(title)
                .font(.nexusCaption)
                .foregroundStyle(Color.nexusTextSecondary)
                .accessibilityHidden(true)
            HStack(spacing: Spacing.small) {
                field
                accessory
            }
            .padding(.horizontal, Spacing.compact)
            .frame(minHeight: Layout.minimumTarget + 4)
            .background(Color.nexusSurfaceRaised, in: shape)
            .overlay(shape.strokeBorder(borderColor, lineWidth: isFocused || error != nil ? 1.5 : 1))
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.nexusCaption)
                    .foregroundStyle(Color.nexusWarning)
                    .accessibilityIdentifier("\(identifier)-error")
            }
        }
    }

    @ViewBuilder
    private var input: some View {
        let prompt = Text(prompt).foregroundStyle(Color.nexusTextSecondary)
        if kind == .secret {
            SecureField(title, text: $text, prompt: prompt)
        } else {
            TextField(title, text: $text, prompt: prompt)
        }
    }

    private var field: some View {
        input
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(kind == .address || kind == .secret ? .nexusCode : .nexusAmount)
            .foregroundStyle(Color.nexusTextPrimary)
            .autocorrectionDisabled(kind != .text)
            #if os(iOS)
            .textInputAutocapitalization(kind == .text ? .sentences : .never)
            .keyboardType(kind == .amount ? .decimalPad : .default)
            #endif
            .focused($isFocused)
            .frame(maxWidth: .infinity, minHeight: Layout.minimumTarget)
            .accessibilityLabel(title)
            .accessibilityHint(error ?? "")
            .accessibilityIdentifier(identifier)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: CornerRadius.control, style: .continuous)
    }

    private var borderColor: Color {
        if error != nil { return .nexusWarning }
        return isFocused ? .nexusAccent : .nexusStroke
    }
}

extension InputField where Accessory == EmptyView {
    public init(
        _ title: String, prompt: String = "", text: Binding<String>, kind: Kind = .text, error: String? = nil,
        identifier: String
    ) {
        self.init(title, prompt: prompt, text: text, kind: kind, error: error, identifier: identifier) {
            EmptyView()
        }
    }
}
#endif
