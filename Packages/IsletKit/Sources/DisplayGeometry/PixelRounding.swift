// DisplayGeometry: which screens have a camera housing, and the menu bar
// strip rectangle of each screen in points and pixels. Pure value logic;
// AppKit's NSScreen stays behind a protocol so the rules are unit-testable.

/// Converts lengths in points to whole device pixels.
///
/// A black strip must cover every pixel row the menu bar touches, so partial
/// rows round up. Products within ``tolerance`` of a whole number snap to it,
/// because scale factors such as 2.2 are not exact in binary floating point.
public enum PixelRounding {
    /// How far above a whole number a product may be and still count as that
    /// whole number, in pixels.
    public static let tolerance = 0.001

    /// Returns the number of whole pixel rows needed to cover a length.
    ///
    /// - Parameters:
    ///   - points: The length in points, for example the menu bar height.
    ///   - scale: The screen's backing scale factor, for example 2.0.
    /// - Returns: The covering pixel count, or 0 when either input is not a
    ///   positive finite number or the product does not fit a 32-bit integer.
    public static func pixelsCovering(points: Double, scale: Double) -> Int {
        guard points.isFinite, scale.isFinite, points > 0, scale > 0 else {
            return 0
        }
        let exact = points * scale
        guard exact < Double(Int32.max) else {
            return 0
        }
        let nearest = exact.rounded()
        if abs(exact - nearest) <= tolerance {
            return Int(nearest)
        }
        return Int(exact.rounded(.up))
    }
}
