#if canImport(CoreGraphics)
import CoreGraphics

/// Spacing scale, in points.
public enum Spacing {
    public static let tight: CGFloat = 4
    public static let small: CGFloat = 8
    public static let compact: CGFloat = 12
    public static let medium: CGFloat = 16
    public static let large: CGFloat = 24
}

public enum CornerRadius {
    public static let control: CGFloat = 12
    public static let card: CGFloat = 18
}

public enum Layout {
    /// Smallest comfortable touch target.
    public static let minimumTarget: CGFloat = 44
    /// Forms and text do not grow wider than this.
    public static let readableWidth: CGFloat = 560
    /// From this width on, screens use more than one column.
    public static let wideWidth: CGFloat = 860
}
#endif
