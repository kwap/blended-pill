# Phase 1 spike checklist

Exact runs that answer the five spike questions in `docs/KICKOFF.md`
section 5. Each step is marked:

- **[auto]**: the agent runs it, with no visible change and no setting changed.
- **[auto, screen]**: the agent runs it. It shows a strip or status item on
  screen for the run, but changes no setting.
- **[user]**: the user does it by hand (settings, gestures, hardware), or the
  agent may do it only with the user's explicit go-ahead.
- **[wallpaper]**: changes the wallpaper. Needs the user's go-ahead first,
  and the restore procedure below.

Branch `spike/feasibility` is throwaway and is never merged or pushed.
The screenshot images in `docs/spike/shots/` are not published either;
their `.measure.txt` files are.

## 0. Setup

```zsh
cd <worktree of spike/feasibility>
spike/build.sh                       # swiftc, ad-hoc sign, App Sandbox; fails on any warning
spike/build/spike-cli selftest       # offline checks; must end "all checks passed"

S=spike/build/BlendedPillSpike.app/Contents/MacOS/BlendedPillSpike   # sandboxed (overlay, wallpaper)
C=spike/build/spike-cli                                              # same code, unsandboxed (read-only tools)
F="$HOME/Library/Containers/io.kwap.blendedPill.spike/Data/Library/Application Support/BlendedPillSpike/Fixtures"
```

Requirements:

- Screen Recording permission for the terminal (Rex). Without it,
  `screencapture` fails and window names are hidden.
- The screen must be unlocked. While the lock screen shows,
  `screencapture -R` fails with "could not create image from rect"
  (seen on 2026-12-02), and a full capture is solid black.
- Launch overlays through LaunchServices:
  `open -n --stdout LOG --stderr LOG spike/build/BlendedPillSpike.app --args overlay ...`
  and stop them with
  `pkill -INT -f "BlendedPillSpike.app/Contents/MacOS/BlendedPillSpike overlay"`.
  On 2026-12-02, starting `$S overlay` directly (sandboxed), or in the
  background (sandboxed or not), produced no on-screen window. Only a
  foreground run of the unsandboxed binary worked. `spike/scripts/run-auto.sh`
  does this, and its `current` phase runs every overlay check without
  changing the wallpaper.

Evidence:

- `spike/scripts/capture.sh <label> [screen] [height-pt|full]` writes
  `docs/spike/shots/<time>-<label>.png` plus `.geometry.json`,
  `.measure.txt` and `.rows.csv`. Set `SPIKE_OUT=<dir>` to write elsewhere.
- Review every image before committing it. The menu bar shows app names
  and status items. Full-screen captures (`full`) show the user's desktop:
  write those to a temp directory (`SPIKE_OUT`) and never commit them.
- Keep the overlay's default `--sharing readOnly`. With `--sharing none`
  the strip is left out of screen captures, so no evidence is possible.
- `measure` reads pixels in the capture's own color space (Display P3,
  no conversion). Luminance uses the sRGB curve, which P3 shares, so it is
  close enough for legibility. Key output lines:
  - `STRIP background black: YES/NO`: most common strip color is #000000.
  - `MENU TEXT`: light or dark text, with the contrast ratio.
  - `BLACK ENDS at row N`: where the black stops (expect 90 = 45 pt).
  - `GAP 40-45`: the 5 pt band under the housing.
  - `ISLAND`: the housing columns.
  - `BELOW`: the wallpaper just under the strip.

## Wallpaper safety and restore procedure

Facts recorded read-only on 2026-12-02:

| Time (local) | Real choice (Index.plist) | `desktopImageURL(for:)` |
| --- | --- | --- |
| 08:02 | `com.apple.wallpaper.choice.color`, systemColor black | `file:///System/Library/CoreServices/DefaultDesktop.heic` |
| 10:03 onwards | `com.apple.wallpaper.choice.dynamic`, `Catalina.madesktop`, style picker `dark` | `~/Library/Application Support/com.apple.mobileAssetDesktop/Catalina.heic`, options empty |

The change at 10:03 was not made by the spike. No spike command that sets
a wallpaper has run so far.

What this shows:

- `DefaultDesktop.heic` is a symlink to
  `/System/Library/Wallpapers/.default/DefaultAerial.heic`, a 3840x2160
  still with no dynamic metadata. The API returned it for a **solid color**
  choice, so it is a placeholder for "not a file", not proof of an aerial.
  Whether it is also returned for Apple video (aerial) wallpapers is not
  verified yet: run 2.3 records that.
- For a **system dynamic** wallpaper, the API returns the downloaded asset
  (here Catalina: 8 frames, `solar` metadata). The style chosen in
  System Settings (`dark` here) is not part of the URL or the options.
  Setting the URL back would most likely give the dynamic version, not
  the chosen style.
- The App Sandbox cannot read `com.apple.mobileAssetDesktop/*.heic`
  (verified). The product cannot pre-process Apple's dynamic wallpapers
  unless the user picks the file, so overlay only for those.
- So the public API cannot exactly restore the current setup. The spike
  marks such URLs `placeholder` or `system-asset`. `set-wallpaper` refuses
  without `--accept-manual-restore`, and `restore` refuses without
  `--force`.

Procedure for every **[wallpaper]** run:

1. **[auto]** `spike/scripts/wallpaper-state.sh before`. This writes the
   decoded store, the API view and an untouched copy of `Index.plist` to
   `spike/.state/` (gitignored).
2. **[user]** Note the current choice in System Settings › Wallpaper: name,
   style (for example Catalina, Dark), and "Show on all Spaces".
3. Run the test.
4. Restore:
   - If the original was a plain file (`user-file`, `system-file`,
     `container-file`): **[wallpaper]** run `$S restore`.
   - Otherwise: **[user]** in System Settings › Wallpaper, pick the same
     wallpaper and style again, with "Show on all Spaces" on.
5. **[auto]** `spike/scripts/wallpaper-state.sh after`, then
   `diff spike/.state/*-before.store.json spike/.state/*-after.store.json`.
   Expect the same `Provider`, `relative` URL and style `id`, with
   `Displays` and `Spaces` empty again. Only `LastSet` and `LastUse`
   should differ.
6. Last resort, only with the user's explicit approval and never in
   product code: quit System Settings, copy the saved
   `spike/.state/<time>-before-Index.plist` back to
   `~/Library/Application Support/com.apple.wallpaper/Store/Index.plist`,
   then run `killall WallpaperAgent`. This relies on an undocumented file.

## Q5. Menu bar height and island geometry

Already measured **[auto]** (`$C geometry`, 2026-12-02; built-in
3472 x 2266 px, 1736 x 1133 pt @2x):

| Source | Value |
| --- | --- |
| `frame.maxY - visibleFrame.maxY` | 45 pt (90 px) |
| `NSApp.mainMenu.menuBarHeight` | 45 pt |
| Window Server "Menubar" window (layer 24), CGWindowList bounds | 1736 x 45 pt |
| `safeAreaInsets.top` | 40 pt (80 px) |
| `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` | x 0-838.5 / 897.5-1736, both y 1093-1133 (40 pt tall) |
| Island (gap between the aux areas) | x 838.5-897.5 pt, 59 pt (118 px, px 1677-1795), centered |
| `NSStatusBar.system.thickness` | 22 pt (status item height, not the menu bar) |
| Window Server "underbelly" window (layer -2147483602) | 1736 x 96 pt; an appearance-tinted material (see Q1 results) |

Explanation to confirm: the menu bar is 45 pt. `safeAreaInsets.top`
(40 pt) is the height of the camera housing, the obscured area. The aux
areas are the usable parts beside the housing and have the same 40 pt
height. So the menu bar extends 5 pt below the island. The strip height
must come from the menu bar (45 pt), not from the safe area.

Remaining runs:

1. **[wallpaper]** Set a bright wallpaper so black is easy to see:
   `$S fixtures` (regenerates `$F`), then
   `$S set-wallpaper "$F/bright-static.heic" --accept-manual-restore`.
2. **[auto, screen]** In window A, run
   `$S overlay --level desktop+1 --self-check`. In window B, run
   `spike/scripts/capture.sh q5-overlay-45`. Expect
   `BLACK ENDS at row 90`. Stop the overlay with Ctrl-C.
3. **[auto, screen]** Repeat with `--height 40`
   (`capture.sh q5-overlay-40`). Expect row 80, and the `GAP 40-45` band
   shows the wallpaper.
4. **[user]** Look at the island edges with the 45 pt strip on. Does the
   black strip meet the pill with no lighter seam? Is the 5 pt band below
   the pill solid black? A phone photo is the only evidence of the
   physical cutout.
5. **[user]** With "Automatically hide and show the menu bar" on (see
   Q3), check `$C geometry`: does `menuBarHeight` stay 45 when
   `visibleFrame` reports 0?

## Q1. Window level

Already measured **[auto, screen]** on 2026-12-02 with
`$S overlay --level desktop+1 --duration 2 --self-check` (sandboxed,
behind the lock screen). The strip got layer -2147483622. The z-order
over the strip, front to back:

- MenuBarAgent (26)
- Menubar (24)
- underbelly (-2147483602)
- Finder desktop (-2147483603)
- **strip (-2147483622)**
- WindowManager "Wallpaper" (-2147483624)
- Wallpaper "Offscreen Wallpaper Window" (-2147483625)
- Backstop (-2147483626)

Does "underbelly" draw over the strip? Yes, see the bright results below.

Runs, each with an Apple video (aerial) wallpaper and then a bright image
wallpaper:

1. **[user]** Pick an Apple video wallpaper in System Settings ›
   Wallpaper (after the restore procedure's step 1).
2. **[auto]** `$C geometry`. Record `desktopImageURL` and its kind; this
   answers the placeholder question for aerials. Then run
   `$C windows --all` and note which process draws the video.
3. **[auto, screen]** For each level `L` in `desktop+1`, `desktopIcon-1`,
   `desktopIcon+2` (above underbelly), `backstopMenu` and `normal-1`:
   - Window A: `$S overlay --level L --self-check`. Keep the log: it
     lists the windows above and below the strip.
   - Window B: `spike/scripts/capture.sh q1-<L>-video`.
   - Pass: `STRIP background black: YES`, `BLACK ENDS at row 90`, and
     the menu bar text still visible (`MENU TEXT` line).
4. **[user]** For the best level: is the strip still black while the
   video animates for 1 minute? Drag a Finder window and an app window
   to the top: do they stay above the strip? Do desktop icons near the top
   stay visible (they sit at -2147483603)? Do menus open above the strip?
   Does clicking menu items and status items work through it?
5. **[auto, screen]** Run `$S overlay --level L --color red` for a
   visual-only check. Red shows exactly where the strip is; measure only
   the black runs.

Results over a **bright static** wallpaper (`run-auto.sh q1`, run by the
user, 2026-12-02 22:42). The `MENU TEXT` verdict uses the app menus left
of the island only (fix 485534b; colored status items had faked
legibility). The status item reported `VibrantLight` (dark text) in
every run.

| Level | Strip | App menu text |
| --- | --- | --- |
| none | wallpaper, median lum 0.91 | dark, 19.2:1 |
| `desktop+1`, `desktopIcon-1` (below underbelly) | **gray**, median lum 0.138 (rgb 115) | dark, 3.8:1 (fails AA) |
| `desktopIcon+2`, `backstopMenu`, `normal-1` (above underbelly) | #000000, ends at row 90 | **invisible**, 1.0:1 |

So "underbelly" is an appearance-tinted material, not only a dimming
scrim: with a light menu bar it lightens the black strip under it to
gray; with a dark menu bar it leaves black black. Any level above it
gives a black bar with invisible dark menus. Shots (in
`docs/spike/shots/`, prefix `20261202-`):
`224314-q2-bright-static-none`, `224318-q2-bright-static-overlay`
(same as `desktop+1`), `224304-q1-bright-normal-1`.

## Q2. Menu bar legibility

For each case, run `capture.sh q2-<case>` while
`$S overlay --status-item --self-check` runs where an overlay is part of
the case. Record the `MENU TEXT` verdict, the contrast, and the
overlay's `menu bar appearance (status item button)` log line. Compare
whether the public status-item appearance predicts the measured text color.

| Wallpaper | Set by | Cases |
| --- | --- | --- |
| bright static (`bright-static.heic`) | [wallpaper] `$S set-wallpaper` | a, b, c, d |
| dark static (`dark-static.heic`) | [wallpaper] | a, b, c, d |
| bright dynamic HEIC (`dyn-bright-h24.heic`) | [wallpaper] | a, b, c, d |
| dark dynamic HEIC (`dyn-dark-h24.heic`) | [wallpaper] | a, b, c, d |
| Apple video, bright scene | [user] System Settings | a, b |
| Apple video, dark scene | [user] System Settings | a, b |

Cases:

- a: original wallpaper, no overlay (baseline).
- b: original wallpaper with the overlay.
- c: the `-strip.heic` version, no overlay.
- d: the `-strip.heic` version with the overlay.

Repeat the bright rows in Light and in Dark appearance. **[user]**
switches the appearance.

Pass:

- The strip is black, with light text at 4.5:1 or better.
- If case b on a bright wallpaper gives dark text, note whether case c
  fixes it. That is the core decision for the ADR.

**[user]** confirms by eye for every case that the text is readable.

Results (`run-auto.sh q2`, run by the user, 2026-12-02 22:43-22:44,
overlay at `desktop+1`, Light appearance only). Each cell: strip, app
menu text, contrast.

| Wallpaper | a: original | b: + overlay | c: `-strip` | d: `-strip` + overlay |
| --- | --- | --- | --- | --- |
| bright static | light 0.91, dark 19.2:1 | gray 0.138, dark 3.8:1 | black, light 21:1 | black, light 21:1 |
| dark static | dark 0.003, light 19.8:1 | black, light 21:1 | black, light 21:1 | black, light 21:1 |
| bright dynamic h24 | light 0.82, dark 17.4:1 | gray 0.136, dark 3.7:1 | black, light 21:1 | black, light 21:1 |
| dark dynamic h24 | dark 0.009, light 17.8:1 | black, light 21:1 | black, light 21:1 | black, light 21:1 |

- A bright wallpaper gives dark text, and the overlay cannot fix it.
  Baking the strip (case c) fixes it, with or without the overlay.
- The status item `effectiveAppearance` matched the drawn text in all
  22 logged runs (q1 and q2).
- Shots: `224324-q2-bright-static-strip-none`,
  `224358-q2-dyn-bright-h24-overlay`, `224404-q2-dyn-bright-h24-strip-none`,
  `224338-q2-dark-static-overlay`.
- Not run: Dark appearance with bright wallpapers, Apple video.

## Q3. System behaviors

Keep `$S overlay --level <best from Q1> --status-item --self-check`
running in window A for all of these. Its log records, with timestamps:

- Space changes, sleep/wake, screen changes and accessibility changes,
  each followed by a z-order self-check.
- Appearance changes, the menu bar appearance, and the strip's occlusion
  and active-Space state.

Capture with `capture.sh q3-<label>`. Use `sleep 5; capture.sh ...` to
leave time to perform the gesture first.

| Behavior | [user] does | [auto] records | Pass |
| --- | --- | --- | --- |
| Spotlight / "Search or Ask" | Cmd-Space | `sleep 3; capture.sh q3-spotlight builtin 200` | island UI draws above the strip |
| Siri | invoke Siri | as above | as above |
| Live Activity | start a timer or now-playing | as above | as above |
| Full-screen app | green button on an app, then reveal the menu bar | event log; capture with the menu bar revealed | strip not drawn over the full-screen app; no black band in it |
| Mission Control | Ctrl-Up | `sleep 3; capture.sh q3-mission-control builtin full` (temp dir, never commit) | strip not shown as a window; no glitch |
| Stage Manager | turn it on in Control Center, then off afterwards | capture with it on | strip under the stage strip and apps |
| Multiple Spaces | Ctrl-Right / Ctrl-Left | `activeSpaceDidChange` + self-check; capture on each Space | strip on every Space |
| External display | connect one | screen-change log; `$C geometry` | default `--screens housing` leaves it untouched; `--screens all` covers it |
| Sleep / wake | sleep the Mac, wake it | `willSleep` / `didWake` + self-check; capture after unlock | strip back at the same layer |
| Light / dark switch | toggle Appearance | appearance and menu bar appearance log; capture both | text stays light |
| Auto-hide menu bar | Control Center › Menu Bar › Automatically hide | `$C geometry` (menu bar 0?); capture shown and hidden | define the expected look: black strip always, or only while shown |
| Reduce Transparency | Accessibility › Display | a11y log; capture | strip black, text light |
| Increase Contrast | Accessibility › Display | a11y log; capture | as above |
| Lock / login screen | Ctrl-Cmd-Q | log (`occlusion visible false` seen on 2026-12-02); -R capture fails while locked | user sees no strip on the lock screen |
| Screenshots of other apps | Cmd-Shift-4, Space, click an app window | inspect that file | strip absent from the window shot |
| Touch / click on the menu bar | click menus, status items and the island area | none | everything clickable (`ignoresMouseEvents`) |

## Q4. Processed dynamic HEIC set from the sandbox container

The fixtures are written by the sandboxed app into its container (`$F`).
`dyn-fast-h24` has 6 frames, 5 minutes apart, starting at generation time,
alternating bright and dark. It covers 30 minutes, so regenerate it right
before this test.

1. **[auto]** `$S fixtures` (`--fast-step-min 2` gives a shorter test).
   Every line must end `OK`. Check `$S inspect "$F/dyn-fast-h24-strip.heic"`.
2. **[auto]** `spike/scripts/wallpaper-state.sh before`.
3. **[wallpaper]**
   `$S set-wallpaper "$F/dyn-fast-h24-strip.heic" --accept-manual-restore`.
   Expect `OK`, which shows that setting a container file works from the
   sandbox. If it fails or the desktop stays unchanged, run `$S fixtures --dir pictures` and
   set `~/Pictures/BlendedPillSpike/dyn-fast-h24-strip.heic` (fallback
   entitlement `assets.pictures.read-write`).
4. **[auto]** `spike/scripts/wallpaper-state.sh set-fast` records what the
   store now holds. Check the provider, and whether the entry is per Space
   or per display. This is the Spaces behavior of `setDesktopImageURL`.
5. **[user]** Hide or minimize windows so that 48-65 pt below the top
   shows wallpaper.
   **[auto]** `capture.sh q4-fast-<n>` once per step (every 5 minutes).
   `BELOW` mean luminance must alternate bright and dark at the scheduled
   times. `STRIP background black` must stay YES on every frame.
6. **[user]** The frame label in the screen center matches the time.
   Switch to another Space: does it show the old wallpaper?
7. **[wallpaper]** Set `dyn-apr-strip.heic`. **[user]** toggles
   Light/Dark. **[auto]** captures each: BELOW turns bright in Light and
   dark in Dark.
8. **[wallpaper]** Set `dyn-solar-strip.heic`. **[auto]** captures: by day
   expect frame 3 NOON (bright); after sunset expect frame 1 NIGHT (dark).
   **[user]** reads the label. Solar switching itself takes hours; record
   it at a second time of day if possible.
9. Restore (procedure above, step 4 onwards).

Offline results already verified **[auto]**:

- Strips are baked into every frame, and the `apple_desktop` XMP stays
  identical.
- The primary image index and frame count are kept.
- 16 bpc and Display P3 sources keep their depth and color space.
- A real Apple dynamic wallpaper (`Sonoma.heic`, `apr`) baked fine.
- Lossy HEVC at quality 0.9 bleeds up to 37/255 into the last ~10 black
  rows when the strip ends inside a 16 px coding block. Ending the black
  on a 16 px boundary (96 px for the 90 px menu bar) keeps the menu bar
  rows pure #000000. Quality 1.0 also works, but the files are about
  4.8x larger. `fixtures` and `bake` align to 16 px by default.

On-screen results (`run-auto.sh q4` and `solar`, run by the user,
2026-12-02 22:44-22:54, `--fast-step-min 2`). Each sample is a
`screencapture -l` of the WindowManager "Wallpaper" window, so it shows
the wallpaper alone:

| Local time | Mean lum below the strip | Strip |
| --- | --- | --- |
| 22:44:37, 22:45:34 | 0.916 (frame 1 BRIGHT) | #000000, ends row 90 |
| 22:46:32, 22:47:29 | 0.003 (frame 2 DARK) | as above |
| 22:48:27, 22:49:24 | 0.826 (frame 3 BRIGHT) | as above |
| 22:50:22, 22:51:19 | 0.006 (frame 4 DARK) | as above |
| 22:52:17, 22:53:14 | 0.898 (frame 5 BRIGHT) | as above |

- Frames switched on schedule, every 2 minutes. A sandbox container file
  set with `setDesktopImageURL` animates.
- The baked strip stayed black on every frame. The app menus stayed
  light at 21:1 in all 10 screen captures, also on bright frames.
- Store after setting (`spike/.state/*-set-fast.store.json`): provider
  `com.apple.wallpaper.choice.image`. The fixture replaced the Desktop
  choice of the built-in display, the default Space, the Space's display
  entry and `SystemDefault`; the `Idle` choices stayed Catalina. The
  store held only one Space, so multi-Space behavior is untested.
- Solar (22:54): macOS showed frame 4 SUNSET, not the primary frame 1
  NIGHT, so it honoured the `solar` metadata. Step 8 expected NIGHT after
  sunset; why it picked SUNSET is unexplained (location access?). The
  strip was black and the menus light at 21:1.
- Shots: `224437-q4-fast-1-wallpaper-small`, `224632-q4-fast-3-wallpaper-small`,
  `225415-solar-strip-wallpaper-small` (downscaled to 868 px wide).
- The user reselected Catalina (dynamic, style dark) at 22:56.

## Q6. Window corner fillet

Requirement (user, 2026-12-02): with Safari or Rex maximized, small
wallpaper triangles showed between the bar's bottom edge and the
windows' rounded top corners. They must be black too.

Measured **[auto, screen]** with `screencapture -x -o -l <id>` of each
window (alpha only, captures kept in a temp dir), then
`$C corner-profile <png>`:

- Safari, TIDAL, MacWhisper (not maximized) and Rex all have the same
  corner extent: 24 pt down the screen edge at both top corners. It is
  a continuous-curvature corner, so the inset tapers to 1 px over its
  last 10 pt. Rex differs only in the edge alpha ramp.
- Covering circular fillet: 24 pt covers every fully transparent pixel;
  **28 pt** covers every pixel with any transparency (`coveringRadius`,
  selftest).

Prototype: `overlay --corner-radius PT` makes the strip window taller
by the radius and draws concave black fillets at both screen edges
below the strip, still click-through. `bake --corner-radius PT` paints
the same shape, anchored at the menu bar bottom (row 90), not at the
16 px-aligned strip end.

Results:

- On screen, Rex maximized, Catalina dark, overlay at `normal-1`
  (`$C corner-check band.png window.png`, fully transparent pixels):
  without a fillet 2-5 % near-black, wallpaper up to 117/255; with
  24 pt 92 % near-black, max 18/255. Enlarged crops show no wallpaper.
  The remaining dark-gray pixels are probably the window's own shadow
  drawn above the overlay (the bake below has none).
- 28 pt on screen and `desktop+1` with a fillet were not captured: the
  screen locked during the run.
- Bake of `bright-static.heic` at 24 and 28 pt: 100 % of the fully
  transparent corner pixels are #000000 (max 1/255); at 28 pt, 99 % of
  pixels with any transparency. The bake check passes (metadata kept,
  strip max 0, mean diff below 1.0/255).
- Side effect: with no maximized window, the visible desktop gets
  rounded top corners (28 pt concave black corners under the bar).

**[user]** checks by eye, with
`open -n spike/build/BlendedPillSpike.app --args overlay --corner-radius 28 --duration 60`:

- With Safari or Rex maximized, no wallpaper shows at either top corner.
- The bare desktop's rounded top corners look acceptable.
- Windows dragged to the top corners, menus and the island are not
  affected.
