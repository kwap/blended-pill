# Blended Pill

Blended Pill makes the menu bar solid black on Macs with a Dynamic Island
camera cutout, so the black pill blends into one continuous black bar.

Website: [kwap.io/blended-pill](https://kwap.io/blended-pill/)

> **Status: pre-release.** The app applies the effect, restores your
> wallpaper, and has its menu and Settings window. It passed a first short
> check on a real screen on 2026-12-07. There is no signed download yet.
> [docs/TESTING.md](docs/TESTING.md) lists what is not checked.

## Why

On a MacBook Pro with the pill-shaped camera cutout, the island sits in
the middle of the menu bar and stands out against the wallpaper. On
notched Macs, TopNotch hid the notch by baking a black strip into the
wallpaper, but it does not work on the new hardware. Blended Pill makes
the whole menu bar black, so the island disappears into it, and keeps
the menu bar text light and legible.

## What it does

Blended Pill paints the menu bar area black on every built-in display
with a camera housing.

- **Your own image wallpapers** (static images and third-party dynamic
  HEIC wallpapers that change with time, sun position or light/dark
  appearance) get a black strip baked into every frame. Dynamic
  wallpapers keep changing as before.
- **Apple's video and dynamic wallpapers** cannot be changed by an app
  that uses public APIs only. A black overlay sits between the wallpaper
  and the menu bar, and the wallpaper keeps animating.
- Below the bar, black corner fills match the rounded top corners of
  windows that fill the screen, so no wallpaper shows beside them.
- Turning the effect off, or quitting, restores your original wallpaper
  on the Space each display shows. Other Spaces get theirs back when you
  next visit them while the app runs with the effect off (see Known
  limitations).

The menu bar icon (a pill) has the on/off switch and one status line per
display. Settings has the options (which displays, corner radius, safety
margin), what happens on each display and why, and the wallpaper files.
A crowded menu bar can hide the icon behind the camera housing; open the
app again, for example from Spotlight, to show Settings.

At first launch a welcome window explains this. Nothing changes until
you turn the black menu bar on there or in the menu. "Open at login" in
the welcome window and in Settings › General starts the app when you log
in; it is off until you turn it on.

The app uses public APIs only, runs in the App Sandbox, collects no data
([PRIVACY.md](PRIVACY.md)), and does no work while idle: it reacts to
system notifications instead of polling.

## Requirements

- macOS 27 or later.
- A Mac whose built-in display has a camera housing. Settings can apply
  the effect to all displays.

## Install

Not released yet. It will come in two forms, built from the same source:

- **Mac App Store**, as a paid app, for convenience and automatic
  updates.
- **Free download** from the project's releases page: a disk image
  signed with Developer ID and notarized by Apple. Open it, drag Blended
  Pill to Applications, and open it from there.

On first launch a welcome window explains what the app changes and how
your wallpaper comes back. Nothing changes until you click Turn On Black
Menu Bar there, or turn it on later from the pill menu. If a display
shows one of your own image files, open the pill menu › Review Problems…
› Allow Access to File… and choose that file once, so the sandboxed app
may read it. To start the app when you log in, turn on "Open at login"
in the welcome window or in Settings › General; macOS may ask you to
allow it in System Settings › General › Login Items.

To uninstall: turn the black menu bar off and visit every Space on every
display, so all your original wallpapers are back. Turn "Open at login"
off. Then quit the app, move it to the Trash, and delete
`~/Library/Containers/io.kwap.blendedPill`.

## Build from source

You need Xcode 27.2 or later, XcodeGen and SwiftLint
(`brew install xcodegen swiftlint`).

```sh
make bootstrap   # checks the tools, generates BlendedPill.xcodeproj
make             # lint, test and build
```

The app is built to `build/DerivedData/Build/Products/Debug/Blended Pill.app`.
Local builds are ad-hoc signed and sandboxed. See
[CONTRIBUTING.md](CONTRIBUTING.md) for the details and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the code is organized.

Release builds:

| Command | Result |
| --- | --- |
| `make archive-direct DRY_RUN=1` | Release archive, ad-hoc signed, checked, and an unsigned disk image in `build/archive/dry-run/direct/`. Needs no Apple account. |
| `make archive-direct TEAM_ID=… NOTARY_PROFILE=…` | Developer ID signed, notarized and stapled disk image, checked with Gatekeeper. |
| `make archive-mas TEAM_ID=…` | Mac App Store archive and signed installer package, checked. Uploading is done by hand. |

The archive targets check the signature, the hardened runtime, the
entitlements (no `get-task-allow`) and the binary's use of private API.
Real runs write to `dist/<mas|direct>/<time>/`, which git ignores and
`make clean` keeps: keep each release's archive for its debug symbols.
`make archive-direct` signs the disk image with the certificate that
signed the app, so the team's Developer ID Application certificate and
its private key must be in this Mac's keychain (only the Account Holder
can create one; see [docs/APP_STORE.md](docs/APP_STORE.md)).
[docs/APP_STORE.md](docs/APP_STORE.md) lists what signing needs.

## Known limitations

- **Bright Apple wallpapers give a gray bar.** With Apple's video and
  dynamic wallpapers, macOS picks the menu bar text color from the
  wallpaper itself, and the app cannot bake black into them. Over a
  bright one the text turns dark, and the system lightens the black
  overlay to gray (measured: a gray bar with dark text at a contrast of
  3.8:1). The app then shows a hint in Settings › Displays. A darker
  wallpaper or style, or one of your own images, fixes it.
- **More black than the menu bar under some wallpapers.** Lossy image
  formats code pixels in blocks, and a black strip that ended inside a
  block would bleed gray into the menu bar. So the baked black ends on a
  block line: 32 pixels for HEIC, 16 for JPEG, none for PNG. On the
  built-in display, that adds about 3 pt of black below the menu bar for
  an image the size of the screen. HEIC images smaller than the screen
  are scaled up, and the extra black with them: about 23 pt for a
  2560 x 1600 HEIC and 46 pt for a 1280 x 800 one.
- macOS lets an app change the wallpaper of the visible Space only. When
  you turn the effect off or quit, Spaces you are not looking at keep the
  baked wallpaper until you visit them while the app runs with the effect
  off; it then puts your original back.
- Before you remove the app, turn the effect off and visit every Space
  on every display while it runs, so it can put all your original
  wallpapers back. Settings › General says so too. Removing the app can
  also remove its baked wallpapers, and a Space that still showed one
  loses its wallpaper.
- Only wallpapers shown with "Fill Screen" get the black bar baked in.
  With other placements the app shows the black overlay only.
- **Rotating pictures stop rotating.** When System Settings changes the
  picture from a folder or album ("Change picture"), macOS does not tell
  apps that a rotation is set, and may report only the current picture.
  If the app bakes that picture, the baked copy replaces the rotation,
  and turning the effect off brings back only that one picture. Choose
  the folder or album again in System Settings › Wallpaper to rotate
  again. If macOS reports the folder itself, the display gets the overlay
  only. What macOS reports has not been checked yet (docs/TESTING.md).
- macOS does not tell apps when you change the wallpaper. The app bakes a
  new wallpaper at the next Space switch, wake or display change, or when
  you open its menu. Until then the overlay covers the bar.
- The app runs in the App Sandbox, so it can read a wallpaper file
  outside its own folder only after you choose that file once with
  Settings › Displays › Allow Access to File…. Until then that display
  gets the overlay only. Allowing access does not change your wallpaper:
  only the file a display shows gets the black bar.
- **Baked copies accumulate.** A baked wallpaper the app may still need
  to restore from is never deleted, because a Space you are not looking
  at may show it. Each new wallpaper, and each corner radius, safety
  margin or display resolution you settle on, adds one copy per
  wallpaper, from a few to tens of megabytes each (large dynamic HEICs).
  The app waits until you stop stepping the corner radius or safety
  margin, about a second, so the values in between are not baked. To
  free the space, restore every Space and delete the app's folder as in
  the uninstall steps above.
- **Reduce Transparency and Increase Contrast** (System Settings ›
  Accessibility › Display) change how macOS draws the menu bar. With
  either on, the bar may not look fully black; this has not been checked
  yet. Settings › Displays shows a note while one of them is on.
- With no window open, the desktop shows rounded black corners under the
  bar (the corner fills). Set the corner radius to 0 pt to turn them
  off. Narrower windows show the wallpaper at their corners as usual.
- Only one copy of the app runs at a time; a second one quits at once.
- Not yet checked on a real screen: the baked wallpapers themselves
  (static and dynamic HEIC, JPEG, PNG) as macOS shows them; that macOS
  reports "Fill Screen" the way the app expects (if not, wallpapers get
  the overlay only); that logging out restores your wallpaper; that a
  placement you change while the effect is on is kept when the app
  restores your wallpaper; how the bar behaves with an auto-hiding menu
  bar; the welcome window's layout on small scaled resolutions; Open at
  login with a local build; and how macOS 27 draws the app icon.

## FAQ

**I installed it and nothing changed. Why?**
The black menu bar is off until you turn it on, so nothing changes
before you have read what it does. Click Turn On Black Menu Bar in the
welcome window, or Black Menu Bar in the pill menu.

**Why is my menu bar gray with dark text?**
Your wallpaper is one of Apple's, and bright behind the menu bar. See the
first known limitation: choose a darker wallpaper or style (for example
the Dark version), or one of your own images with Fill Screen.

**Why is there more black below the menu bar than the menu bar itself?**
Your wallpaper is a HEIC or JPEG, and the black ends on the format's
block line so no gray bleeds into the menu bar. Small HEICs show more,
because macOS scales them up. A PNG, or a HEIC at the screen's size,
shows the least.

**Why does the app ask me to choose my wallpaper file?**
It runs in the App Sandbox, which lets it read only files you hand it.
Choosing the file once is enough; it does not change your wallpaper.

**How do I get my original wallpaper back?**
Turn the black menu bar off, or quit the app. Visit your other Spaces
while it runs with the effect off. If the app is gone, choose your
wallpaper again in System Settings › Wallpaper.

**Does it collect data or use the network?**
No. It has no network access at all. See [PRIVACY.md](PRIVACY.md).

**Does it work on Macs with a notch, or on external displays?**
It is made for the Dynamic Island cutout. Settings › General › Apply to ›
All displays applies it to every display; that has not been tested on
notched Macs.

**Does it slow down my Mac or drain the battery?**
No. It does nothing while idle and reacts only to system events, such as
a display or Space change. Baking costs some work once per wallpaper and
setting; the result is kept.

**Why not use private APIs to change the menu bar directly?**
The app has to pass App Store review and keep working after system
updates. Public APIs are the only stable choice.

**Why is it paid on the App Store if it is open source?**
The App Store copy pays for convenience: signed builds and automatic
updates. You can always build it yourself for free.

## Contributing

Contributions are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md)
and accept the [Contributor License Agreement](CLA.md) in your first pull
request.

## License

Copyright © 2026 Piotr Kwapin.

Blended Pill is free software under the
[GNU General Public License v3.0 only](LICENSE) (GPL-3.0-only).
