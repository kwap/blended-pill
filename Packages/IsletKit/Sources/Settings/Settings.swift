// Settings: persisted preferences (enabled, which displays, corner radius,
// safety margin, first run) and security-scoped bookmarks to the wallpaper
// the user picked for each display. Foundation and Observation only.
//
// - `Preferences`: a Sendable snapshot whose values are always in range.
// - `PreferencesModel`: the observable, main-actor owner that SwiftUI binds
//   to. It writes through a `KeyValueStore` (UserDefaults live, in memory in
//   tests and previews).
// - `SecurityScopedBookmarks`: the system bookmark calls behind a protocol,
//   plus `withAccess`, which balances start and stop and refreshes stale
//   bookmarks.
//
// See docs/ARCHITECTURE.md and docs/adr/0005-sandbox-signing-privacy.md.
