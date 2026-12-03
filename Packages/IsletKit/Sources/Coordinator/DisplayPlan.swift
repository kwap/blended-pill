import DisplayGeometry
import Settings
import WallpaperProcessing

/// What one pass wants on each screen, before any wallpaper is read.
///
/// Pure rules over a ``DisplaySnapshot`` and the ``Preferences``:
///
/// - A screen gets the effect when it is on, the screen qualifies (it has a
///   camera housing, or the scope is all displays), it shows a menu bar,
///   and no earlier screen has the same display ID.
/// - Its overlay shape and its bake parameters come from the same values,
///   so the overlay and the baked wallpaper agree: the strip ends at the
///   menu bar bottom plus the safety margin, and the fillets start there.
struct DisplayPlan: Equatable {
    /// One screen and what to do there.
    struct Target: Equatable {
        /// The screen.
        let screen: ScreenMetrics
        /// The effect for it.
        let assignment: Assignment
    }

    /// The effect for one screen.
    enum Assignment: Equatable {
        /// No overlay, no bake.
        case inactive(InactiveReason)
        /// The overlay shape, and the parameters to bake its wallpaper with.
        case active(shape: BlackoutShape, bake: BakeParameters)
    }

    /// Every screen of the snapshot, in its order.
    let targets: [Target]

    /// Plans every screen.
    ///
    /// - Parameters:
    ///   - snapshot: The screens now.
    ///   - preferences: The user's preferences.
    init(snapshot: DisplaySnapshot, preferences: Preferences) {
        var seen: Set<DisplayID> = []
        targets = snapshot.screens.map { screen in
            let assignment: Assignment
            if !seen.insert(screen.id).inserted {
                assignment = .inactive(.duplicateDisplayID)
            } else if !preferences.isEnabled {
                assignment = .inactive(.effectDisabled)
            } else if preferences.displayScope == .cameraHousingOnly && !screen.hasCameraHousing {
                assignment = .inactive(.notSelected)
            } else {
                let height = snapshot.menuBarHeight(of: screen)
                if height > 0 {
                    let shape = Self.shape(for: screen, menuBarHeight: height, preferences: preferences)
                    let bake = Self.bakeParameters(
                        for: screen, menuBarHeight: height, shape: shape, preferences: preferences)
                    assignment = .active(shape: shape, bake: bake)
                } else {
                    assignment = .inactive(.noMenuBar)
                }
            }
            return Target(screen: screen, assignment: assignment)
        }
    }

    /// The overlay shape of every active screen, by display.
    ///
    /// Display IDs are unique here: a repeated one is inactive.
    var overlayShapes: [DisplayID: BlackoutShape] {
        var shapes: [DisplayID: BlackoutShape] = [:]
        for target in targets {
            if case .active(let shape, _) = target.assignment {
                shapes[target.screen.id] = shape
            }
        }
        return shapes
    }

    /// The overlay shape: the strip down to the menu bar bottom plus the
    /// safety margin, and the fillets below it.
    ///
    /// - Parameters:
    ///   - screen: The screen.
    ///   - menuBarHeight: Its menu bar height in points, greater than 0.
    ///   - preferences: The corner radius and safety margin.
    /// - Returns: The shape, clamped to the screen.
    static func shape(for screen: ScreenMetrics, menuBarHeight: Double, preferences: Preferences) -> BlackoutShape {
        let scale = screen.backingScaleFactor
        let margin = scale.isFinite && scale > 0 ? Double(preferences.safetyMargin) / scale : 0
        return BlackoutShape(
            screenFrame: screen.frame,
            backingScaleFactor: scale,
            stripHeight: menuBarHeight + margin,
            filletRadius: preferences.cornerRadius
        )
    }

    /// The bake parameters for the screen, in its pixels.
    ///
    /// The strip covers every pixel row the menu bar touches, the margin is
    /// added below it, and the fillet radius is the shape's (which may be
    /// clamped to fit the screen), so the baked black matches the overlay.
    ///
    /// - Parameters:
    ///   - screen: The screen.
    ///   - menuBarHeight: Its menu bar height in points.
    ///   - shape: Its overlay shape, from ``shape(for:menuBarHeight:preferences:)``.
    ///   - preferences: The safety margin.
    /// - Returns: The parameters. The baker rejects values that do not fit.
    static func bakeParameters(
        for screen: ScreenMetrics,
        menuBarHeight: Double,
        shape: BlackoutShape,
        preferences: Preferences
    ) -> BakeParameters {
        let scale = screen.backingScaleFactor
        return BakeParameters(
            screenWidth: pixels(Double(screen.frame.width), scale: scale),
            screenHeight: pixels(Double(screen.frame.height), scale: scale),
            stripHeight: PixelRounding.pixelsCovering(points: menuBarHeight, scale: scale),
            filletRadius: pixels(shape.filletRadius, scale: scale),
            safetyMargin: preferences.safetyMargin
        )
    }

    /// A length in points as the nearest whole pixel count, 0 when it is
    /// not a positive finite number that fits.
    private static func pixels(_ points: Double, scale: Double) -> Int {
        let value = (points * scale).rounded()
        guard value.isFinite, value > 0, value < Double(Int32.max) else {
            return 0
        }
        return Int(value)
    }
}
