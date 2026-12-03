# ADR 0004: Quality gates: lint, format, warnings, private API scan

Status: Accepted (2026-12-02)

## Context

- `main` must always build and pass tests. Every branch runs
  `make lint test build` before review (KICKOFF section 6).
- No compiler warnings are allowed (KICKOFF section 8).
- The app must use public APIs only and pass App Review (KICKOFF
  requirement 4). The kickoff asks for a scan of the built binary in
  `make lint`.
- Formatting and lint tools disagree on some rules unless one owns
  formatting.

## Decision

- **Formatting** is owned by the toolchain's `swift format`
  (`.swift-format`: 4 spaces, 120 columns, ordered imports, no force
  unwrap or force try, triple-slash doc comments, validated parameter
  docs). `make format` rewrites, and `make lint` checks with `--strict`.
- **SwiftLint** (`.swiftlint.yml`) runs with `--strict`, so any warning
  fails. Rules that fight `swift format` (`opening_brace`,
  `trailing_comma`) are off. Opt-in rules include `missing_docs` (every
  public declaration has a DocC comment), `force_unwrapping`,
  `accessibility_label_for_image`, and a `no_print` custom rule for
  shipping code.
- **Warnings fail the build** in three layers:
  - `SWIFT_TREAT_WARNINGS_AS_ERRORS` and `GCC_TREAT_WARNINGS_AS_ERRORS`
    in the app target.
  - `.treatAllWarnings(as: .error)` in the package.
  - The Makefile fails `build` and `test` when the xcodebuild or
    `swift test` log holds any warning line. This catches linker, package
    manifest and build-system warnings that the compiler flags miss.
- **`Tools/check-private-api`** runs in two modes:
  - `--sources` (in `make lint`) scans `App/` and the package sources for:
    - Dynamic symbol lookup: `dlopen`, `dlsym`,
      `CFBundleGetFunctionPointerForName`,
      `CFBundleGetFunctionPointersForNames`, `CFBundleGetDataPointerForName`,
      `CFBundleGetDataPointersForNames`.
    - Lookup by name: `NSClassFromString`, `NSSelectorFromString`,
      `NSProtocolFromString`, `objc_lookUpClass`, `objc_getClass`,
      `objc_getRequiredClass`, `objc_getProtocol`, `sel_registerName`,
      `sel_getUid`, `classNamed(`.
    - Any `Selector(...)` or `Selector.init(...)` call, including the
      `Selector(("..."))` form that silences the compiler's warning and
      `Selector.init(stringLiteral:)`. `#selector` is allowed.
    - Swizzling, `@_silgen_name`, `PrivateFrameworks` paths, private
      CoreGraphics/SkyLight calls (`CGS*`, `SLS*`), and key-value access to
      `_`-prefixed keys.
  - `--binary` (at the end of `make build`) scans every Mach-O file in the
    built app:
    - `otool -L` for private frameworks.
    - `nm -u` for the C and Objective-C functions above, plus every Swift
      `Selector` initializer (`_$s10ObjectiveC8SelectorV…cfC`, for example
      `init(_: String)` and `init(stringLiteral:)`). `Selector("...")` calls
      one at both `-Onone` and `-O`. `#selector` only references the type
      metadata (`…SelectorVN`), so it passes.
    - `strings` for private framework paths and for the `classNamed:`
      selector name. Objective-C methods leave no undefined symbol, only
      their selector name.
  - Lint must not depend on a prior build, which is why the binary half
    runs after the build instead of in `make lint`.
  - In Debug builds, Xcode generates a stub executable that loads
    `<app>.debug.dylib` with `dlopen` (`ENABLE_DEBUG_DYLIB`). The checker
    skips that stub and scans the dylib, which holds the app's code.
    Release builds have no stub and are scanned whole.
  - A source line with `check-private-api: allow` is skipped. Use it only
    with a reason a reviewer can verify.
  - `Tools/tests/check-private-api-test` (in `make test`) builds fixtures
    (source files, C and Swift binaries, fake app bundles) and checks every
    rule, plus lookalikes that must pass. A checker that always passes
    fails 48 of its 50 cases.
  - The checker is a **heuristic guard, not an adversarial one**. It
    catches honest mistakes and the usual routes. Deliberate obfuscation,
    such as building names from pieces or calling through other public
    entry points, gets past it. Review has to catch that. Do not keep
    extending the rules to chase bypasses.
- No CI service yet. There is no remote; the gate runs locally.
- Amended 2026-12-03: `make build` also fails when a String Catalog
  misses a string the code uses or keeps one it does not; `make strings`
  updates them (ADR 0008, decision 8).

## Consequences

- A branch that is green locally is green for the reviewer. There is no
  second configuration to drift.
- The private API scan is a heuristic tripwire, not proof that no private
  API is used. Reviewers still check for private selectors, obfuscated
  lookups and undocumented behavior.
- The archive targets (Phase 4) must run `check-private-api --binary` on
  the archived app too, since that is the binary that ships.
- `make build` checks the configuration it built (Debug by default,
  `CONFIGURATION=Release` for Release).
