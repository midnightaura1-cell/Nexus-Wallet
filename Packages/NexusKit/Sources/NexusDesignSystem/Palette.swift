/// An sRGB colour, kept free of SwiftUI so its contrast can be unit tested.
struct RGB: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: UInt32) {
        red = Double(hex >> 16 & 0xff) / 255
        green = Double(hex >> 8 & 0xff) / 255
        blue = Double(hex & 0xff) / 255
    }
}

struct AdaptiveColor: Sendable {
    let light: RGB
    let dark: RGB
}

/// The raw brand palette. Views use the `Color.nexus…` names instead.
enum Palette {
    static let background = AdaptiveColor(light: RGB(0xF5F6F8), dark: RGB(0x0E1116))
    static let surface = AdaptiveColor(light: RGB(0xFFFFFF), dark: RGB(0x191E26))
    static let textPrimary = AdaptiveColor(light: RGB(0x14181F), dark: RGB(0xF2F4F7))
    static let textSecondary = AdaptiveColor(light: RGB(0x565F6D), dark: RGB(0xA3ADBB))
    static let accent = AdaptiveColor(light: RGB(0x1F5FBF), dark: RGB(0x7FB2FF))
    static let positive = AdaptiveColor(light: RGB(0x14733F), dark: RGB(0x5FD394))
    static let warning = AdaptiveColor(light: RGB(0x8F4A00), dark: RGB(0xFFB45C))
}
