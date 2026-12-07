import Foundation

// The sentences for each display state. Long switches of sentences, one
// case per reason, read best, so the function length limit is lifted for
// them.

extension DisplayText {
    /// The text for a state.
    struct StateText {
        /// The state in a few words.
        var summary: LocalizedStringResource
        /// What happens and why, and what the user can do.
        var explanation: LocalizedStringResource
        /// The level, for an icon.
        var level: Level
        /// The system's description of a failure, if any.
        var failure: String?
        /// The file the user should choose, if any.
        var requestedFile: URL?
    }

    /// The text for a display state.
    ///
    /// - Parameter state: The state.
    /// - Returns: Its summary, explanation and level.
    static func describe(_ state: DisplayState) -> StateText {
        switch state {
        case .baked:
            StateText(
                summary: LocalizedStringResource(
                    "On", bundle: #bundle, comment: "Display state: the full effect, black bar baked in."),
                explanation: LocalizedStringResource(
                    """
                    The black bar is baked into a copy of your wallpaper, so the menu bar is black and its \
                    text light. Turning the black menu bar off or quitting puts your original wallpaper back on \
                    the Space this display shows. Other Spaces get it back when you next visit them while the \
                    app runs with the black menu bar off.
                    """,
                    bundle: #bundle,
                    comment: "Explains the full effect on a display."
                ),
                level: .full
            )
        case .baking:
            StateText(
                summary: LocalizedStringResource(
                    "On, preparing the wallpaper",
                    bundle: #bundle,
                    comment: "Display state: the overlay shows while the wallpaper is baked."
                ),
                explanation: LocalizedStringResource(
                    """
                    A black overlay covers the menu bar while the black bar is baked into a copy of your \
                    wallpaper.
                    """,
                    bundle: #bundle,
                    comment: "Explains that a wallpaper is being baked."
                ),
                level: .working
            )
        case .overlayOnly(let reason):
            describe(reason)
        case .inactive(let reason):
            describe(reason)
        }
    }

    private static var overlayOnly: LocalizedStringResource {
        LocalizedStringResource(
            "On, overlay only",
            bundle: #bundle,
            comment: "Display state: a black overlay covers the menu bar, but the wallpaper is not baked."
        )
    }

    // swiftlint:disable:next function_body_length
    private static func describe(_ reason: OverlayOnlyReason) -> StateText {
        switch reason {
        case .systemWallpaper:
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    This display shows an Apple wallpaper, a color, or another wallpaper that is not an image \
                    file. It cannot be changed, so a black overlay covers the menu bar.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: the wallpaper is Apple's, a color, or not a file."
                ),
                level: .partial
            )
        case .video:
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    This display shows a video wallpaper. It cannot be changed, so a black overlay covers the \
                    menu bar.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: a video wallpaper."
                ),
                level: .partial
            )
        case .needsFileAccess(let file):
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    This display shows “\(file.lastPathComponent)”, which may not be read without your \
                    permission, so a black overlay covers the menu bar. Choose that file to allow it. If System \
                    Settings changes this display’s picture from a folder or album (Change picture), the baked \
                    copy of this one picture replaces that rotation, and turning the black menu bar off brings \
                    back only this picture: choose the folder or album again in System Settings › Wallpaper.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: the wallpaper file needs permission. The argument is its file name."
                ),
                level: .problem,
                requestedFile: file
            )
        case .unsupportedFile(let file):
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    “\(file.lastPathComponent)” is not a JPEG, PNG or HEIC image, or it is damaged, so the black \
                    bar cannot be baked into it. A black overlay covers the menu bar. It is tried again once the \
                    file changes.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: the wallpaper's format is not supported. The argument is its file name."
                ),
                level: .partial
            )
        case .notFillScreen:
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    The wallpaper is not shown with Fill Screen, the only placement the baked bar fits, so a \
                    black overlay covers the menu bar. To bake it, choose Fill Screen in System Settings › \
                    Wallpaper.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: the wallpaper placement is not Fill Screen."
                ),
                level: .partial
            )
        case .ledgerUnavailable:
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    The record of replaced wallpapers cannot be used, so no wallpaper is replaced for now. A \
                    black overlay covers the menu bar.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: the ledger of replaced wallpapers is unusable."
                ),
                level: .problem
            )
        case .unknownOriginal(let file):
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    This display shows “\(file.lastPathComponent)”, a copy baked earlier, but the record of its \
                    original is lost, so it can be neither updated nor put back. Choose your wallpaper again \
                    in System Settings › Wallpaper.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: a baked copy whose original is not recorded. The argument is its file name."
                ),
                level: .problem
            )
        case .failed(let message):
            StateText(
                summary: overlayOnly,
                explanation: LocalizedStringResource(
                    """
                    Baking or setting the wallpaper failed, so a black overlay covers the menu bar. It is tried \
                    again when you open the menu, after waking, or when a display or setting changes.
                    """,
                    bundle: #bundle,
                    comment: "Overlay only: baking or setting the wallpaper failed."
                ),
                level: .problem,
                failure: message
            )
        }
    }

    // swiftlint:disable:next function_body_length
    private static func describe(_ reason: InactiveReason) -> StateText {
        switch reason {
        case .effectDisabled:
            StateText(
                summary: LocalizedStringResource(
                    "Off", bundle: #bundle, comment: "Display state: the black menu bar is turned off."),
                explanation: LocalizedStringResource(
                    "The black menu bar is turned off.",
                    bundle: #bundle,
                    comment: "Explains a display while the effect is off."
                ),
                level: .off
            )
        case .notSelected:
            StateText(
                summary: LocalizedStringResource(
                    "Off, no camera housing",
                    bundle: #bundle,
                    comment: "Display state: the display has no camera housing and only those are included."
                ),
                explanation: LocalizedStringResource(
                    """
                    This display has no camera housing. To include it, apply the black menu bar to all \
                    displays in General.
                    """,
                    bundle: #bundle,
                    comment: "Explains a display left out because it has no camera housing."
                ),
                level: .off
            )
        case .noMenuBar:
            StateText(
                summary: LocalizedStringResource(
                    "Off, no menu bar",
                    bundle: #bundle,
                    comment: "Display state: the display shows no menu bar."
                ),
                explanation: LocalizedStringResource(
                    """
                    This display shows no menu bar, because the displays share Spaces. Turn on “Displays have \
                    separate Spaces” in System Settings › Desktop & Dock to give it one.
                    """,
                    bundle: #bundle,
                    comment: "Explains a display without a menu bar."
                ),
                level: .off
            )
        case .duplicateDisplayID:
            StateText(
                summary: LocalizedStringResource(
                    "Off, same ID as another display",
                    bundle: #bundle,
                    comment: "Display state: another display reports the same identifier."
                ),
                explanation: LocalizedStringResource(
                    """
                    Another display reports the same identifier, so the two cannot be told apart and this one \
                    is left alone.
                    """,
                    bundle: #bundle,
                    comment: "Explains a display that repeats another display's identifier."
                ),
                level: .off
            )
        }
    }
}
