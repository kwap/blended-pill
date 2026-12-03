import Foundation

/// What the app does on one display, in plain language.
public struct DisplayText: Sendable, Equatable, Identifiable {
    /// How well the effect works on the display, for an icon.
    public enum Level: Sendable, Equatable {
        /// The full effect: black bar baked in, light text.
        case full
        /// The overlay shows while the wallpaper is baked.
        case working
        /// The overlay only, for a reason the user may accept.
        case partial
        /// No effect, as the settings ask.
        case off
        /// Something failed or needs the user.
        case problem
    }

    /// The display's position in the list, from 1.
    ///
    /// Unique even when two displays report the same identifier, so a list
    /// can key its rows by it.
    public var id: Int
    /// The display identifier, the key for
    /// `PreferencesModel.setWallpaper(_:forDisplay:)`.
    ///
    /// Two displays may report the same one
    /// (``InactiveReason/duplicateDisplayID``).
    public var displayID: String
    /// The display's name, or "Display 2" when the system gives none.
    ///
    /// Displays that share a name are numbered, for example
    /// "LG UltraFine (1)" and "LG UltraFine (2)".
    public var name: String
    /// The state in a few words, for example "On, overlay only".
    public var summary: LocalizedStringResource
    /// One line for the status menu: the name and the summary.
    public var menuTitle: LocalizedStringResource
    /// What happens on the display and why, and what the user can do.
    public var explanation: LocalizedStringResource
    /// The level, for an icon.
    public var level: Level
    /// The system's description of a failed bake or set, if one failed.
    public var failure: String?
    /// Why putting the original wallpaper back failed, if it did.
    public var restoreProblem: StatusProblem?
    /// The wallpaper file the app needs access to, when the user should
    /// choose it.
    ///
    /// An open panel can start in its folder.
    public var requestedFile: URL?
    /// Whether the user chose a wallpaper file for this display.
    public var hasChosenFile: Bool
    /// The chosen file's name, for example "Chosen file: Dunes.heic", or a
    /// note that it cannot be found. `nil` when no file was chosen.
    public var chosenFile: LocalizedStringResource?

    /// Whether this display needs the user: a failure, a failed restore,
    /// or a file to choose.
    public var needsAttention: Bool {
        level == .problem || restoreProblem != nil
    }

    /// Explains one display's status.
    ///
    /// - Parameters:
    ///   - status: The display's status.
    ///   - number: Its position in the list, from 1, its ``id``.
    ///   - name: The name to show, from ``names(of:)``.
    ///   - hasChosenFile: Whether the user chose a file for it.
    ///   - chosenFile: Where that file is now, if known.
    init(_ status: DisplayStatus, number: Int, name: String, hasChosenFile: Bool, chosenFile: URL?) {
        id = number
        displayID = status.displayID
        self.name = name
        let state = Self.describe(status.state)
        summary = state.summary
        explanation = state.explanation
        level = state.level
        failure = state.failure
        requestedFile = state.requestedFile
        menuTitle = LocalizedStringResource(
            "\(name): \(summary)",
            bundle: #bundle,
            comment: "Status menu line for one display: the display name, then its state in a few words."
        )
        restoreProblem = status.restoreError.map { error in
            StatusProblem(
                message: LocalizedStringResource(
                    """
                    Putting the original wallpaper back failed, so the copy with the black bar stays for now. \
                    It is tried again at the next change, for example when you open the menu, and at the next \
                    launch.
                    """,
                    bundle: #bundle,
                    comment: "A display's original wallpaper could not be restored."
                ),
                detail: error
            )
        }
        self.hasChosenFile = hasChosenFile
        if let chosenFile {
            self.chosenFile = LocalizedStringResource(
                "Chosen file: \(chosenFile.lastPathComponent)",
                bundle: #bundle,
                comment: "The wallpaper file the user chose for a display. The argument is the file name."
            )
        } else if hasChosenFile {
            self.chosenFile = LocalizedStringResource(
                "The chosen file cannot be found, for example because it was deleted or its disk is not connected.",
                bundle: #bundle,
                comment: "The wallpaper file the user chose for a display no longer resolves."
            )
        } else {
            self.chosenFile = nil
        }
    }

    /// The names to show for displays, one each, in their order.
    ///
    /// A display without a name gets its position ("Display 2"). Displays
    /// that share a name get their number among them, so the list tells
    /// them apart.
    ///
    /// - Parameter displays: The displays, in the order shown.
    /// - Returns: One name per display.
    static func names(of displays: [DisplayStatus]) -> [String] {
        let names = displays.enumerated().map { index, display in
            display.name.isEmpty ? String(localized: fallbackName(index + 1)) : display.name
        }
        let counts = Dictionary(names.map { ($0, 1) }, uniquingKeysWith: +)
        var numbered: [String: Int] = [:]
        return names.map { name in
            guard counts[name, default: 0] > 1 else {
                return name
            }
            let number = numbered[name, default: 0] + 1
            numbered[name] = number
            return String(localized: numberedName(name, number))
        }
    }

    /// The name of a display that shares its name with another one.
    ///
    /// - Parameters:
    ///   - name: The shared name.
    ///   - number: The display's number among those with that name, from 1.
    /// - Returns: A name such as "LG UltraFine (2)".
    static func numberedName(_ name: String, _ number: Int) -> LocalizedStringResource {
        LocalizedStringResource(
            "\(name) (\(number))",
            bundle: #bundle,
            comment: "Name of a display that shares its name, numbered. The arguments are the name and its number."
        )
    }

    /// The name of a display the system gives no name.
    ///
    /// - Parameter number: The display's position in the list, from 1.
    /// - Returns: A name such as "Display 2".
    static func fallbackName(_ number: Int) -> LocalizedStringResource {
        LocalizedStringResource(
            "Display \(number)",
            bundle: #bundle,
            comment: "Name of a display the system gives no name. The argument is its position in the list."
        )
    }
}
