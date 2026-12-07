# ADR 0005: Sandbox, entitlements, signing and privacy manifest

Status: Accepted (2026-12-02)

## Context

- One app target ships in two ways: the Mac App Store, and a Developer
  ID signed, notarized DMG on GitHub (KICKOFF section 1). Both need the
  App Sandbox to behave the same.
- The user picks wallpapers with `NSOpenPanel`. Processed wallpapers go
  into the app container. The spike used an extra Pictures read-write
  entitlement only as a fallback for its own tests.
- The Team ID is not known yet, and no real signing identity may be used
  before the user provides one.
- The App Store requires a privacy manifest that declares any
  required-reason APIs the app uses.

## Decision

- **Entitlements** (`Config/BlendedPill.entitlements`): only
  `com.apple.security.app-sandbox` and
  `com.apple.security.files.user-selected.read-only`. No network, no
  Pictures folder, no Apple Events. A new entitlement needs an update to
  this ADR, with the reason.
- **Security-scoped bookmarks need no extra entitlement**
  (checked 2026-12-02, macOS 27.2.1). `com.apple.security.files.bookmarks.app-scope`
  is not added. The `Settings` module creates read-only bookmarks
  (`.withSecurityScope`, `.securityScopeAllowOnlyReadAccess`), which
  `user-selected.read-only` allows. Evidence:
  - An ad-hoc signed, sandboxed probe tool with the app's two
    entitlements created bookmarks to a file in its container and to a
    system file. A second launch resolved the bookmark, started access
    and read the file.
  - The same probe with `app-sandbox` only failed to create a bookmark
    (Cocoa error 256, "ScopedBookmarksAgent did not return error domain
    during creation").
  - Apple's "Accessing files from the macOS App Sandbox" asks only for
    the user-selected entitlement. Apple DTS (developer forums thread
    798402, August 2025) says the user-selected entitlements are accepted
    in place of `app-scope`, which is meant for helper processes that
    never show an open panel.
  - Not covered: a file outside the container, picked in a real open
    panel, resolved after a relaunch. That needs a person and is part of
    the manual test matrix once the settings UI exists.
- **Hardened runtime** is on (`ENABLE_HARDENED_RUNTIME = YES`), as
  notarization requires.
- **Local builds are ad-hoc signed** (`CODE_SIGN_STYLE = Manual`,
  `CODE_SIGN_IDENTITY = -`), which needs no team. The sandbox still
  applies. As measured on this scaffold:
  - **Debug:** Xcode turns the hardened runtime off ("Disabling hardened
    runtime with ad-hoc codesigning").
  - **Release:** the hardened runtime stays on (`codesign -dv` shows
    `flags=0x10002(adhoc,runtime)`).
  - **Both** carry `com.apple.security.get-task-allow`, which Xcode
    injects into ad-hoc and development signatures. Notarization and App
    Review reject it. The archive targets must sign without it, and must
    check with `codesign -d --entitlements -` that it is gone.
- **Distribution signing** is done by `make archive-mas` (Apple
  Distribution) and `make archive-direct` (Developer ID Application, then
  notarization and a DMG). These are Phase 4 work. Until then they fail
  with a clear message. They take the team from `DEVELOPMENT_TEAM` in
  `Config/Identity.xcconfig`.
- Amended 2026-12-03 (release prep): the archive targets run
  `Tools/archive`, with its self-test in `Tools/tests/archive-test`.
  - **Credentials**: `TEAM_ID` (default: `DEVELOPMENT_TEAM`) and, for the
    DMG, `NOTARY_PROFILE`, the name of a `notarytool` keychain profile.
    When one is missing or malformed the target stops with exit status 2
    and says how to provide it, before anything is built. The script
    never reads the keychain itself.
  - **Signing**: Xcode's automatic signing with
    `-allowProvisioningUpdates`. The archive is signed for development
    with the team; `xcodebuild -exportArchive` re-signs it with method
    `app-store-connect` (a `.pkg`) or `developer-id`, signing style
    automatic, destination `export`. This needs the fewest steps from
    the owner: with the account signed in to Xcode, it creates the
    certificates and the Mac App Store profile, and no profile names
    live in the repository.
  - **`get-task-allow`**: the archive is built with
    `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO`, and the shipped app is
    checked for it.
  - **Checks** on the app that ships (for the Mac App Store, the app
    expanded from the `.pkg`): `codesign --verify --deep --strict`;
    hardened runtime; Developer ID Application with a secure timestamp,
    or Apple Distribution with an embedded provisioning profile and the
    application identifier `<team>.<bundle ID>`; the team; the
    entitlements are exactly those of `Config/BlendedPill.entitlements`
    (no other `com.apple.security.*` key, no `get-task-allow`);
    `Tools/check-private-api --binary` (ADR 0004).
  - **DMG**: the app and a link to `/Applications` in a compressed
    image, signed with the app's Developer ID identity (amended
    2026-12-03: named by the SHA-1 of the app's leaf certificate, read
    with `codesign --display --extract-certificates`, because the
    certificate's name can match an old and a renewed certificate). This
    needs that Developer ID Application certificate with its private key
    in the signing Mac's keychain; a cloud-managed certificate that Xcode
    used for the export has no local key, and the step then stops with
    how to get one. Only the Account Holder can create it. Notarized once
    as the outer container (`notarytool submit --wait`), stapled,
    validated, and assessed by Gatekeeper (`spctl`, "Notarized Developer
    ID"). The app inside is not stapled on its own: Gatekeeper finds its
    ticket online. That saves a second submission, but a copy of the app
    first opened offline cannot be checked.
  - **Uploading** stays with the owner (Organizer or Transporter).
  - **Output**: real runs write to `dist/<mas|direct>/<time>/`, which
    git ignores and `make clean` keeps, because the archive holds the
    debug symbols needed for crash reports of that release. Dry runs
    write to `build/archive/dry-run/`, which `make clean` deletes.
  - **Dry run** (`DRY_RUN=1`): the same archive, ad-hoc signed, the same
    checks for an ad-hoc signature, and an unsigned DMG; no
    credentials. Measured on 2026-12-03 (Xcode 27.2): the archived app
    is arm64 only, `flags=0x10002(adhoc,runtime)`, with exactly the two
    entitlements and no `get-task-allow`. The same checks on a Debug
    build fail, as they should: hardened runtime off and
    `get-task-allow` present.
  - **Not verified**: real signing, export, notarization and Gatekeeper,
    for lack of a team. The first real run is part of `docs/TESTING.md`
    (section J).
- **Privacy manifest** (`Config/PrivacyInfo.xcprivacy`, copied into the
  app's resources):
  - No tracking, no tracking domains, no collected data.
  - Required-reason API `NSPrivacyAccessedAPICategoryUserDefaults` with
    reason `CA92.1` (the app reads and writes its own defaults), which the
    `Settings` module will use.
  - Whoever first uses another required-reason API updates the manifest
    in the same branch. For example, reading file timestamps of cached
    wallpapers in the container needs `NSPrivacyAccessedAPICategoryFileTimestamp`
    with `C617.1`; for user-selected files it is `3B52.1`.
  - Amended 2026-12-03: `NSPrivacyAccessedAPICategoryFileTimestamp` with
    `3B52.1` is declared. The bake queue reads the size and modification
    date of a wallpaper file that failed to bake because of the file
    itself, under the user's grant, to retry only once it changed
    (ADR 0007, decision 6).

## Consequences

- The same build runs sandboxed everywhere, so sandbox problems show up
  in development, not in App Review.
- Hardened-runtime problems show up only in Release builds
  (`make build CONFIGURATION=Release`), not in Debug.
- Reading Apple's own wallpaper assets is impossible from the sandbox.
  That is accepted (overlay only for those, see ADR 0001).
- Before Phase 4, someone has to supply the Team ID, the certificates and
  a `notarytool` keychain profile (KICKOFF section 7).
