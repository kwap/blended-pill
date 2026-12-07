# ADR 0009: First run, launch at login and the app icon

Status: Accepted (2026-12-03)

## Context

- Backlog items `onboarding` and `launch-at-login` (KICKOFF requirement
  7: "Launch at login via `SMAppService`"), and an app icon, which App
  Store validation requires.
- Until now `Preferences.isEnabled` defaulted to `true`, and the app
  starts the coordinator as soon as launching finishes
  (`applicationDidFinishLaunching(_:)`, ADR 0007 decision 9). So the
  very first launch baked and replaced wallpapers before the user had
  read anything about what the app does.
- The coordinator must start at every launch: its first pass is the
  crash recovery, which restores the originals a crashed run left baked.
- `SMAppService.mainApp` keeps the login item's state in the system. The
  user can change it in System Settings at any time, and macOS sends no
  notification. `register()` may leave it waiting for the user's
  approval (`requiresApproval`).
- The app target holds no logic (ARCHITECTURE). System APIs sit behind
  protocols so the logic is tested with fakes. The app imports only
  `Coordinator` and `Settings`.

## Decision

1. **The effect is off until the user turns it on.**
   `Preferences.isEnabled` defaults to `false`. The launch order stays:
   the coordinator starts first, and its first pass, with the effect off,
   only restores what the ledger records (nothing on a new install). It
   shows no overlay, bakes nothing and sets no wallpaper. The only ways
   to turn the effect on are the first-run window's button and the
   existing switches (menu, Settings), all explicit user actions.
   An install that never stored the switch (any build before this one)
   reads the new default, so its next launch restores its originals; the
   user turns the effect on again.
2. **First-run window** (`WelcomeWindowController`, `WelcomeView`), shown
   after `start()` while `PreferencesModel.isFirstRun`
   (`!hasCompletedFirstRun`). It says what the app does; that a copy of
   the user's own Fill Screen picture gets the black bar and is shown
   instead; that turning the effect off or quitting restores the
   original on the visible Space only, and other Spaces when next visited;
   which wallpapers get the overlay only and that the menu bar text may
   turn dark over them; and how to allow access to a wallpaper file.
   It offers "Open at login", off on a new install.
   - "Turn On Black Menu Bar" calls `finishFirstRun(turningOn: true)`:
     the effect goes on and the first run ends, in one change, so the
     coordinator runs one pass.
   - "Not Now", "Done" and closing the window call
     `finishFirstRun(turningOn: false)`: the first run ends and the
     effect stays as it is. It never turns the effect off, because the
     user may have turned it on from the menu meanwhile; the window then
     shows "Done" and says the effect is on.
   - The window does not come back once the first run ended. Quitting
     before that shows it again at the next launch. Opening the app again
     shows it while it is open, otherwise Settings.
3. **Launch at login in `Settings`**, without changing the module graph:
   - `LoginItemService` is the protocol; `SystemLoginItem` wraps
     `SMAppService.mainApp` (the only ServiceManagement code).
     `LoginItemStatus` mirrors `SMAppService.Status`; an unknown future
     status counts as `notFound` (switch off; turning it on asks again).
   - `LoginItemModel` (`@MainActor`, `@Observable`) drives the "Open at
     login" switch in Settings › General and the first-run window. It
     reads the status when created and on `refresh()`, and calls
     `register()` or `unregister()` only from `setOn(_:)`, which only the
     switch calls. It never registers on its own. The state is not copied
     into the preferences, so it cannot drift from System Settings.
   - The switch is on for `enabled` and `requiresApproval`. While macOS
     waits for approval, the controls say so and offer "Open Login Items
     Settings…" (`SMAppService.openSystemSettingsLoginItems()`). A
     `register()` error that leaves `requiresApproval` is not shown as a
     failure; any other error is shown in the system's words.
   - `refresh()` runs when the Settings or first-run window is shown and
     when the app becomes active (`applicationDidBecomeActive(_:)`), for
     example when the user comes back from System Settings. No polling.
4. **App icon** in `App/Assets.xcassets/AppIcon.appiconset`, set with
   `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`. The ten PNGs (16 to
   512 pt at 1x and 2x) are drawn by `Tools/make-app-icon.swift` and
   committed, so a build never runs the script. The drawing follows the
   macOS icon grid (an 824 px rounded square on 1024 px): the top of a
   screen with the app on. A black menu bar hides the camera housing,
   which only a faint blue tint around it gives away; below it the
   wallpaper with the rounded corners the app draws under the bar; and a
   hairline edge that keeps the black top visible on dark backgrounds.
   The wallpaper is the website demo's in a simpler form: a sky from
   blue to magenta over two dark ridges, in Tokyo Night ("night")
   colours. The website (`index.html`, hero and favicon) shows the same
   icon in SVG.

## Consequences

- A new install changes nothing on screen until the user agrees, at the
  cost of one click. A user who closes the window without reading it has
  the effect off and turns it on from the menu.
- Tests: `SettingsTests` cover the default, the first-run decisions and
  every login item state and change with a fake service, and the
  `SMAppService.Status` mapping. `CoordinatorTests` check that a new
  install neither bakes, sets a wallpaper nor shows an overlay, through
  every event, until the effect is turned on. The tests never call the
  real `SMAppService`.
- Not verified on a real Mac yet (`docs/TESTING.md`): the first-run
  window's layout and activation at the first launch, `SMAppService`
  with the sandboxed, ad-hoc signed debug build (registering may need
  the app in `/Applications` or a signed build), the approval flow in
  System Settings, and how macOS 27 shows an asset catalog icon (it may
  draw icons that predate Icon Composer inside a system frame). An Icon
  Composer icon can replace the asset catalog later.
- The icon PNGs are generated files in the repository; they change only
  together with the script.
