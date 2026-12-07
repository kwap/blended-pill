import Foundation
import Settings

/// The coordinator's status in plain language, for the status menu and the
/// Settings window.
///
/// A pure mapping from ``CoordinatorStatus`` and the user's
/// ``Preferences`` to text, so `swift test` covers every sentence the UI
/// shows. The English text lives in this module's String Catalog. Build it
/// where it is shown, for example in a SwiftUI body: both inputs are
/// observable, so the text follows them.
///
/// The texts never name the app, so a rename stays a one-file change
/// (`Config/Identity.xcconfig`).
public struct StatusText: Sendable, Equatable {
    /// One entry per display, in the order of ``CoordinatorStatus/displays``.
    public var displays: [DisplayText]
    /// The problem with the record of replaced wallpapers, if any.
    public var ledgerProblem: StatusProblem?
    /// Why the menu bar text may be hard to read, when it is.
    ///
    /// Present when ``CoordinatorStatus/showsLegibilityHint`` is true.
    public var legibilityHint: LocalizedStringResource?
    /// That Reduce Transparency or Increase Contrast may keep the bar from
    /// looking black, when one of them is on.
    ///
    /// Present when ``CoordinatorStatus/showsAccessibilityHint`` is true.
    /// A note, not a problem: it does not count for ``needsAttention``,
    /// because people may need these settings.
    public var accessibilityHint: LocalizedStringResource?

    /// Explains a status.
    ///
    /// - Parameters:
    ///   - status: The coordinator's status.
    ///   - preferences: The user's preferences, for the chosen files.
    ///   - chosenWallpaper: Where the file chosen for a display is now, by
    ///     display identifier, for example
    ///     `PreferencesModel.chosenWallpaper(forDisplay:)`. Only its name is
    ///     shown. Return `nil` when unknown.
    public init(
        status: CoordinatorStatus,
        preferences: Preferences,
        chosenWallpaper: (String) -> URL? = { _ in nil }
    ) {
        let names = DisplayText.names(of: status.displays)
        displays = status.displays.enumerated().map { index, display in
            DisplayText(
                display,
                number: index + 1,
                name: names[index],
                hasChosenFile: preferences.wallpaperBookmarks[display.displayID] != nil,
                chosenFile: chosenWallpaper(display.displayID)
            )
        }
        ledgerProblem = status.ledgerIssue.map(StatusProblem.init)
        legibilityHint =
            status.showsLegibilityHint
            ? LocalizedStringResource(
                """
                The menu bar text is dark, which is hard to read on black. macOS picks the text color from \
                the wallpaper, and the black bar is not baked into the wallpaper of a display marked \
                “overlay only”. Choose a darker wallpaper or a dark style in System Settings › Wallpaper, \
                or one of your own image files shown with Fill Screen.
                """,
                bundle: #bundle,
                comment: "Legibility hint, shown when the menu bar text turned dark over the black bar."
            )
            : nil
        accessibilityHint =
            status.showsAccessibilityHint
            ? LocalizedStringResource(
                """
                Reduce Transparency or Increase Contrast is on in System Settings › Accessibility › Display. \
                macOS may draw the menu bar differently with these settings, so it may not look fully black. \
                This has not been checked yet. If the bar does not look black, turning them off may help.
                """,
                bundle: #bundle,
                comment: "Hint, shown while Reduce Transparency or Increase Contrast is on and the effect is active."
            )
            : nil
    }

    /// Whether something needs the user: a ledger problem, a failed
    /// restore, a failure, a file to choose, or dark menu bar text.
    public var needsAttention: Bool {
        ledgerProblem != nil || legibilityHint != nil || displays.contains(where: \.needsAttention)
    }
}

/// A problem to show, with the system's own words when there are any.
public struct StatusProblem: Sendable, Equatable {
    /// What happened and what it means, in plain language.
    public var message: LocalizedStringResource
    /// The system's description of the error, as it gave it (not
    /// translated). `nil` when there is none.
    public var detail: String?
    /// A file the user may want to see in Finder, if any.
    public var file: URL?

    /// Creates a problem.
    ///
    /// - Parameters:
    ///   - message: What happened, in plain language.
    ///   - detail: The system's description of the error, if any.
    ///   - file: A file to show in Finder, if any.
    public init(message: LocalizedStringResource, detail: String? = nil, file: URL? = nil) {
        self.message = message
        self.detail = detail
        self.file = file
    }
}

extension StatusProblem {
    /// The problem for a ledger issue.
    ///
    /// - Parameter issue: The issue.
    init(_ issue: LedgerIssue) {
        switch issue {
        case .setAside(let movedTo):
            self.init(
                message: LocalizedStringResource(
                    """
                    The record of replaced wallpapers was damaged, so it was moved aside and a new one started. \
                    Wallpapers replaced before, for example on Spaces you have not visited since, are not put \
                    back on their own. If a Space keeps a wallpaper with a black bar after you turn the black \
                    menu bar off, choose its wallpaper again in System Settings › Wallpaper.
                    """,
                    bundle: #bundle,
                    comment: "The ledger of replaced wallpapers was damaged and set aside."
                ),
                file: movedTo
            )
        case .unavailable(let reason):
            self.init(
                message: LocalizedStringResource(
                    """
                    The record of replaced wallpapers cannot be read, or comes from a newer version of the \
                    app. It is kept as it is, and no wallpaper is replaced while this lasts: only the black \
                    overlay covers the menu bar.
                    """,
                    bundle: #bundle,
                    comment: "The ledger of replaced wallpapers cannot be used in this run."
                ),
                detail: reason
            )
        }
    }
}
