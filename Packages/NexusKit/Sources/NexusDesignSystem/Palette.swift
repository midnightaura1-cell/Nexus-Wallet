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

/// The raw brand palette. NexusWallet is always dark: midnight behind,
/// graphite surfaces, silver text, and electric blue only for what can be
/// acted on. Views use the `Color.nexus…` names instead.
enum Palette {
    static let midnight = RGB(0x07090D)
    static let graphite = RGB(0x13161C)
    static let graphiteRaised = RGB(0x1D2129)
    static let stroke = RGB(0x2C323C)
    static let silver = RGB(0xE8EBF0)
    static let silverMuted = RGB(0xA3ABB8)
    static let electricBlue = RGB(0x5B9BFF)
    static let positive = RGB(0x5FD394)
    static let warning = RGB(0xFFB45C)
}
