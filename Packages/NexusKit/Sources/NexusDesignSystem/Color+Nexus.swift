#if canImport(SwiftUI)
import SwiftUI

/// Semantic colours.
extension Color {
    public static let nexusBackground = Color(Palette.midnight)
    public static let nexusSurface = Color(Palette.graphite)
    /// Controls and highlights on top of a surface.
    public static let nexusSurfaceRaised = Color(Palette.graphiteRaised)
    /// Hairlines around surfaces.
    public static let nexusStroke = Color(Palette.stroke)
    public static let nexusTextPrimary = Color(Palette.silver)
    public static let nexusTextSecondary = Color(Palette.silverMuted)
    /// Anything that can be acted on, and chart lines.
    public static let nexusAccent = Color(Palette.electricBlue)
    /// Incoming funds and success.
    public static let nexusPositive = Color(Palette.positive)
    /// Errors, and anything involving real money.
    public static let nexusWarning = Color(Palette.warning)

    init(_ color: RGB) {
        self.init(.sRGB, red: color.red, green: color.green, blue: color.blue)
    }
}
#endif
