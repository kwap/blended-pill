# Blended Pill

Blended Pill makes the menu bar solid black on Macs with a Dynamic Island
camera cutout, so the black pill blends into one continuous black bar.

> **Status: pre-alpha.** The app applies the effect and restores your
> wallpaper, and has its menu and Settings window, but it has not been
> checked on a real screen yet.

## What it does

On a MacBook Pro with the pill-shaped camera cutout, the island sits in
the middle of the menu bar and stands out against the wallpaper. Blended
Pill paints the menu bar area black on every built-in display with a
camera housing, and keeps the menu bar text light and legible.

- **Image wallpapers** (static images and third-party dynamic HEIC
  wallpapers that change with time, sun position or light/dark
  appearance) get a black strip baked into every frame. Dynamic
  wallpapers keep changing as before.
- **Apple's video and dynamic wallpapers** cannot be changed by an app
  that uses public APIs only. A black overlay sits between the wallpaper
  and the menu bar, and the wallpaper keeps animating.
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
you turn the black menu bar on there or in the menu.

The app uses public APIs only, runs in the App Sandbox, and does no work
while idle: it reacts to system notifications instead of polling.

## Requirements

- macOS 27 or later.
- A Mac whose built-in display has a camera housing. Settings can apply
  the effect to all displays.

## Install

Not released yet. It will be available in two forms, built from the same
source:

- On the Mac App Store, as a paid app, for convenience and automatic
  updates.
- As a free, signed and notarized download on the project's releases page.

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

## Known limitations

- With Apple's video and dynamic wallpapers, macOS picks the menu bar
  text color from the wallpaper itself. If the wallpaper is bright behind
  the menu bar, the text can turn dark on the black bar. The app then
  shows a hint in Settings › Displays. Choosing a darker wallpaper or
  style fixes it.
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
- macOS does not tell apps when you change the wallpaper. The app bakes a
  new wallpaper at the next Space switch, wake or display change, or when
  you open its menu. Until then the overlay covers the bar.
- The app runs in the App Sandbox, so it can read a wallpaper file
  outside its own folder only after you choose that file once with
  Settings › Displays › Allow Access to File…. Until then that display
  gets the overlay only. Allowing access does not change your wallpaper:
  only the file a display shows gets the black bar.
- Baked wallpapers that the app may still need to restore from are kept,
  so the app's folder grows a little with each new wallpaper and
  setting.
- Only one copy of the app runs at a time; a second one quits at once.
- Not yet checked on a real screen: that macOS reports "Fill Screen" the
  way the app expects (if not, wallpapers get the overlay only), that
  logging out restores your wallpaper, and that a placement you change
  while the effect is on is kept when the app restores your wallpaper.
- Below the bar, black corner fills match the rounded top corners of
  windows that span the full screen width. Narrower windows show the
  wallpaper at their corners as usual.

## FAQ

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
