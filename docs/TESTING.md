# Testing

How Blended Pill is tested: the automated gate, line coverage, the
screenshot check, and a short check on a real Mac.

## Automated checks

| Command | What it checks |
| --- | --- |
| `make lint` | SwiftLint, `swift format lint`, private API source scan |
| `make test` | IsletKit tests (Swift Testing), the self-tests of `Tools/check-private-api`, `Tools/archive` and `verify-menubar` |
| `make build` | App build with no warnings, String Catalogs up to date, private API scan of the binary |
| `make coverage` | IsletKit line coverage (below) |
| `make verify` | Screenshot check of the menu bar on the live screen (below) |
| `make archive-direct DRY_RUN=1`, `make archive-mas DRY_RUN=1` | Release archive, ad-hoc signed, with the distribution checks: signature, hardened runtime, entitlements without `get-task-allow`, private API scan; plus an unsigned DMG |

### Coverage

The goal is at least 80 % line coverage of IsletKit (KICKOFF section 8).
`make coverage` runs `swift test --enable-code-coverage` and reports the
lines of `Packages/IsletKit/Sources` over all six test bundles; tests and
dependencies are left out. The full report goes to `build/coverage.txt`.

Measured on 2026-12-03 (branch `feat/release-prep` with `main` at
`220b9d3` merged), Xcode 27.2:

| Module | Lines | Not run | Line coverage |
| --- | ---: | ---: | ---: |
| `Coordinator` | 1337 | 113 | 91.5 % |
| `DisplayGeometry` | 178 | 37 | 79.2 % |
| `Overlay` | 84 | 15 | 82.1 % |
| `Settings` | 233 | 16 | 93.1 % |
| `WallpaperProcessing` | 547 | 29 | 94.7 % |
| `WallpaperService` | 409 | 48 | 88.3 % |
| **IsletKit** | **2788** | **258** | **90.8 %** |

Most lines not run are the live adapters that talk to the system and
are replaced by fakes in the tests: `SystemDisplays` (`NSScreen`),
`SystemEvents` (notifications), `BlackoutCoordinator+Live`, the window
parts of `SystemOverlayWindow`, `SystemDesktopImages` (`NSWorkspace`),
`FileAccess` and `SystemLoginItem` (`SMAppService`). The check on the Mac
below covers some of them.

### Screenshot check: `make verify`

`make verify` runs `Tools/verify-menubar`. It captures the top of each
display with a camera housing and checks the pixels:

- **Strip**: the menu bar rows are #000000 apart from menu titles, status
  items and the island.
- **Corners**: the inner 15 pt of each corner fillet, next to the screen
  corner, must be dark. The rest of the fillet is measured but not
  checked, because a maximized window's own rounded corner (about
  16.6 pt on macOS 27.2.1) may cover it. When the rest is not dark, the
  report says so, for example `left: inner 15 pt 100.0 % dark, rest of
  the fillet 38.0 % dark, not checked (a window's corner may cover it)`.
  So a fill smaller than `--fillet-radius` is no longer caught if it is
  at least about 14 pt (at 2x; the check leaves out one pixel at the
  inner arc). A desktop icon in the screen corner, or a window with a
  corner below about 15 pt, fails the check.
- **Text**: the menu titles left of the island are light, with a
  contrast of at least 4.5:1. Keep an app with menus frontmost (Finder
  is fine).

It prints PASS or FAIL and keeps the captures and the report in
`build/verify/<time>/`. Never commit them: the menu bar shows app names
and status items. It stops with exit status 2 when the screen is locked
or the terminal lacks Screen Recording permission (System Settings ›
Privacy & Security › Screen & System Audio Recording).

Options: `Tools/verify-menubar --fillet-radius 40` when the corner radius
is not 28 pt (0 skips the corner check), `--all` to check displays
without a camera housing too.

## Check on the Mac

About 15 minutes, for what only a real screen can show. It needs no new
macOS permission: a person clicks, and each result is read with
`Tools/wallpaper-info` (read-only) and `make verify`. Claude can run it
with you, one step at a time.

Before you start, note your wallpaper in System Settings › Wallpaper so
you can choose it again. Put a **copy** of a bright picture in a new
folder. Build with `make build`, open the app, and stay on one Space.

| Step | Do | Expect |
| --- | --- | --- |
| 1 | In Finder, Control-click the copy and choose Set Desktop Picture. | `Tools/wallpaper-info` shows `scaling: 3` and `clipping: 1` (Fill Screen). A grey bar with dark text is normal here. |
| 2 | Pill icon › Review Problems… › Allow Access to File…, and choose the copy. | `Tools/wallpaper-info` names a file in `Baked Wallpapers`. `make verify` passes. |
| 3 | Look at the bare desktop and the island. Then pill icon › Black Menu Bar, to turn it off. | No line under the bar. When off, the copy is back with the same placement and fill color. |
| 4 | Turn it on again. Then run `kill -9 $(pgrep -x "Blended Pill")` and open the app. | The bar turns black without asking for the file, and stays black after the force-quit and the restart. |
| 5 | Pill icon › Quit Blended Pill. | The copy is back, as in step 3. |
| 6 | Choose your own wallpaper again. | It is as you noted it. |

Last run: 2026-12-07, macOS 27.2.1, all steps passed (`docs/PROGRESS.md`).

### If a wallpaper does not come back

Open the app, turn the effect off and visit each Space. Failing that,
choose the wallpaper again in System Settings. The app records what it
replaced in `wallpaper-ledger.json`, under
`~/Library/Containers/io.kwap.blendedPill/Data/Library/Application Support/io.kwap.blendedPill/`.
Do not delete `Baked Wallpapers/` there while a Space may still show one.

## Not checked on a real screen yet

- **Dynamic wallpapers** baked by the app: frames keep switching by
  appearance, time and sun, with the black bar on each ([ADR 0001](adr/0001-blackout-strategy.md#open-points-still-to-verify)).
- **Apple video wallpapers**, and rotating picture folders.
- **Spaces**: other Spaces get their original back when visited
  ([ADR 0007](adr/0007-coordinator-policy.md)).
- **System states**: sleep and wake, lock screen, full screen, Stage
  Manager, auto-hidden menu bar, Reduce Transparency, Increase Contrast.
- **Log out and restart** restore the wallpaper (ADR 0007).
- **Open at login** and how macOS shows the app icon ([ADR 0009](adr/0009-first-run-and-launch-at-login.md)).
- **Windows**: the welcome window at large text sizes, VoiceOver labels
  ([ADR 0008](adr/0008-menu-and-settings-ui.md)).
- **Hardware**: external displays and Macs with a notch.
- **Idle cost** in Activity Monitor: energy, wake-ups, memory.

## Release builds

These need the owner's certificates ([APP_STORE.md](APP_STORE.md),
[ADR 0005](adr/0005-sandbox-signing-privacy.md)).

1. `make archive-direct DRY_RUN=1`: checks pass, unsigned DMG.
2. `make archive-direct TEAM_ID=<Team ID> NOTARY_PROFILE=<profile>`:
   signed and notarized DMG in `dist/direct/<time>/`. Downloaded on
   another account, it opens without an unidentified developer warning.
3. `make archive-mas TEAM_ID=<Team ID>`, then Organizer › Validate App.
