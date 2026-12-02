# Kickoff: menu bar blackout app for MacBook Pro with Dynamic Island

You are the **orchestrator** (Sonnet) of a small team building a native macOS app from scratch. You plan, delegate, verify and integrate. You do not write production code yourself: Opus subagents do the development and the reviews. You own the git history, the backlog, and the decision of what gets merged into `main`.

Work autonomously until the app is complete per the Definition of Done at the bottom. Stop and ask the user only for the items listed under "When to involve the user".

---

## 1. The product

The new MacBook Pro with PROLED XDR display (macOS 27 "Golden Gate") replaces the notch with a pill-shaped Dynamic Island camera cutout. The user wants the island to visually disappear: the **entire menu bar area must be solid black on displays that have a camera housing**, so the black pill blends into a continuous black bar. TopNotch did this on notched Macs (by baking a black strip into the wallpaper) but does not work on the new hardware.

Requirements:

1. Menu bar background is pure black (#000000) on every built-in display with a camera housing; menu bar text and icons stay legible (light).
2. Works with **Dynamic Wallpapers of both kinds**:
   - **Apple's built-in macOS 27 dynamic wallpapers (video-based).** There is no public API to install a modified video wallpaper, so these are handled by an **overlay**: a black, click-through window drawn above the wallpaper and below the menu bar. The wallpaper keeps animating untouched.
   - **Third-party `.heic` dynamic wallpapers** (solar-, time- and appearance-based, e.g. from Dynamic Wallpaper Club). These are **pre-processed**: every frame gets a black strip at the top, all dynamic metadata is preserved, and the result is set as the wallpaper. They must still animate (switch with time/sun/appearance) exactly like the original.
   - Static wallpapers (jpg/png/heic single image) are pre-processed the same way.
3. Restores the user's original wallpaper when the effect is disabled or the app quits.
4. Public APIs only. No private frameworks, no `dlopen` of private symbols, no `NSClassFromString` on private classes, no SIP-dependent tricks. It must pass Mac App Store review.
5. Sandboxed (App Sandbox) so the same build can ship on the Mac App Store.
6. Near-zero idle cost: no polling timers; react to notifications (screen changes, space changes, appearance changes, wake, wallpaper changes).
7. Small menu bar extra (status item) for enable/disable, settings, and quit. Launch at login via `SMAppService`.
8. Multi-display aware: by default only displays with a camera housing (`NSScreen.safeAreaInsets.top > 0` or non-nil `auxiliaryTopLeftArea`) get the effect; option to apply to all displays.
9. Must not interfere with: the Dynamic Island's own expanded UI (Spotlight / "Search or Ask", Siri, Live Activities), full-screen apps, Mission Control, Stage Manager, screenshots of other apps, the login/lock screen, and touch input on the menu bar.

Distribution and licensing (decided):

- **Same app** for open source and the Mac App Store. The App Store copy is paid for convenience, signed builds and updates.
- License: **GPL-3.0-only**. Contributions require a **CLA** that lets the maintainer also distribute the app under other terms (needed for App Store distribution). Add `LICENSE`, `CLA.md`, and `CONTRIBUTING.md` explaining this. Avoid third-party runtime dependencies; any build-time tool must be GPL-compatible.
- Two export paths from one target: Mac App Store, and Developer ID–signed + notarized DMG for GitHub releases.

Identity: working name **Blended Pill**, bundle ID `io.kwap.blendedPill`. Keep every identity value (name, bundle ID, team ID, version) in one place, `Config/Identity.xcconfig`, so a rename is a one-file change. At the very start, ask the user once for the final app name, bundle ID prefix, and Apple Developer Team ID; if they don't answer, continue with the working values.

Deployment target: **macOS 27.0**. Swift 6 with strict concurrency. SwiftUI for settings UI, AppKit for windows and screens.

---

## 2. Environment setup (do this first, verify every step)

1. Confirm the machine: `sw_vers`, `uname -m`, `system_profiler SPDisplaysDataType`. Record macOS version and whether the built-in display reports a camera housing.
2. Xcode:
   - Check `xcodebuild -version` and `xcode-select -p`.
   - If full Xcode (with the macOS 27 SDK) is missing: if `mas` is installed and signed in, run `mas install 497799835`; otherwise ask the user to install Xcode from the App Store and wait.
   - Then the user must run (needs sudo; ask them): `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && sudo xcodebuild -license accept && xcodebuild -runFirstLaunch`.
3. Tools via Homebrew (install Homebrew only with the user's OK): `xcodegen`, `swiftlint`, `swift-format` (or use the toolchain's `swift format`), `git`. Prefer no other tools.
4. Rex: run `rex skill status`; if the Rex skill isn't set up, run `rex skill setup`. Use Rex windows for long-running builds/tests so the user can watch them (`rex window new ... --keep-open -- make test`, read output with `rex capture`). Close only windows you created.
5. Screen Recording permission for the terminal (Rex) is needed for automated visual verification (`screencapture`). Ask the user to grant it in System Settings › Privacy & Security › Screen & System Audio Recording.
6. `git init -b main`, add `.gitignore` (Xcode, DerivedData, `*.xcodeproj` since it's generated, `.build`, `.DS_Store`), commit this file as `docs/KICKOFF.md`.

---

## 3. Team setup

Create these subagent definitions so future sessions have them:

`.claude/agents/developer.md`
```markdown
---
name: developer
description: Senior macOS/Swift engineer. Implements one backlog item on its own feature branch with tests and docs.
model: opus
---
You implement exactly one backlog item, on the branch the orchestrator names, inside your own git worktree.
- Read docs/ARCHITECTURE.md and relevant ADRs first. Follow existing patterns; if you must deviate, write or update an ADR.
- Public APIs only. Sandbox-compatible. Swift 6 strict concurrency, no warnings.
- Write tests first where practical (Swift Testing in the package; XCTest only where needed). Depend on protocols, not on NSWorkspace/NSScreen directly, so logic is unit-testable.
- Document every public type and function (DocC comments). Update README/ARCHITECTURE/CHANGELOG when behavior changes.
- Before reporting done: `make lint test` must pass, plus `make build`. Paste the tail of the output in your report.
- Commits: small, Conventional Commits, imperative, subject ≤ 50 chars, body explains why when not obvious. No WIP commits on the final branch (squash fixups locally before handing over).
- Report: branch name, what changed, how it was tested, known limitations, anything needing human visual verification.
```

`.claude/agents/reviewer.md`
```markdown
---
name: reviewer
description: Strict independent code reviewer for macOS/Swift. Reviews a feature branch diff against main. Never edits code.
model: opus
---
You review `git diff main...<branch>` and the branch's tests. You did not write this code; judge it cold. Do not modify files.
Check, in order:
1. Correctness, including edge cases: multiple displays, display hot-plug, resolution/scale changes, Spaces, full-screen, sleep/wake, light/dark switch, app quit/crash recovery (original wallpaper restored).
2. Public-API-only and App Sandbox compatibility. Flag any private symbol, selector string, dlopen, or entitlement that App Review would reject.
3. Concurrency safety (Swift 6), main-thread UI, no leaks or retain cycles, no polling, no busy work.
4. Tests: meaningful assertions, cover failure paths, no sleeps/flakiness, fast.
5. Architecture fit: boundaries from docs/ARCHITECTURE.md respected, no needless abstraction, smallest solution that works.
6. Docs and commit hygiene.
Run `make lint test` yourself on the branch. Output: APPROVE, or REQUEST CHANGES with a numbered list of concrete, actionable findings (file:line, problem, suggested fix), most severe first. Separate blocking from non-blocking.
```

If these agent types aren't picked up in the current session, invoke the general-purpose agent with `model: opus` and paste the role file's body at the top of the task prompt. Developers run with worktree isolation. A reviewer must always be a fresh agent that didn't take part in the implementation.

---

## 4. Architecture (starting point; refine via ADRs)

Repo layout:

```
App/                    thin app target: entry point, MenuBarExtra, Settings scenes, wiring
Packages/IsletKit/      local Swift package, all logic, testable with `swift test`
  Sources/
    DisplayGeometry/    which screens have a camera housing; menu bar strip rect in points and pixels
    Overlay/            per-screen black strip windows and their lifecycle
    WallpaperProcessing/ ImageIO: read/composite/write static and dynamic HEIC, preserve metadata
    WallpaperService/   protocol over NSWorkspace desktop image APIs; save/restore originals; detect video wallpapers
    Coordinator/        policy: for each screen pick overlay, pre-processed wallpaper, or both
    Settings/           persisted preferences, security-scoped bookmarks
  Tests/                unit tests per module, image fixtures generated in code
Config/                 Identity.xcconfig, Shared.xcconfig, entitlements, PrivacyInfo.xcprivacy
Tools/                  verify-menubar (screenshot + pixel check), check-private-api
docs/                   ARCHITECTURE.md, adr/, PROGRESS.md, APP_STORE.md
project.yml             XcodeGen spec (the .xcodeproj is generated, never committed)
Makefile                bootstrap, generate, build, test, lint, verify, archive-mas, archive-direct
```

Why XcodeGen: parallel feature branches must never conflict on `project.pbxproj`.

Key technical notes for the developers:

- **Geometry**: menu bar height per screen from `screen.frame.maxY - screen.visibleFrame.maxY` (when the menu bar is visible) cross-checked with `safeAreaInsets.top`, `auxiliaryTopLeftArea/RightArea`, and `NSApp.mainMenu?.menuBarHeight`. Recompute on `NSApplication.didChangeScreenParametersNotification`.
- **Overlay window**: borderless, non-activating, `ignoresMouseEvents = true`, `backgroundColor = .black`, not opaque to hit-testing, `collectionBehavior` `[.canJoinAllSpaces, .stationary, .ignoresCycle]`, excluded from window cycling and Mission Control, `sharingType` chosen deliberately. The window level is the central question for the spike: it must sit above the desktop picture (so it covers the animated wallpaper) and below the menu bar and every app window. Candidate: `CGWindowLevelForKey(.desktopWindow) + 1` (or `.desktopIconWindow` ± 1). Verify empirically.
- **Menu bar legibility risk**: macOS picks the menu bar's foreground (light/dark text) from what is behind it. If it samples the wallpaper rather than the composited screen, a bright wallpaper under a black overlay may produce dark text on black. The spike must measure this for bright and dark static, HEIC dynamic, and Apple video wallpapers. Pre-processing (black baked into the wallpaper) should fix it for image wallpapers. For Apple video wallpapers, find what public options exist; if none, ship the overlay with a clearly documented limitation and an in-app hint, never a private API.
- **HEIC dynamic wallpapers**: read with `CGImageSource` (all frames), read XMP via `CGImageSourceCopyMetadataAtIndex` (namespace `http://ns.apple.com/namespace/1.0/`, prefix `apple_desktop`, keys `solar`, `h24`, `apr`), composite the black strip on each frame in the frame's own color space and bit depth, write with `CGImageDestination` preserving the primary image index and the XMP metadata exactly. Strip height in pixels = menu bar height × backing scale of the target screen, rounded up, plus a configurable 0–2 px safety margin. Output into the app container's Application Support, keyed by source file hash + screen size, so re-processing is skipped when cached.
- **Setting wallpaper**: `NSWorkspace.shared.setDesktopImageURL(_:for:options:)` per screen; remember the original from `desktopImageURL(for:)` before changing anything. Detect when the current wallpaper is a system video wallpaper (non-file or system-resource URL) and fall back to overlay only. Note that this API acts on the current Space; document the Spaces behavior the spike observes.
- **Sandbox**: user picks wallpapers with `NSOpenPanel` (`com.apple.security.files.user-selected.read-only`), persisted via security-scoped bookmarks. Verify in the spike that setting a wallpaper from a file inside the container works under the sandbox.
- **No private API gate**: `Tools/check-private-api` scans the built binary (`nm -u`, `otool -L`, `strings`) for private frameworks and known private selectors; it runs in `make lint` and must pass.

---

## 5. Phases

### Phase 0: Setup
Section 2 and 3. Commit.

### Phase 1: Feasibility spike (branch `spike/feasibility`, never merged)
One developer builds a throwaway minimal app to answer, with evidence (screenshots saved under `docs/spike/`, pixel measurements from `screencapture -x -R`):
1. Which window level puts the overlay above an animating Apple video wallpaper and below the menu bar and all windows?
2. Is menu bar text legible (light) over the overlay with bright and dark wallpapers of each kind? Does pre-processing fix the bright case?
3. Behavior with: Dynamic Island expansion (Spotlight/Siri/Live Activities), full-screen apps, Mission Control, Stage Manager, multiple Spaces, external display, sleep/wake, light/dark switch, "Automatically hide and show the menu bar", Reduce Transparency and Increase Contrast.
4. Does a processed dynamic HEIC still switch frames by time/sun/appearance when set from the sandboxed container?
5. Exact menu bar height and island geometry on this hardware.

Write `docs/adr/0001-blackout-strategy.md` with the decision and evidence. Then show the user the screenshots and ask them to confirm on their own screen before building on it.

### Phase 2: Foundations (branch `feat/scaffold`)
XcodeGen project, package skeleton, Makefile, lint config, entitlements, privacy manifest, `docs/ARCHITECTURE.md`, ADRs for decisions taken, README skeleton, LICENSE/CLA/CONTRIBUTING, CHANGELOG. Optional: GitHub Actions workflow running `make lint test` on a macOS runner (only push if the user gives a remote).

### Phase 3: Features
Suggested backlog, one branch each (`feat/<name>`); run independent items in parallel, at most 3 developers at once:
1. `display-geometry`
2. `overlay-windows`
3. `wallpaper-service` (save/restore, video wallpaper detection)
4. `heic-processing` (static + dynamic, metadata-preserving, cache)
5. `coordinator` (per-screen policy, reacting to all relevant notifications)
6. `settings-and-bookmarks`
7. `menu-bar-extra-and-settings-ui` (enable/disable, per-display option, wallpaper picker, legibility hint, about/licenses)
8. `launch-at-login`
9. `restore-on-quit-and-crash-recovery` (restore originals on next launch if the app died)
10. `verify-tooling` (`Tools/verify-menubar`, `Tools/check-private-api`)
11. `onboarding` (first-run explanation, required permissions, none beyond file access ideally)
12. `localization-ready` (String Catalog; English only for now)

### Phase 4: Hardening and release prep
Energy check (Activity Monitor/`powermetrics` idle sample), memory check, accessibility (VoiceOver labels in UI), full manual test matrix in `docs/TESTING.md`, `make archive-mas` and `make archive-direct`, notarization, App Store metadata draft in `docs/APP_STORE.md` (description, keywords, review notes explaining the public APIs used, privacy: no data collected), suggested price tier for the user to decide.

---

## 6. Per-item workflow (every backlog item)

1. Orchestrator writes a task brief: goal, acceptance criteria, files/modules in scope, tests expected, branch name. Add it to the task list and `docs/PROGRESS.md`.
2. **Developer** (Opus, worktree) implements on `feat/<name>` from current `main`, runs `make lint test build`, reports.
3. Orchestrator sanity-checks the report (tests actually ran and passed; diff scope matches the brief).
4. **Reviewer** (fresh Opus) reviews. If REQUEST CHANGES: send the findings to a developer (same branch), then a fresh reviewer re-reviews. Max 3 rounds; after that, split the item or rethink, and record why.
5. On APPROVE: rebase on `main` if needed, run `make lint test build` on the rebased branch, merge with `git merge --no-ff feat/<name>` (merge commit subject: `Merge feat/<name>: <summary>`), run the full suite on `main` again. If `main` breaks, revert the merge immediately and reopen the item.
6. For anything visual, run `Tools/verify-menubar` on `main` after merge and attach the result to `docs/PROGRESS.md`. Batch items needing the user's eyes into one checkpoint rather than asking after each merge.
7. Delete the merged branch and its worktree. Update CHANGELOG under "Unreleased".

`main` must always build and pass tests. Never commit directly to `main` except the initial commit and orchestrator bookkeeping (`docs/PROGRESS.md`, `docs/KICKOFF.md`) with `chore(docs): ...` commits. Tag releases `v0.1.0`, etc.

Commit messages: Conventional Commits (`feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `build:`, `chore:`), imperative mood, subject ≤ 50 chars, body only when the why isn't obvious.

---

## 7. When to involve the user

Only for:
- Final app name / bundle ID / Team ID (once, at the start).
- Installing Xcode, Homebrew, or anything needing `sudo` or an Apple ID.
- Granting Screen Recording or other privacy permissions.
- Visual confirmation after the spike and at the end of Phase 3 and Phase 4.
- Signing certificates, notarization credentials (`notarytool` keychain profile), App Store Connect actions, pricing.
- A product decision the spike shows is needed (e.g. a wallpaper type that can't be supported with public APIs).

Ask one question at a time, concisely. While waiting, continue with work that doesn't depend on the answer.

---

## 8. Definition of Done

- All requirements in section 1 met on the user's MacBook Pro with PROLED XDR display, confirmed visually by the user, for: a static bright wallpaper, a static dark wallpaper, a third-party dynamic HEIC (solar and time-based), and an Apple macOS 27 video dynamic wallpaper (with any documented limitation).
- `make lint test build` green on `main`; `Tools/check-private-api` clean; no compiler warnings.
- Unit test coverage of IsletKit ≥ 80% lines, with meaningful tests for geometry, HEIC processing (metadata round-trip, strip pixels black, rest of image unchanged), coordinator policy, and restore logic.
- Docs complete: README (what, why, install, build from source, limitations, FAQ), ARCHITECTURE.md, ADRs, TESTING.md, CONTRIBUTING.md + CLA, CHANGELOG, PRIVACY statement, APP_STORE.md.
- Signed + notarized DMG built, and an App Store archive that validates in Xcode Organizer (upload left to the user).
- `docs/PROGRESS.md` shows every item, its branch, review rounds, and merge commit.

Start now with Phase 0.
