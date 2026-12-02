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
| `App/` | Thin app target: entry point, menu bar extra, settings scene, wiring. No logic. |
| `Packages/IsletKit/` | Local Swift package with all logic, tested with `swift test`. |
| `Config/` | `Identity.xcconfig` (name, bundle ID, team, version: the only place), `Shared.xcconfig`, entitlements, privacy manifest. |
| `Tools/` | `check-private-api` (and later `verify-menubar`), with self-tests in `Tools/tests/`. |
| `docs/` | This file, ADRs, progress log, kickoff brief. |
| `project.yml` | XcodeGen spec. The `.xcodeproj` is generated and never committed. |
| `Makefile` | `bootstrap`, `generate`, `build`, `test`, `lint`, `format`, `verify`, `archive-mas`, `archive-direct`, `clean`. |

## Modules

IsletKit has one library product, `IsletKit`, made of six modules. Each
module has a test target of the same name plus `Tests`. All of them exist
from the start, so feature branches do not edit `Package.swift`.

| Module | Responsibility | Depends on | System frameworks | Isolation |
| --- | --- | --- | --- | --- |
| `DisplayGeometry` | Which screens have a camera housing. Menu bar height per screen. The strip and corner fillets in points and pixels, as one `CGPath` that the overlay draws. `WallpaperProcessing` may not import this module, so baking draws the same shape from its own copy, in image pixels. Stable display IDs for persisting. | nothing | CoreGraphics. AppKit and ColorSync (display UUID) only in the `NSScreen` adapter. | Sendable values; adapter `@MainActor` |
| `Settings` | Persisted preferences and security-scoped bookmarks. | nothing | Foundation, Observation | Sendable values; observable model `@MainActor` |
| `WallpaperProcessing` | Read, composite and write static JPEG, PNG and HEIC and dynamic HEIC (`WallpaperBaker`). Keep the format, frame count, primary index, color space, bit depth, orientation and metadata, including the `apple_desktop` XMP. Cache output by source hash and parameters. | nothing | ImageIO, CoreGraphics, CryptoKit (SHA-256) | Not main-actor (`@concurrent`); Sendable inputs and outputs |
| `WallpaperService` | Protocol over the `NSWorkspace` desktop image API. Get and set the wallpaper per display, classify wallpapers (image, processed, placeholder, system asset, video, unsupported, unreadable), record originals in a ledger and restore them (see [Wallpaper ledger](#wallpaper-ledger)). | `DisplayGeometry` | AppKit (`NSWorkspace`, `NSScreen`) only in the `SystemDesktopImages` adapter; UniformTypeIdentifiers | `@MainActor` |
| `Overlay` | One black window per screen that paints the `BlackoutShape`, and a controller that creates, moves and closes them to match the wanted shapes. | `DisplayGeometry` | AppKit | `@MainActor` |
| `Coordinator` | Policy: for each screen, choose overlay, baked wallpaper, or both. React to notifications and recover after a crash. | all five above | AppKit notifications | `@MainActor` |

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
  hands them to `Coordinator`, and binds the SwiftUI views to `Settings`.
- **System APIs sit behind protocols** at the module edge: `NSScreen`,
  `NSWorkspace`, `NSWindow` creation, `UserDefaults`,
  `NotificationCenter`. The protocol and its live implementation live in
  the module. Tests use fakes, so policy and geometry are tested without a
  window server.
- **Public API only.** `Tools/check-private-api` is a heuristic guard for
  the obvious routes, not an adversarial one. Review catches the rest
  ([ADR 0004](adr/0004-quality-gates.md)).
- **Do not declare a type named after its module** (for example `Settings`
  in `Settings`). Swift then cannot qualify names with the module. Note
  that SwiftUI's `Settings` scene wins unqualified lookup in the app target.

## Runtime flow

1. **Launch.** The app wires the live services into `Coordinator`. If a
   previous run died while a baked wallpaper was set, the coordinator first
   restores the recorded originals.
2. **Apply.** For each screen that qualifies (camera housing by default,
   all screens as an option):
   - Compute the strip and corner fills from `DisplayGeometry`.
   - Show the overlay window.
   - If the wallpaper is a plain image file, bake it in the background
     (`WallpaperProcessing`), then set it on the main actor
     (`WallpaperService`). Remember the original first.
3. **React, never poll.** Re-apply on
   `NSApplication.didChangeScreenParametersNotification`, active Space
   changes, wake, and appearance changes. A public signal for wallpaper
   changes is an open question for the coordinator item. There are no
   timers.
4. **Disable or quit.** Remove the overlays and restore every original
   wallpaper that was replaced, on the Space each display shows. Other
   Spaces are restored when they become visible (see below).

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
  recorded URL; the bookmark only grants access.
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
- **Processed files with an entry are never deleted**, for example when
  trimming a cache: a Space that is not visible may still show one.
- **One processed file per original and options.** Processing must give
  each original file and options pair its own file name, for example by
  putting the options in the cache key.
- **Spaces.** `NSWorkspace` reads and sets the wallpaper of the current
  Space only. Entries are therefore never removed after a restore, and
  the coordinator must call `restore(_:)` for a display whenever another
  Space becomes visible while the effect is off, and on screen changes for
  displays that come back. A Space nobody visits while the app runs keeps
  the baked wallpaper. If the same processed file would replace the same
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
- The goal is at least 80 % line coverage of IsletKit
  (`swift test --enable-code-coverage`). Tests must be fast and
  deterministic, with no sleeps.
- The app target has no logic and so no unit tests. On-screen behavior is
  checked by `Tools/verify-menubar` (backlog item `verify-tooling`) and by
  the manual matrix in `docs/TESTING.md` (Phase 4).
- `Tools/tests/` holds the self-tests of the repository tools. `make test`
  runs them.

## Build and quality gates

- `make lint test build` is the gate for every branch
  ([ADR 0004](adr/0004-quality-gates.md)):
  - `lint`: SwiftLint `--strict`, `swift format lint --strict`, and the
    private API source scan.
  - `test`: `swift test`, failing on any warning, plus the tool
    self-tests.
  - `build`: XcodeGen, then `xcodebuild`, failing on any warning, then
    the private API scan of the built app.
- The project is generated from `project.yml`. Build settings live in
  `Config/*.xcconfig`, never in the Xcode UI
  ([ADR 0002](adr/0002-generated-project-and-identity.md)).
- Local builds are ad-hoc signed and sandboxed. Distribution signing is
  Phase 4 ([ADR 0005](adr/0005-sandbox-signing-privacy.md)).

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
    3 rows past the menu bar. A 16 px line is not enough from about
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
- The scaffold's status item is hosted by the system `MenuBarAgent`
  process: its log shows "Creating status item ... isAllowed: true" for the
  app, and the app owns no window in `CGWindowListCopyWindowInfo`. (Some
  other apps' status items still show up as their own layer 25 windows.)
  Screenshot tooling should not look for a status item window owned by the
  app.
