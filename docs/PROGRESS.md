# Progress

## Phase 0: Setup (2026-12-02)

Machine:

- macOS 27.2.1 (26B8132), arm64, Apple M5 Pro.
- Built-in PROLED XDR display, 3472 x 2266 pixels, 1736 x 1133 pt at 2x.
- Camera housing reported: yes. `safeAreaInsets.top` = 40 pt.
- `auxiliaryTopLeftArea` width 838.5 pt, `auxiliaryTopRightArea` x = 897.5 pt (gap 59 pt).
- `frame.maxY - visibleFrame.maxY` = 45 pt (differs from the 40 pt inset; spike to explain).
- Current wallpaper URL: `/System/Library/CoreServices/DefaultDesktop.heic`.

Tools: Xcode 27.2 (macOS 27.2 SDK), Swift 6.4.2, toolchain `swift format`,
XcodeGen 2.49.0, SwiftLint 0.65.1, git 2.56.1, Rex with skill installed.

Done:

- `xcodebuild -runFirstLaunch` completed.
- Screen Recording granted; `screencapture` works.
- Identity: Blended Pill, `io.kwap.blendedPill`. Team ID to be asked before signing.

## Backlog

| Item | Branch | Review rounds | Merge commit | Status |
| --- | --- | --- | --- | --- |
| scaffold | `feat/scaffold` | 3 | `feat: add project scaffold` (squash) | done |
| settings-and-bookmarks | `feat/settings-and-bookmarks` | 1 | `feat: add preferences and wallpaper bookmarks` | done |
| display-geometry | `feat/display-geometry` | 2 | `feat: add display geometry` | done |
| overlay-windows | `feat/overlay-windows` | 2 | `feat: add black overlay windows` | done |
| wallpaper-service (with restore) | `feat/wallpaper-service` | 2 | `feat: add wallpaper save and restore` | done |
| heic-processing | `feat/heic-processing` | 2 | `feat: add wallpaper baking for HEIC and images` | done |
| coordinator (with restore on quit and crash) | `feat/coordinator` | 2 | `feat: add coordinator and restore on quit` | done |
| verify-tooling | `feat/verify-tooling` | 1 | `feat: add menu bar screenshot check` | done; no live capture yet (screen locked) |
| menu-bar-extra-and-settings-ui, localization-ready | `feat/settings-ui` | 2 | `feat: add status menu and settings window` | done |

## Phase 1: Feasibility spike

- Preparation (no wallpaper or setting changes): developer resumed after the Mac
  slept. Worktree `.claude/worktrees/agent-a35236d534db7b9c6`, branch
  `spike/feasibility`.
- No wallpaper or system setting may change until a safe restore is confirmed.
- Before first branch/worktree deletion or fixup squash: ask the user
  (global rules need named approval).

## Unattended run (from 2026-12-02 23:00)

- User confirmed the black bar gives the wanted effect and asked to run on auto
  to completion.
- New requirement: cover the wallpaper triangles at the rounded top corners of
  maximized windows (overlay and baked wallpapers).
- Rules while unattended: no branch or worktree deletion, no history rewrite,
  no push, no wallpaper or system setting changes, no signing or notarization.
- Wallpaper restored to Catalina (Dark) after the spike runs; verified.

Cleanup for the user to approve (created by agent test runs, not deleted):

- `~/Library/Preferences/SettingsTests-7F007FA6-FE4D-4ADE-80FE-00F23FFF93C7.plist`
- `~/Library/Preferences/SettingsTests-815F2B59-DAA3-4B7C-ABB8-D5A6567E77E1.plist`
- `~/Library/Containers/local.bookmarkprobe`
- `~/Library/Containers/local.bookmarkprobe.control`
