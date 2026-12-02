# Blended Pill

Blended Pill makes the menu bar solid black on Macs with a Dynamic Island
camera cutout, so the black pill blends into one continuous black bar.

> **Status: pre-alpha.** This is the project scaffold. The app builds and
> shows a menu bar item, but does not black out anything yet.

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
- Turning the effect off, or quitting, restores your original wallpaper.

The app uses public APIs only, runs in the App Sandbox, and does no work
while idle: it reacts to system notifications instead of polling.

## Requirements

- macOS 27 or later.
- A Mac whose built-in display has a camera housing. An option to apply
  the effect to all displays is planned.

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
  the menu bar, the text can turn dark on the black bar. The app will show
  a hint when this happens. Choosing a darker wallpaper or style fixes it.
- macOS lets an app change the wallpaper of the visible Space only. When
  you turn the effect off or quit, Spaces you are not looking at keep the
  baked wallpaper until you visit them while the app runs; it then puts
  your original back.
- Before you remove the app, turn the effect off and visit every Space
  on every display while it runs, so it can put all your original
  wallpapers back. Removing the app also removes its baked wallpapers, and
  a Space that still showed one loses its wallpaper.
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
