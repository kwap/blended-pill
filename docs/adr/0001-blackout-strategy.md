# ADR 0001: Menu bar blackout strategy

Status: **Accepted** (2026-12-02): the user confirmed on screen that the
black bar gives the wanted effect, and asked to continue unattended.
Spike evidence covers static and dynamic HEIC images, bright and dark. Apple video wallpapers, system
behaviors and the 28 pt corner fillet on screen are still open (see
"Open points").

## Context

The menu bar must be pure black on displays with a camera housing, with
legible light text, over Apple video wallpapers, third-party dynamic
HEICs and static images, using public APIs inside the App Sandbox.
`docs/KICKOFF.md` proposes two mechanisms:

- An overlay: a black click-through window above the wallpaper and below
  the menu bar.
- Pre-processing: a black strip baked into the wallpaper image.

The spike (`spike/` on the unpublished branch `spike/feasibility`, runs in
`docs/spike/CHECKLIST.md`) measured both on a 2026 MacBook Pro running
macOS 27.2.1. The built-in display is 3472 x 2266 px (1736 x 1133 pt
@2x). The wallpapers were Catalina, style Dark, and the spike's bright
and dark fixtures (static, h24 dynamic, solar), in Light appearance.

## Evidence

Each top-band screenshot has a `.measure.txt` in `docs/spike/shots/`; the
images themselves are not published. The text verdict uses the app menus left of the island.

1. **Geometry (Q5).**
   - The menu bar is 45 pt (90 px). Three sources agree: the visible
     frame gap, `NSMenu.menuBarHeight`, and the Window Server "Menubar"
     window bounds.
   - `safeAreaInsets.top` and both auxiliary top areas are 40 pt: the
     camera housing. The island spans x 838.5-897.5 pt (59 pt, 118 px).
   - So the menu bar extends 5 pt below the housing. A 40 pt strip leaves
     a band of wallpaper under the island (`q5-black-40pt`: black ends at
     row 80, the 40-45 pt band shows wallpaper). The 45 pt strip ends
     exactly at row 90 (`q1-black-desktop+1`).
   - The strip height must come from the menu bar, not the safe area.
2. **Window level (Q1).**
   - The z-order above the wallpaper, back to front:
     - Wallpaper windows (-2147483625, -2147483624).
     - `desktop+1` (-2147483622).
     - Finder desktop (-2147483603).
     - Window Server "underbelly" (-2147483602, 96 pt tall).
     - Normal windows (0).
     - Menubar (24) and MenuBarAgent (26).
   - Over a **dark** wallpaper, a black 45 pt strip measured 100 %
     #000000 at every tested level (`desktop+1`, `desktopIcon-1`,
     `desktopIcon+2`, `backstopMenu`, `normal-1`), with light text at
     21:1.
   - Over a **bright** wallpaper:
     - Below the underbelly (`desktop+1`, `desktopIcon-1`), the strip
       shows **gray** (median lum 0.138, rgb 115) with dark text at
       3.8:1 (`224318-q2-bright-static-overlay`).
     - Above it (`desktopIcon+2`, `backstopMenu`, `normal-1`), the strip
       is #000000, but the dark app menus are **invisible** at 1.0:1
       (`224304-q1-bright-normal-1`).
   - So the underbelly is a material tinted by the menu bar appearance.
     With a dark menu bar it dims (a white strip shows as gray 176,
     `q2-white-strip-desktop+1`) and leaves black black. With a light
     menu bar it lightens black to gray.
3. **Legibility mechanism (Q2).**
   - The menu bar picks its text color from the **wallpaper**, not from
     the composited screen. Over the dark wallpaper, a white overlay
     strip left the text white (2.0:1 at `desktop+1`, 2.5:1 at
     `normal-1`, `q2-white-strip-*`).
   - Over bright static and bright h24 dynamic fixtures, the overlay
     gives a gray bar with dark text at 3.8:1 and 3.7:1. The same
     wallpapers with a baked strip give a black bar with light text at
     21:1, with or without the overlay
     (`224324-q2-bright-static-strip-none`,
     `224404-q2-dyn-bright-h24-strip-none`). Dark fixtures give 21:1 in
     every case.
   - The public status-item `effectiveAppearance` matched the drawn text
     in all 22 logged runs: `VibrantLight` for dark text, `VibrantDark`
     for light text. So the app can detect the system's choice, but not
     change it.
4. **Pre-processing (Q4).**
   - Baking a strip into every frame keeps the frame count, primary
     index, `apple_desktop` XMP, color space and bit depth. This was
     verified on the spike's fixtures and on Apple's `Sonoma.heic`.
   - Lossy HEVC at quality 0.9 bleeds up to 37/255 into the last ~10 black
     rows. Ending the black on a 16 px block boundary (96 px for the 90 px
     menu bar) keeps the menu bar rows at exactly #000000. Larger HEICs
     need a 32 px line (decision 1).
   - On screen, a baked 6-frame h24 HEIC set from the sandbox container
     switched frames on schedule (bright, dark, bright... every 2
     minutes, 10 samples). The strip stayed #000000 and the text light at
     21:1 on every frame (`224437-q4-fast-1-wallpaper-small`,
     `224632-q4-fast-3-wallpaper-small`).
   - A baked solar HEIC showed a non-primary frame (SUNSET at 22:54), so
     macOS honours the kept `solar` metadata. Which frame it picks at a
     given time was not checked.
   - `setDesktopImageURL` stored the file under provider
     `com.apple.wallpaper.choice.image`, for the display, the Space and
     `SystemDefault`. Only one Space existed, so multi-Space behavior is
     untested.
   - The sandbox cannot read Apple's downloaded dynamic wallpapers in
     `~/Library/Application Support/com.apple.mobileAssetDesktop/`.
5. **Restoring wallpapers.**
   - For non-file choices (solid color, likely aerials), `desktopImageURL`
     returns the placeholder `DefaultDesktop.heic`.
   - For Apple dynamic wallpapers, it returns the asset file without the
     chosen style.
   - Neither can be set back exactly through the public API.
6. **Sandbox launch.**
   - Windows appear on screen when the app is launched through
     LaunchServices.
   - A sandboxed copy exec'd from a shell, and background-launched
     copies (sandboxed or not), produced no on-screen window. This is a
     test-harness concern, not a product one.
7. **Window corners (Q6).**
   - Maximized windows start at the menu bar bottom (y 45 pt) and have
     rounded top corners. Wallpaper shows in the two triangles beside
     them, under the bar's bottom edge (reported by the user for Safari
     and Rex).
   - Measured from window captures: Safari, TIDAL, MacWhisper and Rex
     all have a continuous-curvature corner that reaches 24 pt down the
     screen edge. A circular concave fillet of 24 pt covers every fully
     transparent pixel. **28 pt** covers every pixel with any
     transparency.
   - On screen (Rex maximized, overlay at `normal-1`, 24 pt fillet): the
     fully transparent corner pixels went from wallpaper (up to 117/255)
     to 92 % near-black (max 18/255). No wallpaper is visible in
     enlarged crops.
   - Baked into `bright-static.heic`: 100 % of the fully transparent
     corner pixels are #000000 at 24 and 28 pt, and 99 % of all
     partially transparent pixels at 28 pt.

## Decision

1. **Pre-process every wallpaper the app can read and restore** (static
   and third-party dynamic HEIC, plain file URLs). This is now the
   primary mechanism, not an addition. Baking black into the wallpaper
   is the only public lever on the system's text color, because the
   system samples the wallpaper. Paint at quality 0.9, keep all
   metadata, and end the black where the format's coder needs it.
   Amended 2026-12-03 (`WallpaperProcessing`, macOS 27.2): the 16 px
   boundary first chosen here now applies to JPEG only.
   - **HEIC: a 32 px line** of the stored pixel grid, at least 3 rows
     past the covered rows. A 16 px line is not enough from about
     2048 px wide: over smooth content the encoder uses 32 px transform
     blocks, and black ending on a 16 px line inside one leaked 1 to
     2/255 up to 16 rows above its end. Seen in rows 127 to 142 of a
     16-frame 6016 x 3384 px HEIC baked for the built-in display, and
     reproduced by the `bleedOverSmoothContent` test. On a 32 px line the
     covered rows stayed #000000, also in Apple's Sonoma, Mac, iMac and
     Radial HEICs. The 3 rows: chroma upsampling blends the last black
     row with the row below (up to 53/255), and HEVC deblocking may
     change up to 3 rows beside a block edge.
   - **JPEG: a 16 px line**, the block of its subsampled chroma, and no
     extra rows. Black ending on a 16 px line stayed #000000 (640 x 400
     to 6016 x 3384 px, bright and dark, smooth and sharp content);
     ending 8 px past one leaked up to 41/255.
   - **PNG**: lossless, so exactly the covered rows.
   - **Cost**: the extra rows show as black below the menu bar. The
     line is in image pixels, so the cost grows when the system scales
     an image up. On the built-in display (3472 x 2266 px, 45 pt menu
     bar):

     | Image size | PNG | JPEG | HEIC |
     | --- | --- | --- | --- |
     | 6016 x 3384 | 0.2 pt | 3.2 pt | 8.6 pt |
     | 3472 x 2266 | 0 pt | 3 pt | 3 pt |
     | 2560 x 1600 | 0.3 pt | 0.3 pt | 23 pt |
     | 1280 x 800 | 0.3 pt | 0.3 pt | 46 pt |

     Rendering upscaled HEICs at screen size would cut their cost to
     3 pt here, but it resamples the whole image, changes its pixel size
     and multiplies the file size, so it is not done yet. Revisit if
     HEICs smaller than the screen turn out to be common.
2. **Overlay for every display with a camera housing**, at window level
   `CGWindowLevelForKey(.desktopWindow) + 1`:
   - Above the wallpaper, below desktop icons, the underbelly, all app
     windows and the menu bar.
   - Height = menu bar height (45 pt here), never `safeAreaInsets.top`.
   - Borderless, `ignoresMouseEvents`, collection behavior
     `[.canJoinAllSpaces, .stationary, .ignoresCycle]`.
   - It makes dark unbaked wallpapers pure black. Over the bright
     unbaked fixtures it degraded to gray with dark text at 3.8:1, but
     did not hide the text, because the underbelly lightens it.
   - **No level above the underbelly** (`normal-1` is dropped as a
     fallback). There, a bright wallpaper gives invisible menus.
3. **Corner fillets (requirement).** Below the strip, at the left and
   right screen edges, draw concave black fillets, radius 28 pt by
   default. Same shape in the overlay (window taller by the radius,
   clear background, still click-through) and in baked wallpapers
   (anchored at the menu bar bottom, scaled to image pixels like the
   strip). The fillets sit below app windows, so only the corner
   triangles show. Keep the radius configurable and re-measure it on
   each major macOS release. The overlay fillets lie inside the 96 pt
   underbelly, so over bright unbaked wallpapers they likely turn gray
   like the strip (not measured).
4. **Apple video and Apple dynamic wallpapers: overlay only.** They
   cannot be modified or read from the sandbox, or restored exactly.
   When the status item's `effectiveAppearance` is light (dark text),
   show the documented limitation and an in-app hint (choose a darker
   wallpaper or style).
5. **Restore**: the product only replaces a wallpaper it can restore
   exactly, which means a plain file URL. Placeholder and system-asset
   URLs mean overlay only, and the wallpaper is never replaced.

## Consequences

- Image wallpapers get full correctness: a black bar with light text,
  in every dynamic frame.
- Over bright Apple video and dynamic wallpapers, no public mechanism
  gives a black bar with legible text. The best available result is a
  gray bar with dark text at 3.8:1. That is a product limitation to tell
  the user about (KICKOFF section 7: product decision).
- Visible side effect of the fillets: with no maximized window, the
  desktop gets 28 pt rounded top corners under the black bar. The user
  must accept this look.
- No private API. Public APIs used: `NSWindow`, `CGWindowLevelForKey`,
  `NSScreen`, `NSWorkspace` desktop image APIs, ImageIO, and
  `NSStatusItem` appearance.

## Open points (still to verify)

Automated, need an unlocked screen only:

- Corner fillet at 28 pt on screen, at `desktop+1`, with Safari and Rex
  maximized (`corner-check`).

Need the user's hands (one batch):

- Eye check of the corner fillet and the bare desktop's rounded corners
  (`open -n spike/build/BlendedPillSpike.app --args overlay
  --corner-radius 28 --duration 60`).
- Apple video wallpaper:
  - Bright and dark scenes, with and without the overlay.
  - The strip stays black while the video animates.
  - What `desktopImageURL` returns for it.
- Bright wallpapers in Dark appearance; `dyn-apr-strip` with a
  Light/Dark switch.
- Multiple Spaces with a baked wallpaper; solar frame choice at another
  time of day.
- Dynamic Island expansion (Spotlight, Siri, Live Activity), full-screen
  apps, Mission Control, Stage Manager, external display, sleep/wake.
- Menu bar auto-hide, Reduce Transparency, Increase Contrast, the lock
  screen, and window screenshots of other apps.
- Clicking through the strip and the fillets.
- Eye check of the island edges.
- Added 2026-12-03 (coordinator, ADR 0007). Assumptions the code relies
  on, unverified on a real screen:
  - System Settings' "Fill Screen" reports `allowClipping == true` in
    `desktopImageOptions(for:)`, and the other placements do not. Only
    Fill Screen is baked; if the assumption is wrong, nothing is baked
    or other placements are baked wrongly.
  - `desktopImageOptions(for:)` returns the options last set, fill color
    included, so restoring with the shown options keeps the user's
    placement and color.
  - Logout and shutdown call `applicationShouldTerminate(_:)` (sudden and
    automatic termination are disabled), and the synchronous restore
    finishes before the session ends.
  - `sessionDidResignActive` arrives before another user takes the screen
    in fast user switching, and `sessionDidBecomeActive` when the user
    returns.
  - `activeSpaceDidChange` is posted for a Space change on any display,
    and `didWake` or `screensDidWake` after sleep.
  - Opening the status item's menu calls its delegate's
    `menuWillOpen(_:)`, which drives `refresh()`. (Amended 2026-12-03 by
    ADR 0008: an `NSStatusItem` replaced the `MenuBarExtra`, whose menu
    was assumed to post `NSMenu.didBeginTrackingNotification`.)
  - Key-value observation of `NSApplication.effectiveAppearance` fires on
    a Light/Dark switch.
  - Screens with no menu bar ("Displays have separate Spaces" off, any
    screen but the primary) get no shape at all, neither overlay nor
    bake. Check whether such a screen with a camera housing needs one.
