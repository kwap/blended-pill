# ADR 0008: Status item, Settings window and status text

Status: Accepted (2026-12-03)

## Context

- The app is an agent (`LSUIElement`): no Dock icon, no visible main
  menu. Its UI is a status item menu and a Settings window (KICKOFF
  requirement 7, backlog items `menu-bar-extra-and-settings-ui` and
  `localization-ready`).
- The coordinator needs the menu bar text color the system chose
  (`BlackoutCoordinator.menuBarTextDidChange(_:)`, ADR 0007 decision 1).
  The only public signal is the `effectiveAppearance` of a status item's
  button (ADR 0001, evidence 3). SwiftUI's `MenuBarExtra` exposes no
  `NSStatusItem`.
- SwiftUI's `Settings` scene can only be opened from SwiftUI
  (`openSettings`, `SettingsLink`). The old route,
  `showSettingsWindow:`, is not public and needs a selector built from a
  string, which `Tools/check-private-api` rejects. An agent app is also
  not active when the user picks a menu item, so a window it opens can
  stay behind other apps' windows.
- The app target holds no logic and has no tests (ARCHITECTURE).
  Everything the UI says about the coordinator's status must still be
  tested.
- All user-facing text goes into String Catalogs, English only for now.
  `xcodebuild` extracts the strings from the code
  (`SWIFT_EMIT_LOC_STRINGS`), but does not write them into the catalog;
  only the Xcode IDE does.

## Decision

1. **AppKit life cycle.** The entry point is a plain `@main` type that
   runs `NSApplication` with the app delegate. There is no SwiftUI
   `App`.
2. **`NSStatusItem`** with an `NSMenu` (`StatusItemController`):
   - The button image is the template SF Symbol `capsule.fill`, with the
     app name as its VoiceOver description.
   - Key-value observation of `button.effectiveAppearance` (initial and
     every change) feeds `menuBarTextDidChange(_:)` through
     `MenuBarText(statusItemAppearance:)`.
   - The menu's delegate calls `refresh()` in `menuWillOpen(_:)`. This
     replaces the observer of `NSMenu.didBeginTrackingNotification`,
     which would also fire for pop-up menus in the Settings window.
   - The menu is rebuilt in `menuNeedsUpdate(_:)` and, while it is open,
     whenever the status or the preferences change: the toggle, one line
     per display, "Review Problems…" when something needs the user,
     Settings, About and Quit.
3. **The app's own Settings window** (`SettingsWindowController`): an
   `NSWindow` hosting the SwiftUI `SettingsView`, made on first use and
   kept when closed. `show(_:)` calls `NSApplication.activate()` and
   `makeKeyAndOrderFront(_:)`; the window moves to the active Space
   (`moveToActiveSpace`). Opening the app again
   (`applicationShouldHandleReopen(_:hasVisibleWindows:)`) shows it
   too, because the status item can be hidden behind the camera housing
   when the menu bar is crowded. It has three pages (General, Displays,
   About), SwiftUI `Tab`s in a `TabView`. An offscreen render put the
   tab picker in the window's toolbar; that is not yet checked on
   screen. About shows the version, the copyright, the GPL-3.0 notice
   and the full license text, bundled from `LICENSE`.
4. **A hidden main menu** (`MainMenu`) with Quit, Close, Copy and Select
   All. AppKit routes keyboard shortcuts through it, and
   `NSMenu.menuBarHeight`, which `SystemDisplays` reads while the menu
   bar is hidden, is only reported for the main menu. The SwiftUI `App`
   used to install one.
5. **Status text in `Coordinator`** (`StatusText`, `DisplayText`,
   `StatusProblem`): a pure mapping from `CoordinatorStatus` and
   `Preferences` to `LocalizedStringResource` values: a summary, an
   explanation and an icon level per display, the restore failure, the
   ledger problem, the legibility hint, the chosen file, and whether
   anything needs the user. The module graph does not change. The views
   only lay these values out, so `swift test` covers every sentence.
   The texts never name the app, so a rename stays a one-file change.
6. **Display names.** `ScreenMetrics.name` (from
   `NSScreen.localizedName`) reaches `DisplayStatus.name`, so the app
   needs no `NSScreen` code. A display without a name is "Display 2".
   Displays that share a name are numbered ("LG UltraFine (1)",
   "LG UltraFine (2)"). `DisplayText.id` is the display's position, not
   its identifier, because two displays can report the same identifier;
   `DisplayText.displayID` keys the bookmarks.
7. **The chosen file, said truthfully.** "Allow Access to File…" opens
   an `NSOpenPanel` for any image (the coordinator asks for any image
   file it cannot read, HEIF and TIFF included) and stores a bookmark
   (`PreferencesModel.setWallpaper(_:forDisplay:)`). The coordinator
   uses it only to read the file a display shows: the file gets the
   black bar only while a display shows it, with Fill Screen. Choosing a
   file never changes the wallpaper, so the button is not named after
   the wallpaper. The Displays page and the panel say so, and the panel
   opens in the folder of the exact file when a display reports
   `needsFileAccess`.
8. **Two String Catalogs**: `App/Localizable.xcstrings` for the views and
   menus, and `Sources/Coordinator/Resources/Localizable.xcstrings` (the
   package's default localization is English) for the status text.
   - `make strings` syncs both catalogs from the strings the last build
     extracted (`xcstringstool sync`).
   - `make build` syncs a copy of each catalog and fails when that
     changes it: a missing string, an unused one, or a changed comment.
   - A unit test checks that the status text uses exactly the keys of the
     Coordinator catalog. Source-language entries are not compiled into
     the bundle (the key is the English text), so the test reads the
     catalog file.
   - Error details from the system and from the package's error types
     are shown as they come, in English, as technical detail under a
     translated explanation.
9. **No `.tag(_:)` in views.** On the macOS 27 SDK, `View.tag(_:)` links
   compiler-rt's run-time availability check, which calls `dlsym`, and
   the binary scan fails. Pickers take their tags from `ForEach` IDs.
10. **Restoring, said truthfully.** macOS sets the wallpaper of the
    Space a display shows only. The texts say that turning the effect
    off or quitting puts the original back on that Space, and that other
    Spaces get it back when next visited while the app runs with the
    effect off. General also says what to do before removing the app.

## Consequences

- `MenuBarText` is reported, so ADR 0007's last trigger and the
  legibility hint work. The appearance may flip a few times while the
  item is set up; the coordinator merges the passes.
- The app's own window must handle what the `Settings` scene did for
  free: activation, reuse, and keyboard shortcuts through the hidden
  main menu.
- Bringing the window to the front of other apps and onto the active
  Space, where the tab picker appears, the status item appearance as
  the system draws it, and VoiceOver have to be checked by a person on
  a real screen (`docs/TESTING.md`, Phase 4).
- Changing the corner radius one step at a time can start a bake per
  step, if the user pauses longer than the coordinator's coalescing.
  Amended 2026-12-03: shape changes now wait 1 to 2 seconds after the
  last step (ADR 0007, decision 2), so only a longer pause bakes an
  intermediate value.
- The catalog check relies on Xcode's intermediate build paths
  (`Intermediates.noindex/<target>.build/...`). A new Xcode that moves
  them makes `make build` fail with "no extracted strings", not pass.
  Stale `.stringsdata` of a deleted source file stay in the build folder
  until `make clean`.
