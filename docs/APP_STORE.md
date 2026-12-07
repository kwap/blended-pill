# Mac App Store listing (draft)

A draft for the owner. Nothing here has been entered in App Store
Connect. Field limits are App Store Connect's; the numbers in brackets
are the current lengths.

## App information

| Field | Draft |
| --- | --- |
| Name (30) | Blended Pill [12]. The working name in `Config/Identity.xcconfig`; decide the final one before the first upload. |
| Subtitle (30) | Black menu bar for the island [29] |
| Bundle ID | `io.kwap.blendedPill` |
| SKU | `blendedpill-mac` (any unique text; never shown) |
| Primary language | English (U.S.) |
| Category | Utilities (matches `LSApplicationCategoryType` in `Config/Shared.xcconfig`) |
| Age rating | 4+: answer "None" to every question |
| Copyright | 2026 Piotr Kwapin |
| Price | See [Price](#price) |
| Version | 0.1.0, build 1, from `Config/Identity.xcconfig`. The build number must grow with every upload. |

### Promotional text (170)

> Make the menu bar solid black so the camera housing disappears. Works
> with your own photos, dynamic HEIC wallpapers and Apple's moving
> wallpapers.

[146]

### Description (4000)

> Blended Pill makes the menu bar of your MacBook Pro solid black, so the
> camera housing at the top of the screen disappears into one continuous
> black bar.
>
> On Macs with the pill-shaped camera cutout, the island sits in the
> middle of the menu bar and stands out against your wallpaper. Blended
> Pill paints the area behind the menu bar black on every display with a
> camera housing. The pill blends in, and the menu bar text stays light
> and easy to read.
>
> • Works with your own wallpapers: photos and dynamic HEIC wallpapers
> that change with the time of day, the sun, or Light and Dark
> appearance. The black bar is baked into every frame, and dynamic
> wallpapers keep changing as before.
> • Works with Apple's wallpapers, including the moving ones: a black
> layer covers the menu bar area while the wallpaper keeps playing.
> • Puts your original wallpaper back when you turn it off or quit.
> • Black corners below the bar match the rounded corners of windows that
> fill the screen. Adjustable, or off.
> • Shows what it does on each display in plain language, and gives a
> hint when macOS picks dark menu bar text.
> • Displays with a camera housing only, or all displays.
> • Lives in the menu bar, with no Dock icon, and opens at login if you
> want it to.
> • Changes nothing until you turn it on.
> • Uses no energy while idle: it reacts to system events instead of
> checking all the time.
> • Private: collects no data and has no network access.
> • Open source under the GNU GPL. This copy pays for signed builds and
> updates.
>
> Good to know
> • With Apple's built-in wallpapers, macOS picks the menu bar text color
> from the wallpaper itself. Over a bright Apple wallpaper the bar looks
> gray with dark text. Choose a darker wallpaper or style, or one of your
> own images.
> • macOS lets apps change the wallpaper of the Space you are looking at
> only. Other Spaces get your original back when you next visit them.
> • The app is sandboxed: allow each of your own wallpaper files once in
> Settings.

### Keywords (100)

`menu bar,menubar,black,island,camera,cutout,notch,wallpaper,dynamic,blackout,hide,dark,top bar,heic` [99]

Leave out the app name and the category: the App Store searches those
already. Apple's trademarks (MacBook, Dynamic Island) are left out of the
keywords on purpose; the description names MacBook Pro only to say which
Macs it is for.

### What's New

> First release.

## App Review information

### Notes for the reviewer

> Blended Pill makes the menu bar area solid black so the camera housing
> of new MacBook Pro displays blends into it. It is a menu bar app (pill
> icon) with no Dock icon. At first launch a welcome window explains it;
> nothing changes until you click "Turn On Black Menu Bar" there (or
> "Black Menu Bar" in the pill menu).
>
> To see it on a Mac without a camera housing: click the pill icon ›
> Settings… › General › Apply to › All displays.
>
> To see a wallpaper being processed: set one of your own JPEG, PNG or
> HEIC images as the wallpaper with "Fill Screen" in System Settings ›
> Wallpaper, then click the pill icon › Review Problems… › Allow Access
> to File… and choose that image. The app writes a copy with a black bar
> into its container and sets it as the wallpaper. Turning the effect off
> or quitting puts the original wallpaper back. Apple's own wallpapers
> are never changed: a black, click-through window covers the menu bar
> area instead.
>
> No account, no network access, no data collection, no in-app
> purchase. The source code is public under GPL-3.0: <repository URL>.
>
> Public APIs only:
> - AppKit: NSStatusItem and NSMenu; NSWindow (borderless,
>   ignoresMouseEvents, level CGWindowLevelForKey(.desktopWindow) + 1,
>   collection behavior canJoinAllSpaces/stationary/ignoresCycle,
>   sharingType readOnly) with a CAShapeLayer; NSScreen (frame,
>   visibleFrame, safeAreaInsets, auxiliaryTopLeftArea and
>   auxiliaryTopRightArea, backingScaleFactor, localizedName);
>   NSMenu.menuBarHeight; NSWorkspace desktopImageURL(for:),
>   desktopImageOptions(for:) and setDesktopImageURL(_:for:options:);
>   NSOpenPanel; effectiveAppearance; the documented notifications
>   NSApplication.didChangeScreenParametersNotification and
>   NSWorkspace activeSpaceDidChange, didWake, screensDidWake,
>   sessionDidBecomeActive and sessionDidResignActive.
> - ImageIO (CGImageSource, CGImageDestination, image metadata) and
>   CoreGraphics to draw the black bar into the wallpaper copies.
> - Foundation: UserDefaults, FileManager, security-scoped bookmarks
>   (read-only).
> - CryptoKit SHA-256 to name cached files (hashing only, no
>   encryption).
> - CGDisplayCreateUUIDFromDisplayID to recognize displays.
> - ServiceManagement: SMAppService.mainApp register() and
>   unregister() for "Open at login", only when the user flips that
>   switch (off by default), and openSystemSettingsLoginItems() when
>   macOS asks for approval.
>
> Entitlements: com.apple.security.app-sandbox and
> com.apple.security.files.user-selected.read-only (to read the
> wallpaper file the user chooses). No private API, no Apple Events, no
> helper tools.

Fill in the repository URL before sending.

### Contact

The owner's name, phone and email (App Store Connect requires them; not
shown to customers).

## App Privacy

- **Data collection**: "No, we do not collect data from this app."
  The app has no network access and sends nothing (see
  [PRIVACY.md](../PRIVACY.md)).
- **Privacy policy URL** (required): publish `PRIVACY.md`, for example
  as its page in the public repository, and enter that URL.
- **Privacy manifest**: `Config/PrivacyInfo.xcprivacy` declares no
  tracking, no collected data, the UserDefaults required-reason API
  (`CA92.1`), and the file timestamp API (`3B52.1`): the app reads the
  size and modification date of a wallpaper file the user gave it access
  to, to try a failed bake again only once the file changed. No other
  required-reason API was found in the code (2026-12-03).

## Export compliance

The app uses no encryption: its only cryptography is SHA-256 hashing,
which is exempt, and it has no network access.
`INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` in
`Config/Shared.xcconfig` puts `ITSAppUsesNonExemptEncryption = false`
into the Info.plist, so App Store Connect does not ask for every build.

## Price

A suggestion for the owner, who decides.

- **One-time purchase, USD 2.99** (or the matching price point in other
  storefronts), no subscription and no in-app purchase.
- Why: it does one job well, and anyone can build it for free from the
  source, so the price pays for convenience (signed builds, automatic
  updates). Small menu bar utilities on the Mac App Store mostly cost
  between USD 0.99 and 4.99. A low price keeps the step from "nice idea"
  to "buy" small.
- Alternatives: USD 1.99 for more volume, USD 4.99 if it is presented as
  a polished utility with support.
- Join the App Store Small Business Program first: the commission drops
  from 30 % to 15 %.

## Screenshots

At least one is required, in 16:10: 1280 x 800, 1440 x 900, 2560 x 1600
or 2880 x 1800 pixels. Up to ten. Suggested set, on the built-in display
in a clean user account (the menu bar shows app names and status items):

1. Before and after: the island against a bright wallpaper, then
   blended into the black bar.
2. The black bar over a dynamic wallpaper at two times of day.
3. The pill menu with the on/off switch and the per-display status.
4. The welcome window.
5. Settings › General (on/off, displays, corner radius, safety margin,
   Open at login).
6. Settings › Displays with the plain-language status.

The built-in display is 3472 x 2266 pixels, a little taller than
16:10: crop full-screen shots to 3472 x 2170, then scale them to
2880 x 1800.

## Still needed from the owner

1. **Team ID**: set `DEVELOPMENT_TEAM` in `Config/Identity.xcconfig`, or
   pass `TEAM_ID=<Team ID>` to `make archive-mas` and `make
   archive-direct`.
2. **Certificates**: sign in to the team's account in Xcode › Settings ›
   Accounts. Automatic signing then creates the Apple Distribution and
   Mac Installer Distribution certificates and the Mac App Store
   profile. The Developer ID Application certificate for the DMG can
   only be created by the Account Holder, and it must be in the keychain
   of the Mac that runs `make archive-direct`, with its private key:
   the script signs the DMG with the certificate that signed the app (by
   its SHA-1). A cloud-managed certificate has no local key; then create
   one in Xcode › Settings › Accounts › Manage Certificates, or import
   it as a `.p12` from the Mac that made it.
3. **Notarization profile** for `make archive-direct`: run once
   `xcrun notarytool store-credentials <profile name> --apple-id <Apple ID> --team-id <Team ID>`
   with an app-specific password from account.apple.com, then pass
   `NOTARY_PROFILE=<profile name>`.
4. **App Store Connect app record**: New App › macOS, with the bundle
   ID, name, SKU and primary language above. The bundle ID's App ID is
   registered by the first archive with automatic signing.
5. **App icon check**: the icon is in the asset catalog (ADR 0009). Look
   at it on macOS 27 (not checked yet); if the system draws it inside a
   frame, consider an Icon Composer icon before the first upload.
6. **Screenshots** (above), **privacy policy URL** and **support URL**
   (for example the repository's issues page).
7. **Final name** and bundle ID, decided before the first upload:
   changing the bundle ID later orphans the App Store record and every
   user's settings (ADR 0002).
8. **Price** and the Small Business Program.
9. **Checks** in [docs/TESTING.md](TESTING.md), including its release
   builds, then the upload: open the archive from
   `make archive-mas` in Xcode's Organizer, Validate App, Distribute App.
