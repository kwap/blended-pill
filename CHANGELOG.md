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
  multi-frame files.
