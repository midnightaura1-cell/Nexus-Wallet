#if canImport(SwiftUI)
import SwiftUI

/// Semantic colours. Each adapts to light and dark mode.
extension Color {
    public static let nexusBackground = Color(Palette.background)
    public static let nexusSurface = Color(Palette.surface)
    public static let nexusTextPrimary = Color(Palette.textPrimary)
    public static let nexusTextSecondary = Color(Palette.textSecondary)
    public static let nexusAccent = Color(Palette.accent)
    /// Incoming funds and success.
    public static let nexusPositive = Color(Palette.positive)
    /// Errors, and anything involving real money.
    public static let nexusWarning = Color(Palette.warning)
}

#if canImport(UIKit)
import UIKit

extension Color {
    init(_ color: AdaptiveColor) {
        self.init(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? color.dark : color.light
            return UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        })
    }
}
#elseif canImport(AppKit)
import AppKit

extension Color {
    init(_ color: AdaptiveColor) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let rgb = isDark ? color.dark : color.light
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        })
    }
}
#endif
#endif
