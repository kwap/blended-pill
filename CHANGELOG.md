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
