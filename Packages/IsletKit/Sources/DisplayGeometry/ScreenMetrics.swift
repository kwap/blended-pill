import CoreGraphics

/// What the system reports for one screen, as a plain value.
///
/// ``SystemDisplays`` fills it from `NSScreen`; tests build it directly. All
/// rects are in AppKit's global coordinates: points, origin at the bottom
/// left of the primary screen, y up.
public struct ScreenMetrics: Sendable, Equatable {
    /// The stable identifier of the display.
    public var id: DisplayID
    /// The whole screen (`NSScreen.frame`).
    public var frame: CGRect
    /// The screen minus the menu bar and the Dock (`NSScreen.visibleFrame`).
    public var visibleFrame: CGRect
    /// Pixels per point (`NSScreen.backingScaleFactor`), for example 2.
    public var backingScaleFactor: Double
    /// The height of the camera housing at the top (`NSScreen.safeAreaInsets.top`).
    ///
    /// This is the housing, not the menu bar: on the target Mac it is 40 pt
    /// while the menu bar is 45 pt.
    public var safeAreaTop: Double
    /// The usable area left of the camera housing (`NSScreen.auxiliaryTopLeftArea`).
    public var auxiliaryTopLeftArea: CGRect?
    /// The usable area right of the camera housing (`NSScreen.auxiliaryTopRightArea`).
    public var auxiliaryTopRightArea: CGRect?
    /// The display's name for people (`NSScreen.localizedName`).
    ///
    /// For example "Built-in Display". Empty when unknown.
    public var name: String

    /// Creates screen metrics from reported values.
    ///
    /// - Parameters:
    ///   - id: The stable identifier of the display.
    ///   - frame: The whole screen in global points.
    ///   - visibleFrame: The screen minus the menu bar and the Dock.
    ///   - backingScaleFactor: Pixels per point.
    ///   - safeAreaTop: The camera housing height in points, 0 when there is none.
    ///   - auxiliaryTopLeftArea: The area left of the housing, if any.
    ///   - auxiliaryTopRightArea: The area right of the housing, if any.
    ///   - name: The display's localized name, empty when unknown.
    public init(
        id: DisplayID,
        frame: CGRect,
        visibleFrame: CGRect,
        backingScaleFactor: Double,
        safeAreaTop: Double = 0,
        auxiliaryTopLeftArea: CGRect? = nil,
        auxiliaryTopRightArea: CGRect? = nil,
        name: String = ""
    ) {
        self.id = id
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.backingScaleFactor = backingScaleFactor
        self.safeAreaTop = safeAreaTop
        self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = auxiliaryTopRightArea
        self.name = name
    }

    /// Whether the screen has a camera housing (notch or Dynamic Island).
    ///
    /// True when the top safe area inset is positive or an auxiliary top
    /// area exists, the two signs AppKit gives for a housing.
    public var hasCameraHousing: Bool {
        cameraHousingHeight > 0
    }

    /// The housing height in points, 0 when there is none.
    var cameraHousingHeight: Double {
        let auxiliaryHeights = [auxiliaryTopLeftArea, auxiliaryTopRightArea]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .map { Double($0.height) }
        return ([safeAreaTop] + auxiliaryHeights)
            .filter { $0.isFinite && $0 > 0 }
            .max() ?? 0
    }
}
