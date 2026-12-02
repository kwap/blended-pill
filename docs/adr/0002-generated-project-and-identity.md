# ADR 0002: Generated Xcode project and one identity file

Status: Accepted (2026-12-02)

## Context

- Several feature branches are developed in parallel. A committed
  `project.pbxproj` conflicts on almost every merge, because adding a file
  or changing a setting rewrites lines with generated IDs.
- The app name, bundle ID and team ID are not final (KICKOFF section 1).
  A rename must be a one-file change.
- XcodeGen writes its own defaults into the generated project at project
  level. These include `PRODUCT_NAME = $(TARGET_NAME)` and
  `SWIFT_VERSION = 5.0`.

## Decision

- The Xcode project is generated from `project.yml` with XcodeGen
  (`make generate`; `make build` runs it). `*.xcodeproj` is in
  `.gitignore`. Sources are added by folder, so new files need no spec
  change.
- Build settings live in `Config/*.xcconfig`, never in `project.yml`
  `settings:` blocks or in the Xcode UI. `Config/Shared.xcconfig` is
  attached at **target** level, so it overrides XcodeGen's project-level
  defaults (target xcconfig beats project settings in Xcode's order).
- The identity values live only in `Config/Identity.xcconfig`:
  `PRODUCT_NAME` (user-visible name, also the `.app` and executable name),
  `PRODUCT_BUNDLE_IDENTIFIER`, `DEVELOPMENT_TEAM`, `MARKETING_VERSION`,
  `CURRENT_PROJECT_VERSION` and the copyright line. `Shared.xcconfig`
  includes it.
- There is no Info.plist file. `GENERATE_INFOPLIST_FILE = YES` with
  `INFOPLIST_KEY_*` settings builds it from the xcconfig values.
- Code reads the identity at run time from the bundle (`AppIdentity` in
  the app target). The Makefile reads `PRODUCT_NAME` from the identity
  file to find the built app.
- Code identifiers are not identity and do not change on a rename: the
  target and scheme `BlendedPill`, the module `BlendedPill`
  (`PRODUCT_MODULE_NAME`, set so it does not follow `PRODUCT_NAME`), the
  package `IsletKit`.

## Consequences

- No project file conflicts. A branch that adds files touches only those
  files.
- After pulling, run `make generate` (or any `make build`) before opening
  the project in Xcode. Settings changed in the Xcode UI are lost on the
  next generation. Change the xcconfig instead.
- A rename is an edit of `Config/Identity.xcconfig`, plus the prose in
  the docs. Changing the bundle ID after a release orphans the old sandbox
  container, preferences and App Store record. Decide it before the first
  release.
- `PRODUCT_NAME` must stay a literal value (no `$(...)`), because the
  Makefile reads it with `sed`.
