import Foundation
import Testing
@testable import NexusDesignSystem

@Suite struct PaletteTests {
    /// WCAG 2.1 AA requires 4.5:1 for body text.
    @Test(arguments: [
        Palette.textPrimary, Palette.textSecondary, Palette.accent, Palette.positive, Palette.warning,
    ])
    func textIsReadable(color: AdaptiveColor) {
        for background in [Palette.background, Palette.surface] {
            #expect(contrast(color.light, background.light) >= 4.5)
            #expect(contrast(color.dark, background.dark) >= 4.5)
        }
    }

    private func contrast(_ a: RGB, _ b: RGB) -> Double {
        let values = [luminance(a), luminance(b)].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    private func luminance(_ color: RGB) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }
}
