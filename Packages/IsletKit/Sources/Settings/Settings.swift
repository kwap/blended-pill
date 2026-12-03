// Settings: persisted preferences (enabled, which displays, corner radius,
// safety margin, first run), security-scoped bookmarks to the wallpaper
// the user picked for each display, and launch at login. Foundation and
// Observation; ServiceManagement only in `SystemLoginItem`.
//
// - `Preferences`: a Sendable snapshot whose values are always in range.
//   The effect is off until the user turns it on (ADR 0009).
// - `PreferencesModel`: the observable, main-actor owner that SwiftUI binds
//   to. It writes through a `KeyValueStore` (UserDefaults live, in memory in
//   tests and previews). `isFirstRun` and `finishFirstRun(turningOn:)` gate
//   the first-run window.
// - `SecurityScopedBookmarks`: the system bookmark calls behind a protocol,
//   plus `withAccess`, which balances start and stop and refreshes stale
//   bookmarks.
// - `LoginItemModel`: the "Open at login" switch over `LoginItemService`
//   (`SMAppService.mainApp` live). It changes the login item only when the
//   user asks.
//
// See docs/ARCHITECTURE.md, docs/adr/0005-sandbox-signing-privacy.md and
// docs/adr/0009-first-run-and-launch-at-login.md.
