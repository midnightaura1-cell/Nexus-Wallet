#if canImport(SwiftUI)
import SwiftUI

/// Text styles. All scale with Dynamic Type.
extension Font {
    /// The one large number on a screen.
    public static let nexusBalance = Font.system(.largeTitle, weight: .semibold).monospacedDigit()
    public static let nexusHeading = Font.system(.headline, weight: .semibold)
    public static let nexusBody = Font.system(.body)
    /// Amounts in rows and cards.
    public static let nexusAmount = Font.system(.body, weight: .medium).monospacedDigit()
    public static let nexusCaption = Font.system(.footnote)
    /// Addresses and transaction identifiers.
    public static let nexusCode = Font.system(.footnote, design: .monospaced)
}
#endif
