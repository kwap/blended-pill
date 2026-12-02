import CoreGraphics
import DisplayGeometry

/// Fake screens. The built-in one uses the values the spike measured on the
/// target Mac (docs/spike/CHECKLIST.md, Q5).
extension ScreenMetrics {
    /// The built-in PROLED display: 1736 x 1133 pt at 2x, a 40 pt camera
    /// housing, and `reservedTop` points above the visible frame (45 while
    /// the menu bar is shown).
    static func builtIn(reservedTop: Double = 45) -> ScreenMetrics {
        ScreenMetrics(
            id: DisplayID(rawValue: "built-in"),
            frame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
            visibleFrame: CGRect(x: 0, y: 80, width: 1736, height: 1053 - reservedTop),
            backingScaleFactor: 2,
            safeAreaTop: 40,
            auxiliaryTopLeftArea: CGRect(x: 0, y: 1093, width: 838.5, height: 40),
            auxiliaryTopRightArea: CGRect(x: 897.5, y: 1093, width: 838.5, height: 40)
        )
    }

    /// A 2560 x 1440 pt external display at 1x, right of the built-in one,
    /// with `reservedTop` points above the visible frame (24 while its menu
    /// bar is shown).
    static func external(reservedTop: Double = 24) -> ScreenMetrics {
        ScreenMetrics(
            id: DisplayID(rawValue: "external"),
            frame: CGRect(x: 1736, y: -307, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 1736, y: -307, width: 2560, height: 1440 - reservedTop),
            backingScaleFactor: 1
        )
    }
}
