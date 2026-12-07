import AppKit

/// What the app does on every display, for the UI.
///
/// ``BlackoutCoordinator/status`` holds the current value. It changes after
/// each pass over the displays and when the menu bar text color is reported.
public struct CoordinatorStatus: Sendable, Equatable {
    /// One entry per screen, in `NSScreen.screens` order (primary first).
    public var displays: [DisplayStatus]
    /// A problem with the record of replaced wallpapers, if any.
    public var ledgerIssue: LedgerIssue?
    /// The menu bar text color the app last reported, if known.
    ///
    /// See ``BlackoutCoordinator/menuBarTextDidChange(_:)``.
    public var menuBarText: MenuBarText?
    /// Reduce Transparency and Increase Contrast, as the system last
    /// reported them.
    public var accessibilityDisplayOptions: AccessibilityDisplayOptions

    /// Creates a status.
    ///
    /// - Parameters:
    ///   - displays: One entry per screen.
    ///   - ledgerIssue: A problem with the ledger, if any.
    ///   - menuBarText: The reported menu bar text color, if known.
    ///   - accessibilityDisplayOptions: The accessibility display options.
    public init(
        displays: [DisplayStatus] = [],
        ledgerIssue: LedgerIssue? = nil,
        menuBarText: MenuBarText? = nil,
        accessibilityDisplayOptions: AccessibilityDisplayOptions = AccessibilityDisplayOptions()
    ) {
        self.displays = displays
        self.ledgerIssue = ledgerIssue
        self.menuBarText = menuBarText
        self.accessibilityDisplayOptions = accessibilityDisplayOptions
    }

    /// Whether to say that the bar may not look black: Reduce
    /// Transparency or Increase Contrast is on, and at least one display
    /// gets the effect.
    ///
    /// Both change how macOS draws the menu bar. Whether the bar still
    /// looks black with them has not been checked on a real screen.
    public var showsAccessibilityHint: Bool {
        accessibilityDisplayOptions.isAnyOn
            && displays.contains { display in
                if case .inactive = display.state {
                    return false
                }
                return true
            }
    }

    /// Whether to show the legibility hint: the menu bar text is dark, and
    /// at least one display gets the overlay without a baked wallpaper.
    ///
    /// Over a bright wallpaper that the app cannot bake, macOS picks dark
    /// text, which is hard to read on the black bar (ADR 0001). The hint
    /// should suggest a darker wallpaper or style, or choosing the file.
    public var showsLegibilityHint: Bool {
        menuBarText == .dark
            && displays.contains { display in
                if case .overlayOnly = display.state {
                    return true
                }
                return false
            }
    }
}

/// What the app does on one display.
public struct DisplayStatus: Sendable, Equatable {
    /// The display's stable identifier.
    ///
    /// Use it as the `forDisplay` key of `PreferencesModel.setWallpaper(_:forDisplay:)`
    /// when the user chooses the wallpaper file for this display.
    public var displayID: String
    /// The display's name for people, for example "Built-in Display".
    ///
    /// Empty when the system reports none.
    public var name: String
    /// Whether the display has a camera housing.
    public var hasCameraHousing: Bool
    /// What the app does there now.
    public var state: DisplayState
    /// Why putting the original wallpaper back failed in the last pass.
    ///
    /// `nil` when it did not fail. After a failure the baked wallpaper
    /// stays on screen.
    public var restoreError: String?

    /// Creates a display status.
    ///
    /// - Parameters:
    ///   - displayID: The display's stable identifier.
    ///   - name: The display's localized name, empty when unknown.
    ///   - hasCameraHousing: Whether the display has a camera housing.
    ///   - state: What the app does there.
    ///   - restoreError: Why restoring failed, if it did.
    public init(
        displayID: String,
        name: String = "",
        hasCameraHousing: Bool,
        state: DisplayState,
        restoreError: String? = nil
    ) {
        self.displayID = displayID
        self.name = name
        self.hasCameraHousing = hasCameraHousing
        self.state = state
        self.restoreError = restoreError
    }
}

/// The effect on one display.
public enum DisplayState: Sendable, Equatable {
    /// No overlay and no baked wallpaper.
    case inactive(InactiveReason)
    /// The overlay is shown, and the wallpaper is being checked or baked.
    case baking
    /// The overlay is shown and the wallpaper has the black bar baked in:
    /// the full effect, with light menu bar text.
    case baked
    /// The overlay is shown, but the wallpaper is not baked.
    case overlayOnly(OverlayOnlyReason)
}

/// Why a display gets no effect.
public enum InactiveReason: Sendable, Equatable {
    /// The effect is turned off.
    case effectDisabled
    /// The display has no camera housing, and the effect is set to displays
    /// with one.
    case notSelected
    /// The display shows no menu bar: the displays share Spaces and it is
    /// not the primary one.
    case noMenuBar
    /// Another screen reports the same display identifier, so the app
    /// cannot address this one on its own.
    case duplicateDisplayID
}

/// Why a display gets the overlay without a baked wallpaper.
public enum OverlayOnlyReason: Sendable, Equatable {
    /// An Apple wallpaper, a solid color, or another choice that is not a
    /// plain file. The app cannot read or restore these exactly.
    case systemWallpaper
    /// A video wallpaper.
    case video
    /// The app may not read the wallpaper file. Ask the user to choose this
    /// file for the display, which grants access.
    case needsFileAccess(URL)
    /// A file the app cannot bake: not a JPEG, PNG or HEIC image, or one
    /// that does not decode. A bake that failed this way is tried again
    /// only once the file's size or modification date changes.
    case unsupportedFile(URL)
    /// The wallpaper is not shown with "Fill Screen", the only placement the
    /// baked strip is drawn for.
    case notFillScreen
    /// The record of replaced wallpapers cannot be used in this run, so no
    /// wallpaper is replaced. See ``CoordinatorStatus/ledgerIssue``.
    case ledgerUnavailable
    /// The display shows a baked wallpaper whose original is not recorded,
    /// so the app can neither update nor restore it. The user can choose
    /// the original again in System Settings.
    case unknownOriginal(URL)
    /// Baking or setting the wallpaper failed. The text says why. It is
    /// tried again after waking, a change of the displays, a settings
    /// change or ``BlackoutCoordinator/refresh()``, not on a Space change.
    case failed(String)
}

/// A problem with the ledger, the record of replaced wallpapers.
public enum LedgerIssue: Sendable, Equatable {
    /// The ledger was damaged and moved to `movedTo`, and a new one started.
    /// Baked wallpapers it recorded, for example on Spaces not visited
    /// since, are no longer restored automatically.
    case setAside(movedTo: URL)
    /// The ledger cannot be read, or comes from a newer version of the app.
    /// It is kept, and no wallpaper is replaced in this run.
    case unavailable(reason: String)
}

/// The color macOS chose for the menu bar text.
///
/// The system picks it from the wallpaper behind the menu bar, not from the
/// overlay (ADR 0001). The app reads it from its status item and reports it
/// with ``BlackoutCoordinator/menuBarTextDidChange(_:)``.
public enum MenuBarText: Sendable, Equatable {
    /// Light text: legible on the black bar.
    case light
    /// Dark text: hard to read on the black bar.
    case dark

    /// Reads the text color from the effective appearance of a status item's
    /// button (`NSStatusItem.button?.effectiveAppearance`).
    ///
    /// A vibrant dark appearance means light text, a vibrant light one dark
    /// text. This matched the drawn text in every spike run (ADR 0001,
    /// evidence 3).
    ///
    /// The initializer fails for an appearance that is neither light nor
    /// dark.
    ///
    /// - Parameter appearance: The button's effective appearance.
    public init?(statusItemAppearance appearance: NSAppearance) {
        switch appearance.bestMatch(from: [.vibrantDark, .vibrantLight, .darkAqua, .aqua]) {
        case .vibrantDark?, .darkAqua?:
            self = .light
        case .vibrantLight?, .aqua?:
            self = .dark
        default:
            return nil
        }
    }
}
