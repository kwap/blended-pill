import Foundation
import Settings
import Testing

@testable import Coordinator

/// What the menu and the Settings window say about each display.
///
/// The strings are English, the only localization. Each test reads the
/// text the way the UI does, through the String Catalog.
@Suite("Status text")
struct StatusTextTests {
    static let dunes = URL(filePath: "/Users/someone/Pictures/Dunes.heic")
    static let baked = URL(filePath: "/Users/someone/Library/Containers/app/Baked Wallpapers/Dunes-1a2b.heic")

    /// Every state a display can be in, one of each.
    static let allStates: [DisplayState] = [
        .baked,
        .baking,
        .overlayOnly(.systemWallpaper),
        .overlayOnly(.video),
        .overlayOnly(.needsFileAccess(dunes)),
        .overlayOnly(.unsupportedFile(URL(filePath: "/Users/someone/Pictures/Scan.tiff"))),
        .overlayOnly(.notFillScreen),
        .overlayOnly(.ledgerUnavailable),
        .overlayOnly(.unknownOriginal(baked)),
        .overlayOnly(.failed("The disk is full.")),
        .inactive(.effectDisabled),
        .inactive(.notSelected),
        .inactive(.noMenuBar),
        .inactive(.duplicateDisplayID),
    ]

    @Test(
        "Each state reads as a short summary, an explanation that says why, and a level for the icon",
        arguments: [
            (
                DisplayState.baked, "On", "Other Spaces get it back when you next visit them while the app runs",
                DisplayText.Level.full
            ),
            (.baking, "On, preparing the wallpaper", "while the black bar is baked", .working),
            (.overlayOnly(.systemWallpaper), "On, overlay only", "an Apple wallpaper, a color", .partial),
            (.overlayOnly(.video), "On, overlay only", "a video wallpaper", .partial),
            (
                .overlayOnly(.needsFileAccess(dunes)), "On, overlay only", "“Dunes.heic”, which may not be read",
                .problem
            ),
            (
                .overlayOnly(.unsupportedFile(URL(filePath: "/Users/someone/Pictures/Scan.tiff"))), "On, overlay only",
                "“Scan.tiff” is not a JPEG, PNG or HEIC image", .partial
            ),
            (.overlayOnly(.notFillScreen), "On, overlay only", "choose Fill Screen in System Settings", .partial),
            (.overlayOnly(.ledgerUnavailable), "On, overlay only", "no wallpaper is replaced for now", .problem),
            (.overlayOnly(.unknownOriginal(baked)), "On, overlay only", "the record of its original is lost", .problem),
            (.overlayOnly(.failed("The disk is full.")), "On, overlay only", "It is tried again", .problem),
            (.inactive(.effectDisabled), "Off", "The black menu bar is turned off.", .off),
            (.inactive(.notSelected), "Off, no camera housing", "apply the black menu bar to all displays", .off),
            (.inactive(.noMenuBar), "Off, no menu bar", "“Displays have separate Spaces”", .off),
            (.inactive(.duplicateDisplayID), "Off, same ID as another display", "cannot be told apart", .off),
        ]
    )
    func stateText(state: DisplayState, summary: String, explains: String, level: DisplayText.Level) throws {
        let text = try #require(Self.text(for: state).displays.first)

        #expect(String(localized: text.summary) == summary)
        #expect(String(localized: text.explanation).contains(explains))
        #expect(text.level == level)
    }

    @Test("A file the app may not read asks the user to choose that file, in its folder, and warns about rotations")
    func asksForFile() throws {
        let text = try #require(Self.text(for: .overlayOnly(.needsFileAccess(Self.dunes))).displays.first)

        #expect(text.requestedFile == Self.dunes)
        #expect(text.needsAttention)
        // macOS does not say whether the picture rotates from a folder;
        // baking it ends the rotation, and only this picture comes back.
        let explanation = String(localized: text.explanation)
        #expect(explanation.contains("replaces that rotation"))
        #expect(explanation.contains("brings back only this picture"))
        for state in Self.allStates where state != .overlayOnly(.needsFileAccess(Self.dunes)) {
            #expect(Self.text(for: state).displays.first?.requestedFile == nil)
        }
    }

    @Test("A failure keeps the system's own words apart from the explanation")
    func failureDetail() throws {
        let text = try #require(Self.text(for: .overlayOnly(.failed("The disk is full."))).displays.first)

        #expect(text.failure == "The disk is full.")
        #expect(!String(localized: text.explanation).contains("disk"))
        #expect(text.needsAttention)
    }

    @Test("A failed restore is reported with its error, also while the effect is off")
    func restoreProblem() throws {
        let status = CoordinatorStatus(displays: [
            DisplayStatus(
                displayID: "built-in", name: "Built-in Display", hasCameraHousing: true,
                state: .inactive(.effectDisabled), restoreError: "The volume is not mounted.")
        ])

        let text = StatusText(status: status, preferences: Preferences())

        let display = try #require(text.displays.first)
        let problem = try #require(display.restoreProblem)
        #expect(String(localized: problem.message).hasPrefix("Putting the original wallpaper back failed"))
        #expect(problem.detail == "The volume is not mounted.")
        #expect(display.needsAttention)
        #expect(text.needsAttention)
    }

    @Test("The menu line names the display; a display without a name gets its number")
    func names() {
        let status = CoordinatorStatus(displays: [
            DisplayStatus(displayID: "built-in", name: "Built-in Display", hasCameraHousing: true, state: .baked),
            DisplayStatus(displayID: "external", hasCameraHousing: false, state: .inactive(.notSelected)),
        ])

        let text = StatusText(status: status, preferences: Preferences())

        #expect(text.displays.map(\.name) == ["Built-in Display", "Display 2"])
        #expect(
            text.displays.map { String(localized: $0.menuTitle) } == [
                "Built-in Display: On", "Display 2: Off, no camera housing",
            ])
        #expect(text.displays.map(\.displayID) == ["built-in", "external"])
    }

    @Test("Displays that report the same identifier still get a row each, keyed by position")
    func duplicateIdentifiers() {
        let status = CoordinatorStatus(displays: [
            DisplayStatus(
                displayID: "same", name: "Studio Display", hasCameraHousing: false,
                state: .inactive(.duplicateDisplayID)),
            DisplayStatus(
                displayID: "same", name: "Pro Display XDR", hasCameraHousing: false,
                state: .inactive(.duplicateDisplayID)),
        ])

        let text = StatusText(status: status, preferences: Preferences())

        #expect(text.displays.map(\.id) == [1, 2])
        #expect(text.displays.map(\.displayID) == ["same", "same"])
    }

    @Test("Displays with the same name are numbered among themselves")
    func sameNames() {
        func external(_ id: String, _ name: String = "") -> DisplayStatus {
            DisplayStatus(displayID: id, name: name, hasCameraHousing: false, state: .inactive(.notSelected))
        }
        let status = CoordinatorStatus(displays: [
            external("a", "LG UltraFine"),
            DisplayStatus(displayID: "b", name: "Built-in Display", hasCameraHousing: true, state: .baked),
            external("c", "LG UltraFine"),
            // Unnamed, so "Display 4", the same as the next one's own name.
            external("d"),
            external("e", "Display 4"),
        ])

        let text = StatusText(status: status, preferences: Preferences())

        #expect(
            text.displays.map(\.name) == [
                "LG UltraFine (1)", "Built-in Display", "LG UltraFine (2)", "Display 4 (1)", "Display 4 (2)",
            ])
        #expect(String(localized: text.displays[2].menuTitle) == "LG UltraFine (2): Off, no camera housing")
    }

    @Test("The chosen file is named, a lost one is reported, and only a display with a choice has one to forget")
    func chosenFile() {
        let status = CoordinatorStatus(displays: [
            DisplayStatus(displayID: "built-in", hasCameraHousing: true, state: .baked),
            DisplayStatus(displayID: "lost", hasCameraHousing: false, state: .inactive(.notSelected)),
            DisplayStatus(displayID: "external", hasCameraHousing: false, state: .inactive(.notSelected)),
        ])
        let preferences = Preferences(wallpaperBookmarks: ["built-in": Data([1]), "lost": Data([2])])

        let text = StatusText(status: status, preferences: preferences) { id in
            id == "built-in" ? Self.dunes : nil
        }

        #expect(text.displays.map(\.hasChosenFile) == [true, true, false])
        let lines = text.displays.map { $0.chosenFile.map { String(localized: $0) } }
        #expect(lines[0] == "Chosen file: Dunes.heic")
        #expect(lines[1]?.hasPrefix("The chosen file cannot be found") == true)
        #expect(lines[2] == nil)
    }

    @Test("A ledger set aside can be shown in Finder; an unusable one keeps the system's reason")
    func ledgerProblems() throws {
        let movedTo = URL(filePath: "/Users/someone/Library/Containers/app/wallpaper-ledger.damaged.json")

        let setAsideText = StatusText(
            status: CoordinatorStatus(ledgerIssue: .setAside(movedTo: movedTo)), preferences: Preferences())
        let unavailableText = StatusText(
            status: CoordinatorStatus(ledgerIssue: .unavailable(reason: "Written by version 9.")),
            preferences: Preferences())

        let setAside = try #require(setAsideText.ledgerProblem)
        let unavailable = try #require(unavailableText.ledgerProblem)
        #expect(setAsideText.needsAttention)
        #expect(unavailableText.needsAttention)
        #expect(String(localized: setAside.message).contains("moved aside"))
        #expect(setAside.file == movedTo)
        #expect(String(localized: unavailable.message).contains("no wallpaper is replaced"))
        #expect(unavailable.detail == "Written by version 9.")
        let none = StatusText(status: CoordinatorStatus(), preferences: Preferences())
        #expect(none.ledgerProblem == nil)
        #expect(!none.needsAttention)
    }

    @Test("A display needs attention when something failed or the user can fix it", arguments: allStates)
    func attention(state: DisplayState) {
        // No default case: a new state or reason fails to compile here until
        // it is decided.
        let expected =
            switch state {
            case .baked, .baking:
                false
            case .overlayOnly(let reason):
                switch reason {
                case .needsFileAccess, .ledgerUnavailable, .unknownOriginal, .failed:
                    true
                case .systemWallpaper, .video, .unsupportedFile, .notFillScreen:
                    false
                }
            case .inactive(let reason):
                switch reason {
                case .effectDisabled, .notSelected, .noMenuBar, .duplicateDisplayID:
                    false
                }
            }

        let text = Self.text(for: state)

        #expect(text.displays.first?.needsAttention == expected)
        #expect(text.needsAttention == expected)
    }

    @Test("The String Catalog holds exactly the texts the UI can show")
    func catalogHasEveryText() throws {
        let displays = Self.allStates.enumerated().map { index, state in
            DisplayStatus(displayID: "display-\(index)", hasCameraHousing: true, state: state, restoreError: "Failed.")
        }
        // Every display has a chosen file: found in one round, lost in the other.
        let preferences = Preferences(
            wallpaperBookmarks: Dictionary(uniqueKeysWithValues: displays.map { ($0.displayID, Data([1])) }))
        let rounds: [(LedgerIssue, URL?)] = [
            (.setAside(movedTo: Self.baked), Self.dunes), (.unavailable(reason: "Unreadable."), nil),
        ]
        var resources = [DisplayText.fallbackName(1), DisplayText.numberedName("Display", 1)]
        for (issue, chosen) in rounds {
            let status = CoordinatorStatus(
                displays: displays, ledgerIssue: issue, menuBarText: .dark,
                accessibilityDisplayOptions: AccessibilityDisplayOptions(reduceTransparency: true))
            let text = StatusText(status: status, preferences: preferences) { _ in chosen }
            resources += text.ledgerProblem.map { [$0.message] } ?? []
            resources += [text.legibilityHint, text.accessibilityHint].compactMap { $0 }
            for display in text.displays {
                resources += [display.summary, display.menuTitle, display.explanation]
                resources += [display.restoreProblem?.message, display.chosenFile].compactMap { $0 }
            }
        }

        // Source-language entries are not compiled into the bundle (the key
        // is the English text), so the catalog file itself is the record.
        let used = Set(resources.map(\.key))
        let catalog = try Self.catalogKeys()
        #expect(used.subtracting(catalog).isEmpty, "Not in the String Catalog: \(used.subtracting(catalog))")
        #expect(catalog.subtracting(used).isEmpty, "Unused in the String Catalog: \(catalog.subtracting(used))")
        #expect(resources.allSatisfy { Self.isInThisModule($0) })
    }

}

// MARK: - Hints

extension StatusTextTests {
    @Test("The legibility hint shows only for dark text over a display with the overlay only")
    func legibilityHint() {
        let overlayOnly = [DisplayStatus(displayID: "a", hasCameraHousing: true, state: .overlayOnly(.video))]
        let baked = [DisplayStatus(displayID: "a", hasCameraHousing: true, state: .baked)]

        let dark = StatusText(
            status: CoordinatorStatus(displays: overlayOnly, menuBarText: .dark), preferences: Preferences())
        let light = StatusText(
            status: CoordinatorStatus(displays: overlayOnly, menuBarText: .light), preferences: Preferences())
        let darkButBaked = StatusText(
            status: CoordinatorStatus(displays: baked, menuBarText: .dark), preferences: Preferences())

        #expect(dark.legibilityHint.map { String(localized: $0) }?.hasPrefix("The menu bar text is dark") == true)
        #expect(dark.needsAttention)
        #expect(light.legibilityHint == nil)
        #expect(darkButBaked.legibilityHint == nil)
    }

    @Test("The accessibility hint shows while Reduce Transparency or Increase Contrast is on and the effect is")
    func accessibilityHint() {
        let active = [DisplayStatus(displayID: "a", hasCameraHousing: true, state: .baked)]
        let inactive = [DisplayStatus(displayID: "a", hasCameraHousing: true, state: .inactive(.effectDisabled))]
        func text(_ displays: [DisplayStatus], _ options: AccessibilityDisplayOptions) -> StatusText {
            StatusText(
                status: CoordinatorStatus(displays: displays, accessibilityDisplayOptions: options),
                preferences: Preferences()
            )
        }

        let contrast = text(active, AccessibilityDisplayOptions(increaseContrast: true))

        // Worded as a possibility: it has not been checked on a screen.
        #expect(contrast.accessibilityHint.map { String(localized: $0) }?.contains("may not look fully black") == true)
        #expect(!contrast.needsAttention)  // a note; people may need these settings
        #expect(text(active, AccessibilityDisplayOptions(reduceTransparency: true)).accessibilityHint != nil)
        #expect(text(active, AccessibilityDisplayOptions()).accessibilityHint == nil)
        let both = AccessibilityDisplayOptions(reduceTransparency: true, increaseContrast: true)
        #expect(text(inactive, both).accessibilityHint == nil)
    }
}

// MARK: - Helpers

extension StatusTextTests {
    static func text(for state: DisplayState) -> StatusText {
        StatusText(
            status: CoordinatorStatus(displays: [DisplayStatus(displayID: "a", hasCameraHousing: true, state: state)]),
            preferences: Preferences()
        )
    }

    /// The keys of `Sources/Coordinator/Resources/Localizable.xcstrings`.
    static func catalogKeys() throws -> Set<String> {
        let catalog = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Sources/Coordinator/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? [String: Any]
        let strings = try #require(json?["strings"] as? [String: Any])
        return Set(strings.keys)
    }

    /// Whether a resource is looked up in the Coordinator module's bundle,
    /// in the default table, where the catalog ends up.
    static func isInThisModule(_ resource: LocalizedStringResource) -> Bool {
        guard case .atURL(let url) = resource.bundle else {
            return false
        }
        return url.lastPathComponent.hasSuffix("_Coordinator.bundle") && resource.table == nil
    }
}
