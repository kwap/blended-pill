# Changelog

All notable changes to this project are documented here. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the
project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Project scaffold: XcodeGen spec, identity and build settings in
  `Config/`, App Sandbox entitlements, privacy manifest, and a minimal
  menu bar app with Settings and Quit.
- `IsletKit` package with the `DisplayGeometry`, `Overlay`,
  `WallpaperProcessing`, `WallpaperService`, `Coordinator` and `Settings`
  modules and a test target for each.
- Makefile with `bootstrap`, `generate`, `build`, `test`, `lint`,
  `format`, and placeholder `verify`, `archive-mas` and `archive-direct`
  targets.
- SwiftLint and `swift format` configuration, and `Tools/check-private-api`
  (source and binary scan) with self-tests.
- Architecture overview, ADRs 0002 to 0006, README, contributing guide,
  CLA and the GPL-3.0 license text.
- `Settings` module: persisted preferences (effect on or off, camera
  housing or all displays, corner fillet radius 28 pt, safety margin
  0 to 2 px, first run done) in an observable model, and the wallpaper
  chosen for each display as a read-only security-scoped bookmark.
- `DisplayGeometry`: camera housing detection, menu bar height per screen
  (estimated while hidden; external displays), the black strip with
  28 pt corner fillets as one path for the overlay and baked wallpapers,
  and stable display IDs.
- `Overlay`: a click-through window per display at desktop level + 1
  that paints the strip and corner fillets in opaque #000000, and a
  controller that creates, moves and closes these windows to match the
  shapes it is given. Not wired into the app yet.
- `WallpaperService`: classifies each display's wallpaper and replaces
  only plain image files the app can read. A ledger, flushed to disk
  before every change, maps each processed file to the original
  wallpaper, its options and bookmark. Restoring puts the original back
  on the Space each display shows (the coordinator will call it when the
  effect is turned off, on quit, and at launch after a crash); other
  Spaces are restored when they become visible while the app runs. A
  wallpaper the user chose meanwhile is left alone.
- `WallpaperBaker` (`WallpaperProcessing`): bakes the black menu bar strip
  and concave corner fillets into static JPEG, PNG and HEIC wallpapers and
  into every frame of dynamic HEIC wallpapers. It keeps the format, frame
  count, primary frame, color space, bit depth, orientation and metadata,
  including the `apple_desktop` XMP. Screen pixels are mapped to image
  pixels for the "Fill Screen" placement. The black ends where the
  format's coding blocks end (HEIC 32 px, JPEG 16 px, PNG exact), so the
  menu bar rows stay #000000. Results are cached by content hash and
  parameters, written atomically, and memory stays bounded for large
  multi-frame files. An optional variant in the file name gives each
  original file and options pair its own baked file.
- `Coordinator`: decides per display between the overlay, a baked
  wallpaper or both, with the user's corner radius and safety margin. It
  reacts to screen, Space, wake, session, appearance and preference
  changes, merges bursts into one pass, bakes one wallpaper at a time and
  cancels stale bakes. Wake, session and screen changes and `refresh()`
  retry failures. Only "Fill Screen" image wallpapers are baked; other
  displays get the overlay with a reason. Turning the effect off,
  quitting or logging out restores the originals, keeping the placement
  shown; the next launch recovers from a crash. Unrecorded old baked
  files are deleted, unless a ledger may have been lost. A status per
  display, with restore failures, ledger problems and a legibility hint,
  is published for the UI.
- The app starts the coordinator at launch, restores the wallpapers when
  it quits or the user logs out, retries failures when its menu opens,
  and has a "Black Menu Bar" switch in its menu. A second copy quits at
  once.
- `WallpaperChanger`: `mayHaveLostEntries` reports a ledger that was set
  aside or went missing beside processed files, in any run. The first
  run writes an empty ledger.
- Status menu: the on/off switch, one status line per display, "Review
  Problems…" when something needs attention, Settings, About and Quit.
  The status item reports the menu bar text color, which drives the
  legibility hint and checks the wallpapers again.
- Settings window with three pages. General: on/off, displays with a
  camera housing or all displays, corner radius (28 pt by default),
  safety margin, and how the original wallpapers come back, including
  before removing the app. Displays: each display's state in plain
  language, ledger problems, failed restores, the legibility hint, and
  Allow Access to File… and Forget Choice for the file a display shows.
  Displays that share a name are numbered. About: version, copyright,
  the GPL-3.0 notice and the full license text. Opening the app again
  shows Settings.
- `StatusText` (`Coordinator`): the status in plain language for the UI,
  with tests for every state.
- String Catalogs for the app and `Coordinator` (English), VoiceOver
  labels, `make strings`, and a `make build` check that the catalogs are
  up to date.
- `ScreenMetrics.name` and `DisplayStatus.name`: the display's name.
  `PreferencesModel.chosenWallpaper(forDisplay:)`: where the chosen file
  is now.
- First-run window: what the app replaces and restores, the Spaces
  limit, the overlay-only cases, file access, and a button that turns
  the black menu bar on (ADR 0009).
- "Open at login" in Settings › General and the first-run window, through
  `SMAppService`, with a link to the Login Items settings while macOS
  waits for approval. Off until the user turns it on.
- App icon, drawn by `Tools/make-app-icon.swift`.

### Changed

- `WallpaperChanger.restore(_:)` sets the original with the options the
  display shows now, so a placement the user picked meanwhile is kept.
  `recoverAtLaunch()` and `LaunchRecovery` are removed; the coordinator's
  first pass does the recovery.
- The app uses the AppKit life cycle with an `NSStatusItem` and its own
  Settings window instead of SwiftUI's `MenuBarExtra` and `Settings`
  scene (ADR 0008). Opening the status menu, not any menu, retries
  failures.
- The black menu bar is off until the user turns it on, so a new install
  changes no wallpaper before the first-run window is confirmed.

### Fixed

- Re-applying over a baked wallpaper no longer replaces the bookmark the
  ledger recorded for the original.
  multi-frame files.
- `make verify` and `Tools/verify-menubar`: captures the top of each
  display with a camera housing and checks with pixels that the menu bar
  is #000000 apart from menu titles, status items and the island, that
  the corner fillets are dark and that the menu text is light at 4.5:1 or
  more. Prints PASS or FAIL and keeps the evidence in the ignored
  `build/verify/`. `--image` checks a saved capture; its tests use
  generated PNGs and run in `make test`.
