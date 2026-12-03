// Coordinator: the policy. For each screen it decides overlay, baked
// wallpaper, or both, applies the user's corner radius and safety margin,
// and keeps that true as screens, Spaces, appearance, wake and preferences
// change. It reacts to notifications only (no polling), coalesces bursts,
// bakes one wallpaper at a time off the main actor, and restores the
// originals when the effect is turned off, the app quits, or a crash left
// a baked wallpaper behind.
//
// - `BlackoutCoordinator`: the main-actor owner the app starts and stops,
//   with an observable `CoordinatorStatus` for the UI.
// - `DisplayPlan` and `WallpaperDecision`: the pure rules, per screen and
//   per wallpaper.
// - `DisplayPass`: one pass over the planned screens' wallpapers.
// - `PassScheduler`: merges a burst of events into one pass.
// - `BakeQueue`: one bake at a time, with results and failures per run.
// - `BookmarkFileAccess`: file access through the bookmarks in Settings.
// - `SystemEventSource` / `SystemEventObserver`: the notifications.
// - `WallpaperBaking`: the baker behind a protocol, so tests use a fake.
// - `StatusText` and `DisplayText`: the status in plain language for the
//   menu and the Settings window. The English text lives in this module's
//   String Catalog (`Resources/Localizable.xcstrings`).
//
// See docs/ARCHITECTURE.md and docs/adr/0007-coordinator-policy.md.
