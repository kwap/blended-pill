/// Reads the current screens.
///
/// The live implementation is ``SystemDisplays``; tests pass a fake that
/// returns a fixed ``DisplaySnapshot``.
@MainActor
public protocol DisplayProviding {
    /// Returns the screens and menu bar state as they are now.
    func snapshot() -> DisplaySnapshot
}

/// The attached screens and the menu bar state at one moment.
///
/// It decides the menu bar height of each screen and builds the
/// ``BlackoutShape`` to paint there. Which screens get a shape (only those
/// with a camera housing, or all) is the caller's policy.
public struct DisplaySnapshot: Sendable, Equatable {
    /// The screens in `NSScreen.screens` order, primary first.
    ///
    /// The primary screen is the one at the origin of the global coordinates.
    public var screens: [ScreenMetrics]
    /// Whether every screen has its own menu bar.
    ///
    /// Mirrors `NSScreen.screensHaveSeparateSpaces`. When false, only the
    /// primary screen has a menu bar.
    public var screensHaveSeparateSpaces: Bool
    /// The menu bar height the system reports for the app, or nil when unknown.
    ///
    /// Mirrors `NSMenu.menuBarHeight` of the main menu: one value for all
    /// screens, used only while a screen's menu bar is hidden.
    public var reportedMenuBarHeight: Double?

    /// Creates a snapshot from reported values.
    ///
    /// - Parameters:
    ///   - screens: The screens, primary first.
    ///   - screensHaveSeparateSpaces: Whether every screen has a menu bar.
    ///   - reportedMenuBarHeight: The app's main menu height, if known.
    public init(
        screens: [ScreenMetrics],
        screensHaveSeparateSpaces: Bool = true,
        reportedMenuBarHeight: Double? = nil
    ) {
        self.screens = screens
        self.screensHaveSeparateSpaces = screensHaveSeparateSpaces
        self.reportedMenuBarHeight = reportedMenuBarHeight
    }

    /// Returns the height of the menu bar on a screen, in points.
    ///
    /// The height comes from the menu bar, never from the camera housing
    /// alone, because the menu bar can be taller than the housing (45 pt
    /// against 40 pt on the target Mac). The rules, in order:
    ///
    /// 1. A screen without a menu bar (not primary, while screens share
    ///    Spaces) gets 0.
    /// 2. When the space AppKit reserves above the visible frame is taller
    ///    than the housing, the menu bar is shown and that space is its
    ///    height. This is the per-screen value, so external displays get
    ///    their own height.
    /// 3. Otherwise the menu bar is hidden ("Automatically hide and show the
    ///    menu bar"): the reserved space is 0 or only the housing. The
    ///    reported menu bar height is used, at least the housing height. The
    ///    housing alone is the last resort, when nothing reports a menu bar.
    ///    The reported height is one value for the app, so on an external
    ///    display it may be another screen's height. Neither case has been
    ///    measured with auto-hide yet (ADR 0001, open points).
    ///
    /// - Parameter screen: One of ``screens``.
    /// - Returns: The menu bar height in points, or 0 when the screen shows
    ///   no menu bar.
    public func menuBarHeight(of screen: ScreenMetrics) -> Double {
        guard screensHaveSeparateSpaces || screen == screens.first else {
            return 0
        }
        let reserved = Self.positive(Double(screen.frame.maxY - screen.visibleFrame.maxY))
        let housing = screen.cameraHousingHeight
        if reserved > housing + Self.tolerance {
            return reserved
        }
        return max(Self.positive(reportedMenuBarHeight), housing, reserved)
    }

    /// Returns the black strip and corner fillets for a screen.
    ///
    /// - Parameters:
    ///   - screen: One of ``screens``.
    ///   - filletRadius: The corner fillet radius in points; 0 for none.
    /// - Returns: The shape, or nil when the screen shows no menu bar.
    public func blackoutShape(
        for screen: ScreenMetrics,
        filletRadius: Double = BlackoutShape.defaultFilletRadius
    ) -> BlackoutShape? {
        let height = menuBarHeight(of: screen)
        guard height > 0 else {
            return nil
        }
        return BlackoutShape(
            screenFrame: screen.frame,
            backingScaleFactor: screen.backingScaleFactor,
            stripHeight: height,
            filletRadius: filletRadius
        )
    }

    /// The margin, in points, by which a shown menu bar exceeds the housing.
    ///
    /// It absorbs floating-point noise only.
    private static let tolerance = 0.01

    /// Returns the value when it is a positive finite number, else 0.
    private static func positive(_ value: Double?) -> Double {
        guard let value, value.isFinite, value > 0 else {
            return 0
        }
        return value
    }
}
