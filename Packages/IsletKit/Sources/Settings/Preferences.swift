import Foundation

/// Which displays get the black menu bar.
public enum DisplayScope: String, Sendable, CaseIterable {
    /// Only displays with a camera housing. The default.
    case cameraHousingOnly
    /// Every display, with or without a camera housing.
    case allDisplays
}

/// A snapshot of the user's preferences.
///
/// The numeric values are always in range: setting a value outside its range
/// clamps it, and a value that is not a finite number becomes the default.
/// ``PreferencesModel`` owns the persisted copy; pass this value to code off
/// the main actor.
public struct Preferences: Sendable, Equatable {
    /// The allowed corner fillet radius, in points. 0 turns the fillets off.
    public static let cornerRadiusRange: ClosedRange<Double> = 0...64
    /// The allowed safety margin below the strip, in device pixels.
    public static let safetyMarginRange: ClosedRange<Int> = 0...2
    /// The default corner fillet radius, in points.
    public static let defaultCornerRadius = 28.0

    /// Whether the effect is on, `false` by default.
    ///
    /// Off until the user turns it on, in the first-run window or the menu,
    /// so a new install changes no wallpaper before the user has read what
    /// the app does (ADR 0009).
    public var isEnabled: Bool
    /// Which displays get the effect, ``DisplayScope/cameraHousingOnly`` by default.
    public var displayScope: DisplayScope
    /// The radius of the concave corner fillets below the strip, in points.
    ///
    /// Defaults to 28, which covers every partly transparent corner pixel of
    /// maximized windows on macOS 27 (ADR 0001). Clamped to
    /// ``cornerRadiusRange``.
    public var cornerRadius: Double {
        didSet { cornerRadius = Self.clampedCornerRadius(cornerRadius) }
    }
    /// Extra black rows below the menu bar, in device pixels.
    ///
    /// Defaults to 0. Clamped to ``safetyMarginRange``.
    public var safetyMargin: Int {
        didSet { safetyMargin = Self.clampedSafetyMargin(safetyMargin) }
    }
    /// Whether the user has finished the first-run introduction, `false` by default.
    public var hasCompletedFirstRun: Bool
    /// Security-scoped bookmarks to the wallpaper file the user chose, by
    /// display.
    ///
    /// The key is a stable display identifier chosen by the caller, such as
    /// the display's UUID string. Use ``PreferencesModel/setWallpaper(_:forDisplay:)``
    /// to add one; set an entry to `nil` to forget a choice.
    public var wallpaperBookmarks: [String: Data]

    /// Creates preferences, clamping out-of-range values.
    ///
    /// Every parameter defaults to the value used on first launch.
    ///
    /// - Parameters:
    ///   - isEnabled: Whether the effect is on.
    ///   - displayScope: Which displays get the effect.
    ///   - cornerRadius: The corner fillet radius in points.
    ///   - safetyMargin: Extra black rows below the menu bar, in pixels.
    ///   - hasCompletedFirstRun: Whether the first-run introduction is done.
    ///   - wallpaperBookmarks: The chosen wallpaper bookmarks by display.
    public init(
        isEnabled: Bool = false,
        displayScope: DisplayScope = .cameraHousingOnly,
        cornerRadius: Double = Self.defaultCornerRadius,
        safetyMargin: Int = 0,
        hasCompletedFirstRun: Bool = false,
        wallpaperBookmarks: [String: Data] = [:]
    ) {
        self.isEnabled = isEnabled
        self.displayScope = displayScope
        self.cornerRadius = Self.clampedCornerRadius(cornerRadius)
        self.safetyMargin = Self.clampedSafetyMargin(safetyMargin)
        self.hasCompletedFirstRun = hasCompletedFirstRun
        self.wallpaperBookmarks = wallpaperBookmarks
    }

    static func clampedCornerRadius(_ radius: Double) -> Double {
        guard radius.isFinite else {
            return defaultCornerRadius
        }
        return min(max(radius, cornerRadiusRange.lowerBound), cornerRadiusRange.upperBound)
    }

    static func clampedSafetyMargin(_ margin: Int) -> Int {
        min(max(margin, safetyMarginRange.lowerBound), safetyMarginRange.upperBound)
    }
}

/// The keys under which ``PreferencesModel`` stores each preference.
enum PreferenceKey {
    static let isEnabled = "isEnabled"
    static let displayScope = "displayScope"
    static let cornerRadius = "cornerRadius"
    static let safetyMargin = "safetyMargin"
    static let hasCompletedFirstRun = "hasCompletedFirstRun"
    static let wallpaperBookmarks = "wallpaperBookmarks"

    static let all = [
        isEnabled, displayScope, cornerRadius, safetyMargin, hasCompletedFirstRun, wallpaperBookmarks,
    ]
}

extension Preferences {
    /// Reads preferences from a store.
    ///
    /// Missing or unreadable values get their defaults, and out-of-range
    /// values are clamped.
    init(loadingFrom store: any KeyValueStore) {
        let defaults = Preferences()
        self.init(
            isEnabled: store.object(forKey: PreferenceKey.isEnabled) as? Bool ?? defaults.isEnabled,
            displayScope: (store.object(forKey: PreferenceKey.displayScope) as? String)
                .flatMap(DisplayScope.init(rawValue:)) ?? defaults.displayScope,
            cornerRadius: store.object(forKey: PreferenceKey.cornerRadius) as? Double ?? defaults.cornerRadius,
            safetyMargin: store.object(forKey: PreferenceKey.safetyMargin) as? Int ?? defaults.safetyMargin,
            hasCompletedFirstRun: store.object(forKey: PreferenceKey.hasCompletedFirstRun) as? Bool
                ?? defaults.hasCompletedFirstRun,
            wallpaperBookmarks: store.object(forKey: PreferenceKey.wallpaperBookmarks) as? [String: Data]
                ?? defaults.wallpaperBookmarks
        )
    }

    /// Writes the values that differ from `old`.
    ///
    /// Untouched preferences stay unset in the store, so they follow the
    /// defaults of whichever version of the app runs.
    func save(changedFrom old: Preferences, to store: any KeyValueStore) {
        if isEnabled != old.isEnabled {
            store.set(isEnabled, forKey: PreferenceKey.isEnabled)
        }
        if displayScope != old.displayScope {
            store.set(displayScope.rawValue, forKey: PreferenceKey.displayScope)
        }
        if cornerRadius != old.cornerRadius {
            store.set(cornerRadius, forKey: PreferenceKey.cornerRadius)
        }
        if safetyMargin != old.safetyMargin {
            store.set(safetyMargin, forKey: PreferenceKey.safetyMargin)
        }
        if hasCompletedFirstRun != old.hasCompletedFirstRun {
            store.set(hasCompletedFirstRun, forKey: PreferenceKey.hasCompletedFirstRun)
        }
        if wallpaperBookmarks != old.wallpaperBookmarks {
            store.set(wallpaperBookmarks, forKey: PreferenceKey.wallpaperBookmarks)
        }
    }
}
