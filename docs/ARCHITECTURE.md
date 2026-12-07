# Architecture

Blended Pill makes the menu bar solid black on displays with a camera
housing, so the black Dynamic Island cutout blends into a continuous black
bar. It is a sandboxed menu bar app that uses public APIs only. The
requirements are in [KICKOFF section 1](KICKOFF.md#1-the-product). This
document says where code goes and which rules hold it together. The
reasons are in the [ADRs](adr/README.md).

## Strategy

The feasibility spike measured the target Mac and decided the strategy
([ADR 0001](adr/0001-blackout-strategy.md)).
In short:

- **Overlay on every display with a camera housing.** A black,
  click-through window at `CGWindowLevelForKey(.desktopWindow) + 1`: above
  the wallpaper, below desktop icons, app windows and the menu bar. It
  never becomes key, joins every Space, stays put in Mission Control, and
  paints opaque #000000 from a shape layer. Its `sharingType` is
  `.readOnly`, so screenshots show the bar as the user sees it.
- **Strip height = menu bar height**, not `safeAreaInsets.top`. On the
  target Mac the menu bar is 45 pt (90 px at 2x) and the camera housing
  40 pt. A 40 pt strip leaves a wallpaper band under the island. While
  the menu bar is hidden, the height comes from `NSMenu.menuBarHeight`
  (not yet measured with auto-hide).
- **Concave corner fills** below the strip at both screen edges. They are
  black squares with a quarter circle cut out, so the wallpaper does not show
  in the rounded top corners of windows that fill the screen. Both the
  overlay and the baked wallpapers draw them.
- **Image wallpapers are also pre-processed.** The system picks the menu
  bar text color from the wallpaper, not from the screen. A black overlay
  over a bright wallpaper would get dark text. Baking black into the
  wallpaper is the only public lever. This covers static images and
  third-party dynamic HEICs.
- **Apple video and Apple dynamic wallpapers get the overlay only.** The
  sandbox cannot read or modify them, and they cannot be restored exactly.
  When the text turns dark, the app shows a hint.
- **Only replace what can be restored exactly.** That means a plain file
  URL. Placeholder and system asset URLs mean overlay only.

## Repository layout

| Path | Contents |
| --- | --- |
| `App/` | Thin app target: entry point, status item, Settings and first-run windows, wiring, the app's String Catalog, and the icon (`Assets.xcassets`). No logic. |
| `Packages/IsletKit/` | Local Swift package with all logic, tested with `swift test`. |
| `Config/` | `Identity.xcconfig` (name, bundle ID, team, version: the only place), `Shared.xcconfig`, entitlements, privacy manifest. |
| `Tools/` | `check-private-api` and `archive` (the distribution builds), with self-tests in `Tools/tests/`; `verify-menubar`, a wrapper around the Swift package in `Tools/VerifyMenuBar/` (with its own tests); `wallpaper-info`, a read-only report of each display's wallpaper for manual tests; and `make-app-icon.swift`, which draws the committed icon PNGs (ADR 0009). |
| `docs/` | This file, ADRs, the testing guide (`TESTING.md`), the App Store listing draft (`APP_STORE.md`), progress log, kickoff brief. |
| `PRIVACY.md` | The privacy statement. |
| `index.html`, `fonts/`, `.nojekyll` | The project website, for https://kwap.io/blended-pill/ (GitHub Pages from the default branch). One hand-written page with no build step and no external requests. The fonts are under the SIL Open Font License; the license texts are next to them. |
| `project.yml` | XcodeGen spec. The `.xcodeproj` is generated and never committed. |
| `Makefile` | `bootstrap`, `generate`, `build`, `strings`, `test`, `coverage`, `lint`, `format`, `verify`, `archive-mas`, `archive-direct`, `clean`. |

## Modules

IsletKit has one library product, `IsletKit`, made of six modules. Each
module has a test target of the same name plus `Tests`. All of them exist
from the start, so feature branches do not change the module graph in
`Package.swift`. Other package settings change only with an ADR, as the
English default localization and `Coordinator`'s String Catalog did
([ADR 0008](adr/0008-menu-and-settings-ui.md)).

| Module | Responsibility | Depends on | System frameworks | Isolation |
| --- | --- | --- | --- | --- |
| `DisplayGeometry` | Which screens have a camera housing. Menu bar height per screen. The strip and corner fillets in points and pixels, as one `CGPath` that the overlay draws. `WallpaperProcessing` may not import this module, so baking draws the same shape from its own copy, in image pixels. Stable display IDs for persisting, and display names for the UI. | nothing | CoreGraphics. AppKit and ColorSync (display UUID) only in the `NSScreen` adapter. | Sendable values; adapter `@MainActor` |
| `Settings` | Persisted preferences, security-scoped bookmarks, the first-run decision, and launch at login (`LoginItemModel`, ADR 0009). | nothing | Foundation, Observation. ServiceManagement (`SMAppService`) only in the `SystemLoginItem` adapter. | Sendable values; observable models `@MainActor` |
| `WallpaperProcessing` | Read, composite and write static JPEG, PNG and HEIC and dynamic HEIC (`WallpaperBaker`). Keep the format, frame count, primary index, color space, bit depth, orientation and metadata, including the `apple_desktop` XMP. Cache output by source hash and parameters. | nothing | ImageIO, CoreGraphics, CryptoKit (SHA-256) | Not main-actor (`@concurrent`); Sendable inputs and outputs |
| `WallpaperService` | Protocol over the `NSWorkspace` desktop image API. Get and set the wallpaper per display, classify wallpapers (image, processed, placeholder, system asset, video, unsupported, unreadable), record originals in a ledger and restore them (see [Wallpaper ledger](#wallpaper-ledger)). | `DisplayGeometry` | AppKit (`NSWorkspace`, `NSScreen`) only in the `SystemDesktopImages` adapter; UniformTypeIdentifiers | `@MainActor` |
| `Overlay` | One black window per screen that paints the `BlackoutShape`, and a controller that creates, moves and closes them to match the wanted shapes. | `DisplayGeometry` | AppKit | `@MainActor` |
| `Coordinator` | Policy: for each screen, choose overlay, baked wallpaper, or both. React to notifications, bake one file at a time, restore on disable and quit, recover after a crash, and publish a status per screen for the UI (ADR 0007). Say that status in plain language (`StatusText`), with its English text in the module's String Catalog (ADR 0008). | all five above | AppKit (notifications, appearance), CryptoKit (bake file names), os (logging) | `@MainActor`; bakes run on the baker; `StatusText` is a Sendable value |

The app target imports only `Coordinator` and `Settings`. This app rule is
a convention checked in review: the app links the whole `IsletKit`
product.

Module edges are declared in `Package.swift`. An import that skips the
declaration still compiles, because the module sits in the shared build
directory. SwiftPM only warns ("'Overlay' is missing a dependency on
'Settings'"). The warning gate in `make test` and `make build` turns that
into a failure. The warning appears only when the importing module is
compiled, so it is reliable on a clean build.

Rules:

- **The table above is the whole graph.** Only `Coordinator` sees every
  module. Change the graph only together with
  [ADR 0003](adr/0003-package-modules.md).
- **The app target holds no logic.** It builds the live implementations,
  hands them to `Coordinator`, binds the SwiftUI views to `Settings`, and
  lays out the `StatusText` that `Coordinator` builds. What the UI says
  about the status is decided and tested in the package.
- **System APIs sit behind protocols** at the module edge: `NSScreen`,
  `NSWorkspace`, `NSWindow` creation, `UserDefaults`,
  `NotificationCenter`, `SMAppService`. The protocol and its live implementation live in
  the module. Tests use fakes, so policy and geometry are tested without a
  window server.
- **Public API only.** `Tools/check-private-api` is a heuristic guard for
  the obvious routes, not an adversarial one. Review catches the rest
  ([ADR 0004](adr/0004-quality-gates.md)).
- **Do not declare a type named after its module** (for example `Settings`
  in `Settings`). Swift then cannot qualify names with the module. Note
  that SwiftUI's `Settings` scene wins unqualified lookup in the app target.

## Runtime flow

1. **Launch.** The app installs its hidden main menu, builds
   `BlackoutCoordinator.live(preferences:)`, which returns `nil` when
   another copy holds the instance lock (the app then quits), adds the
   status item, and calls `start()`. The first pass is the crash
   recovery: with the effect off it restores the recorded originals; with
   it on it keeps baked files that are still right and re-bakes the rest.
   The effect is off by default, so on a first run this pass changes
   nothing on screen. The app then shows the first-run window, and only
   the user turns the effect on (ADR 0009).
2. **Apply.** For each screen that qualifies (camera housing by default,
   all screens as an option) and shows a menu bar:
   - Compute the strip and corner fills from `DisplayGeometry`, with the
     user's radius and safety margin.
   - Show the overlay window.
   - If the wallpaper is the user's own image file shown with Fill
     Screen, bake it in the background (`WallpaperProcessing`), one file
     at a time, then set it on the main actor (`WallpaperService`), which
     records the original first. Anything else keeps the overlay only,
     with a reason in the status.
3. **React, never poll.** Re-apply on
   `NSApplication.didChangeScreenParametersNotification`, active Space
   changes, wake, screens waking, the session becoming active again,
   appearance changes, relevant preference changes, and the app's menu
   opening (`refresh()`). Wake, session events, `refresh()` and a screen
   change that changed the displays also retry failures. A failure that
   comes from the file itself (unsupported format, undecodable frame) is
   retried only once the file's size or modification date changed. A new menu bar text color is a trigger too: the
   status item reports its button's `effectiveAppearance`. macOS has no
   public wallpaper change notification, so a new wallpaper is baked at
   the next of these. A burst of events runs one pass. A change of only
   the corner radius or the safety margin waits until the user stopped
   stepping for about a second, so the steps share one bake; until then
   the overlay keeps the old shape. There are no repeating timers, only
   one-shot waits after an event.
4. **Disable or quit.** Remove the overlays and restore every original
   wallpaper that was replaced, on the Space each display shows. While
   the effect is off, other Spaces are restored when they become
   visible. The app calls `stop()` from `applicationShouldTerminate(_:)`
   and disables sudden termination, so logout restores too.

### User interface

The app uses the AppKit life cycle (ADR 0008):

- **Status item** (`StatusItemController`): an `NSStatusItem` whose
  menu holds the on/off switch, one status line per display, "Review
  Problems…" when something needs the user, Settings, About and Quit.
  Its button's `effectiveAppearance` feeds `menuBarTextDidChange(_:)`;
  opening the menu calls `refresh()`.
- **Settings window** (`SettingsWindowController`, `SettingsView`): an
  `NSWindow` the app owns, so it can activate itself and bring the window
  to the front, on the active Space. Opening the app again (Finder,
  Spotlight) shows it too, since a crowded menu bar can hide the status
  item. Pages: General (on/off, open at login, which displays, corner
  radius, safety margin, and how the original wallpapers come back,
  including before removing the app), Displays (each display's state, problems, the
  legibility hint, a note while Reduce Transparency or Increase Contrast
  is on, and the wallpaper file chosen for it), About (version,
  GPL-3.0 notice and license text).
- **First-run window** (`WelcomeWindowController`, `WelcomeView`),
  shown at launch until the user ends the first run: what the app
  replaces and restores, the Spaces limit, the overlay-only cases, file
  access, "Open at login", and "Turn On Black Menu Bar". "Not Now" or
  closing it leaves the effect off (ADR 0009).
- **Open at login** (`LoginItemControls` over `LoginItemModel`): a switch
  that shows `SMAppService.mainApp`'s status and registers or
  unregisters only when the user flips it. While macOS waits for
  approval it offers to open the Login Items settings. The status is read
  again when a window shows it and when the app becomes active.
- **Displays** are listed in the coordinator's order, keyed by position,
  because two displays can report the same identifier. Displays that
  share a name are numbered ("LG UltraFine (2)").
- **Wallpaper files.** "Allow Access to File…" opens an `NSOpenPanel`
  for any image and stores a bookmark with
  `PreferencesModel.setWallpaper(_:forDisplay:)`. The coordinator uses
  the bookmark only to read the file a display shows; choosing a file
  never changes the wallpaper.
- **Text.** Every user-facing string is in a String Catalog:
  `App/Localizable.xcstrings` for the views and menus, and
  `Coordinator`'s `Resources/Localizable.xcstrings` for `StatusText`.
  English only. `make strings` updates both from the code, and
  `make build` fails while one is out of date.

### Wallpaper ledger

`WallpaperChanger` in `WallpaperService` is the only code that replaces a
wallpaper. Its rules:

- **Replace only what can be set back exactly**: a plain image file the
  app can read (`WallpaperKind.image`). Placeholders, Apple's wallpapers
  (anything under `/System`, `com.apple.mobileAssetDesktop`,
  `com.apple.idleassetsd`, `.madesktop`), movies, other files and
  unreadable files are never replaced.
- **Record before set.** The ledger (JSON, in Application Support) maps
  each processed file to its original: URL, options, displays, and a
  security-scoped bookmark as opaque bytes (refreshed when a newer one
  comes in). It is written to a temporary file, flushed with
  `F_FULLFSYNC`, renamed, and the folder flushed, all before the
  wallpaper changes. A crash before the set leaves a harmless entry; a
  crash after it is restored at the next launch. Restoring sets the
  recorded URL, with the options the display shows now (the user may
  have changed the placement meanwhile); the bookmark only grants
  access. When the system reports no options at all, the recorded ones
  are used, for the restore and for the coordinator's Fill Screen
  check: no options read as the defaults would turn Fill Screen into
  Fit to Screen.
- **Never record our own output.** Every file in the processed directory
  is the app's own, with or without an entry. Re-applying over one keeps
  its original; without an entry the app refuses to replace or restore it
  and reports it.
- **Leave the user's choice alone.** Restoring acts only when a display
  shows a processed file.
- **Failures are reported** (thrown, or per display from `restoreAll`) and
  keep the entry.
- **The ledger is never overwritten blindly.** A ledger the file system
  cannot read, or one from a newer app version, stays in place and
  nothing new is applied in that run. Only bytes that were read and do
  not decode are moved aside unchanged, and a new ledger starts.
- **Where files live.** `wallpaper-ledger.json`, the processed folder
  `Baked Wallpapers/` and `instance.lock` sit in the app's Application
  Support folder (inside the sandbox container), never in Caches: the
  system may purge Caches while a Space still shows a baked file. Only
  the copy holding the lock reads or writes them.
- **Processed files with an entry are never deleted**, for example when
  trimming a cache: a Space that is not visible may still show one. So
  baked copies accumulate: one per wallpaper for every corner radius,
  safety margin and display mode that was set, until the user deletes
  the container after restoring every Space (README, uninstall). The
  coordinator deletes only baked files that no entry records, no visible
  display shows and no bake of this run made, and never while the
  ledger has a problem or once one may have been lost (set aside, or
  missing while processed files existed; `mayHaveLostEntries`). The
  first run writes an empty ledger, so a missing one later means lost.
- **One processed file per original and options.** The coordinator
  passes `WallpaperBaker` a variant made from the original's path and
  options, which goes into the file name.
- **Spaces.** `NSWorkspace` reads and sets the wallpaper of the current
  Space only. Entries are therefore never removed after a restore, and
  the coordinator calls `restore(_:)` for each display in every pass
  while the effect is off, including after Space and screen changes. A
  Space nobody visits while the app runs keeps the baked wallpaper. If the same processed file would replace the same
  image with other options on another Space, `apply` refuses
  (`conflictingOriginal`) and that Space gets the overlay only.

## Concurrency

- Swift 6 language mode, complete strict concurrency checking, warnings
  as errors, in both the package and the app target.
- No default actor isolation. AppKit-facing types are `@MainActor`
  explicitly. Image processing runs off the main actor and exchanges only
  Sendable values (URLs, sizes, `Data`).
- No `DispatchQueue` hops or locks without a reason written next to them.

## Testing

- Swift Testing in the package. XCTest only where Swift Testing cannot
  do the job.
- One test target per module. Image fixtures are generated in code, never
  checked in.
- The goal is at least 80 % line coverage of IsletKit. `make coverage`
  measures it (`swift test --enable-code-coverage`, package sources
  only); it was 90.8 % on 2026-12-03 (`docs/TESTING.md`). Tests must be
  fast and deterministic, with no sleeps.
- The app target has no logic and so no unit tests. The text it shows
  about the status comes from `StatusText`, tested in `CoordinatorTests`
  together with the Coordinator String Catalog. On-screen behavior is
  checked by `make verify` and by the short check in
  [`docs/TESTING.md`](TESTING.md).
- `make verify` runs `Tools/verify-menubar`. It captures the top of each
  display with a camera housing (`screencapture -x -R`) and checks the
  pixels:
  - Strip: the menu bar rows are #000000 apart from menu titles, status
    items and the island (housing plus 60 pt each side). At least 75 % of
    the pixels, and every pixel in the top and bottom 4 pt.
  - Corners: at least 99 % of the inner 15 pt of each corner fillet, next
    to the screen corner, is dark (no channel above 24). The rest is
    measured but not checked ("rest of the fillet 38.0 % dark, not
    checked (a window's corner may cover it)"), because a maximized
    window's rounded corner (about 16.6 pt) may cover it. So a fill
    smaller than `--fillet-radius` but at least about 14 pt (at 2x) is no
    longer caught. A desktop icon in the screen corner also fails.
  - Text: the menu titles left of the island are light, with a contrast of
    at least 4.5:1.
  - It prints PASS or FAIL and keeps the captures and the report in
    `build/verify/<time>/`. Never commit them: the menu bar shows app
    names and status items. It stops with a clear message (exit 2) when
    the screen is locked or Screen Recording permission is missing.
  - `--image` checks a saved capture instead, so the checks are tested
    with generated PNGs.
- `Tools/tests/` holds the self-tests of the shell tools
  (`check-private-api`, `archive`), and `Tools/VerifyMenuBar/Tests` the
  tests of `verify-menubar`. `make test` runs both.

## Build and quality gates

- `make lint test build` is the gate for every branch
  ([ADR 0004](adr/0004-quality-gates.md)):
  - `lint`: SwiftLint `--strict`, `swift format lint --strict`, and the
    private API source scan.
  - `test`: `swift test`, failing on any warning, plus the tool
    self-tests.
  - `build`: XcodeGen, then `xcodebuild`, failing on any warning or an
    out-of-date String Catalog, then the private API scan of the built
    app.
- The project is generated from `project.yml`. Build settings live in
  `Config/*.xcconfig`, never in the Xcode UI
  ([ADR 0002](adr/0002-generated-project-and-identity.md)).
- Local builds are ad-hoc signed and sandboxed. Distribution builds come
  from `make archive-mas` (Mac App Store `.pkg`) and `make
  archive-direct` (Developer ID, notarized and stapled DMG), both through
  `Tools/archive`. They take `TEAM_ID` and `NOTARY_PROFILE`, stop before
  building when one is missing, build the archive without
  `get-task-allow`, and check the app that ships: signature, hardened
  runtime, identity, entitlements and the private API scan. `DRY_RUN=1`
  runs the same archive and checks ad-hoc signed, without credentials,
  into `build/archive/dry-run/`. Real runs write to the ignored `dist/`,
  which `make clean` keeps
  ([ADR 0005](adr/0005-sandbox-signing-privacy.md)).

## Platform facts (measured on the target Mac)

Measured with macOS 27.2.1 on the built-in PROLED XDR display (1736 x 1133
pt at 2x). See the spike evidence for details.

- Menu bar: 45 pt. `safeAreaInsets.top` and the auxiliary top areas: 40 pt.
  The island spans x 838.5 to 897.5 pt.
- Window order above the wallpaper, back to front: wallpaper, desktop + 1
  (our overlay), Finder desktop icons, the Window Server "underbelly"
  scrim, normal windows, the menu bar.
- The menu bar text color follows the wallpaper. The status item's
  `effectiveAppearance` reports the system's choice.
- `desktopImageURL(for:)` returns the placeholder `DefaultDesktop.heic` for
  non-file choices. For Apple dynamic wallpapers, it returns the asset
  without the chosen style.
- The sandbox cannot read `~/Library/Application Support/com.apple.mobileAssetDesktop/`.
- Lossy coding bleeds into the last rows of a black strip, so baked
  black ends where the format's blocks end (ADR 0001, decision 1). That
  keeps the menu bar rows at exactly #000000.
  - HEIC: on a 32 px line (HEVC's largest transform block) and at least
    3 rows past the covered rows (the menu bar plus the safety margin). A 16 px line is not enough from about
    2048 px wide: there the encoder uses 32 px blocks over smooth
    content, and black ending inside one leaked 1 to 2/255 up to 16 rows
    above its end. The last black row always blends with the row below
    it (chroma upsampling, up to 53/255).
  - JPEG: on a 16 px line, no extra rows. PNG: no extra rows.
  - The extra rows show as black below the menu bar, more for upscaled
    images: a 1280 x 800 HEIC on the built-in display adds 46 pt.
- ImageIO's `CGImageDestination` keeps every added image until it
  finalizes. 16 frames of 6016 x 3384 px peaked at 1.5 GB.
  `WallpaperProcessing` spools composited frames to files to stay at about
  four frames. The spool files of all frames stay on disk until the encode
  ends (1.3 GB for 16 such frames at 8 bits), and the encode cannot be
  cancelled.
- For a truncated HEIC, ImageIO still returns a frame image, which then
  draws nothing. Its pixel data is nil, which is how a damaged frame is
  detected.
- The scaffold's status item (SwiftUI `MenuBarExtra`) was hosted by the
  system `MenuBarAgent` process: its log shows "Creating status item ...
  isAllowed: true" for the app, and the app owns no window in
  `CGWindowListCopyWindowInfo`. (Some other apps' status items still show
  up as their own layer 25 windows.) Screenshot tooling should not look
  for a status item window owned by the app. The AppKit `NSStatusItem`
  that replaced it has not been checked for this yet.
