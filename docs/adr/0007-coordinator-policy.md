# ADR 0007: Coordinator policy, triggers and restore

Status: Accepted (2026-12-03)

## Context

`Coordinator` decides, per screen, between the overlay, a baked
wallpaper, or both (ADR 0001), and keeps that true while screens,
Spaces, appearance, sleep and preferences change. Constraints:

- No polling and no repeating timers. No private or undocumented
  notification names (KICKOFF, ADR 0004).
- `NSWorkspace` reads and sets the wallpaper of the current Space only.
- `WallpaperService` replaces a wallpaper only after recording the
  original in the ledger. `WallpaperProcessing` bakes one file at a time
  in the background, and a running encode cannot be stopped.
- **macOS has no public wallpaper change notification.** The
  `NSWorkspace` desktop image API (`desktopImageURL(for:)`,
  `desktopImageOptions(for:)`, `setDesktopImageURL(_:for:options:)`) has
  no notification, and none of the documented `NSWorkspace` or
  `NSApplication` notifications is about the wallpaper (checked
  2026-12-03 against the AppKit documentation). Other apps rely on
  undocumented distributed notifications; those are not allowed here.

## Decision

1. **Triggers.** A pass over all screens runs at `start()` and after:
   - `NSApplication.didChangeScreenParametersNotification`;
   - the `NSWorkspace` notifications `activeSpaceDidChange`, `didWake`,
     `screensDidWake` and `sessionDidBecomeActive`;
   - key-value observation of `NSApplication.effectiveAppearance`;
   - a change to a preference the policy uses (effect on, display scope,
     corner radius, safety margin, chosen files);
   - `refresh()`, which the app calls when its menu opens
     (`NSMenu.didBeginTrackingNotification`);
   - `menuBarTextDidChange(_:)` with a new color. **Not wired yet:** the
     menu is SwiftUI's `MenuBarExtra`, which exposes no `NSStatusItem`.
     The UI item must feed it from its status item button's
     `effectiveAppearance`. Until then this trigger and the legibility
     hint do nothing. Amended 2026-12-03: wired by ADR 0008, which
     replaces `MenuBarExtra` with an `NSStatusItem` and calls `refresh()`
     from the menu's delegate.

   A new wallpaper is therefore noticed at the next of these. The menu
   bar text color is the closest public signal, because a new wallpaper
   often changes it.
2. **Coalescing.** A request starts a one-shot wait of 150 ms; a pass
   runs once no request arrived during one wait, after at most five
   waits. With no events the app does nothing. Amended 2026-12-03: a
   change of only the corner radius or the safety margin waits the same
   way with 1 second waits, so it runs 1 to 2 seconds after the last
   change (at most 5 seconds while the user keeps stepping). Each value
   means a new bake, and recorded bakes are never deleted (decision 11),
   so stepping from 28 to 40 pt would otherwise leave up to six copies
   of each wallpaper. Until then the overlay and every pass keep the
   shape in use. Any other preference change is taken at once, with the
   newest shape. The delay is a parameter, so tests end the wait by hand
   instead of sleeping.
3. **Per screen** (`DisplayPlan`):
   - Inactive, restoring the original: effect off; no camera housing
     while the scope is "camera housing"; no menu bar (the screens
     share Spaces and it is not the primary one). A screen whose display
     ID repeats an earlier one is left alone.
   - Otherwise the overlay shows the strip (menu bar height plus the
     safety margin in pixels) and fillets of the chosen radius, and the
     same shape goes to the baker in pixels.
4. **Per wallpaper** (`WallpaperDecision`). Bake only the user's own
   image file shown with **Fill Screen**: proportional scaling (the
   default) and `allowClipping == true`. The baked strip is placed for
   that placement only. Everything else gets the overlay only, with a
   reason the UI can show: Apple wallpaper or placeholder, video,
   unsupported file, unreadable file (ask the user to choose it, which
   stores a bookmark), other placement, unusable ledger, a baked file
   with no recorded original, or a failure.
5. **Bakes.** One at a time, off the main actor, in display order. A
   running bake no screen wants any more is cancelled; its result is
   dropped. The file name adds a variant, 16 hex digits of the SHA-256
   of the original's path and options, to the baker's content hash and
   parameters, so each original and options pair gets its own file and
   the ledger never sees a conflicting original. Results are remembered
   for the run, so a repeated pass reads each wallpaper once and neither
   hashes nor bakes again. Files inside the processed folder are never
   baked.
6. **Failures** are remembered too, so a failing file is not retried on
   every Space switch. They are retried after waking, screens waking, a
   returning session, a screen change, a relevant preference change, and
   `refresh()`. Space and appearance changes do not retry: they come
   often. Amended 2026-12-03:
   - A failure that comes from the file itself (an unsupported format,
     data that is not an image, a frame that does not decode) fails the
     same way every time, and a bake can take seconds. It is kept by
     original and options, whatever the parameters, and retried at those
     triggers only when the file's size or modification date differs
     from when the bake started.
   - `didChangeScreenParametersNotification` also comes when nothing a
     pass uses changed. It retries failures only when the display
     snapshot differs from the last pass's; it always runs a pass.
7. **Setting.** A pass reads the wallpaper and sets the finished bake in
   one main-actor turn, so a bake never replaces a wallpaper the user
   chose while it ran. A display that already shows the right file is
   left alone. Only the user's own image passes a bookmark to the
   ledger. Within a pass each bookmark is resolved at most once.
8. **No loops.** Setting a wallpaper raises no event. A stale bookmark
   is refreshed while access is held, and the coordinator records the
   new bookmark as its own input before writing it, so the write runs
   no pass. A pass caused indirectly, for example by the new menu bar
   text color after a bake, finds everything in place and changes
   nothing. Status is published only when it changes.
9. **Restore.** Every restore sets the original with the options the
   display shows now, so a placement the user picked while the baked
   file showed is kept. Amended 2026-12-03: when
   `desktopImageOptions(for:)` reports no keys (or `nil`), the recorded
   options of the original are used instead, both for the restore and
   for the Fill Screen check of a display that shows a baked file. No
   options say nothing about the placement; read as the defaults they
   would mean Fit to Screen.
   - Effect off: overlays go, and every pass restores the originals, so
     each Space is restored when it becomes visible.
   - Quit and logout: the app calls `stop()` from
     `applicationShouldTerminate(_:)`, which restores synchronously. The
     app disables sudden and automatic termination so logout and
     shutdown always ask it.
   - Launch: the first pass is the crash recovery. With the effect off it
     restores; with it on it keeps baked files that are still right,
     re-bakes those made with other settings, and restores displays that
     no longer qualify.
   - Fast user switching: no pass runs while the session is inactive.
     The ledger keeps the originals, and a pass runs when the session
     returns.
10. **One copy.** `live(preferences:)` takes an `flock(2)` on
    `instance.lock` in Application Support before it reads the ledger,
    and returns `nil` when another process holds it; the app then quits.
    Two copies would share the ledger and the baked folder, and one
    could delete files the other set.
11. **Pruning.** After relevant changes, when no bake runs, baked files
    are deleted unless the ledger records them, a visible display shows
    them, or this run baked them. Never while the ledger has a problem,
    and never once a ledger may have been lost: one was set aside, or
    the ledger was missing while baked files existed (a lasting marker
    records it). The first run writes an empty ledger, so a later
    missing ledger means it was lost. A Space not visited since may
    still show a file only the lost ledger knew.
12. **Status.** `CoordinatorStatus` lists each screen's state and
    reason, restore failures and ledger problems. The legibility hint
    shows when the reported menu bar text is dark and a display has the
    overlay only (see decision 1 for what is not wired). Amended
    2026-12-03: the status also carries Reduce Transparency and Increase
    Contrast, read at `start()` and on
    `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification`
    (documented, posted to the workspace notification center). While
    either is on and a display has the effect, Settings › Displays notes
    that the bar may not look black. Both change how macOS draws the menu
    bar, and neither has been checked on screen (ADR 0001, open points),
    so the note says "may" and does not count as a problem. The
    notification updates the status only and runs no pass.

## Consequences

- A wallpaper the user changes is baked only at the next trigger. Until
  then the overlay covers the strip, and the text may be dark.
- Fill Screen is the only baked placement, and the platform behaviour
  this policy relies on is not verified on screen yet (ADR 0001, open
  points).
- Recorded baked files are never deleted, so the folder grows with each
  new original and setting: one copy per wallpaper for each corner
  radius and safety margin the user settled on, and per display mode. Once a ledger is lost, nothing is pruned
  again. A later item may drop entries whose original no Space shows
  any more.
- An original edited in place keeps its old bake until the next launch.
- A screen with no menu bar gets nothing, not even the overlay.
- The lock only excludes copies that share the container: a copy with
  another bundle identifier or outside the sandbox is not stopped.
- The live wiring (notifications, `NSWorkspace`, windows, the menu
  notification) is not covered by tests; the policy is, with fakes.
