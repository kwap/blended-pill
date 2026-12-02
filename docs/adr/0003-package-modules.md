# ADR 0003: IsletKit modules and dependency graph

Status: Accepted (2026-12-02)

## Context

- All logic must be unit-testable with `swift test`, without Xcode or a
  window server (KICKOFF sections 4 and 6).
- Up to three feature branches run in parallel, each owning one area. They
  should not have to edit the same manifest lines.
- KICKOFF section 4 proposes six modules: `DisplayGeometry`, `Overlay`,
  `WallpaperProcessing`, `WallpaperService`, `Coordinator`, `Settings`.

## Decision

- One local package, `Packages/IsletKit`, with the six modules as
  targets. They form a single library product, `IsletKit`, which the app
  target links.
- Dependency graph, declared in `Package.swift` (see Consequences for how
  it is enforced):
  - `DisplayGeometry`, `Settings`, `WallpaperProcessing`: no IsletKit
    dependencies.
  - `Overlay`, `WallpaperService`: `DisplayGeometry`.
  - `Coordinator`: all five.
- The app target imports only `Coordinator` and `Settings`. This is a
  convention checked in review, not by the build: the app links the whole
  `IsletKit` product, so it could import any module.
- Every module has a test target `<Module>Tests`, declared from the start,
  even when it only holds a placeholder file. Feature branches add tests
  without touching `Package.swift`.
- Swift tools version 6.2, Swift 6 language mode, and
  `.treatAllWarnings(as: .error)` on every target. There is no default
  actor isolation. AppKit-facing types are annotated `@MainActor`
  explicitly, and image processing stays off the main actor.
- System APIs sit behind protocols at the module edge. The live
  implementation lives in the same module, and tests use fakes.
- The skeleton holds one piece of real logic, `PixelRounding` in
  `DisplayGeometry` (points to covering pixel rows). It is the package's
  smoke test. The `display-geometry` item owns it from here.

## Consequences

- Each module builds and tests on its own.
- A wrong import between modules is not a compile error: the module is
  found in the shared build directory, and SwiftPM only warns ("'Overlay'
  is missing a dependency on 'Settings'"). The warning gate in
  `make test` and `make build` turns that into a failure. The warning
  appears only when the importing module is compiled, so an incremental
  build after the first can pass. A clean build, as the reviewer runs,
  always catches it.
- A wrong import in the app target is a review comment.
- One product keeps `project.yml` stable when modules change.
- The generic module names can clash with types. Do not declare a type
  with its module's name (for example `Settings` in `Settings`): Swift then
  cannot qualify names with the module. SwiftUI's `Settings` scene wins
  unqualified lookup in the app target, which is the intended reading
  there.
- Adding a module or a dependency edge needs an update to this ADR and
  to `docs/ARCHITECTURE.md`.
