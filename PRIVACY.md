# Privacy

Blended Pill collects no data. It has no network access, so nothing you
do with it leaves your Mac.

This statement covers the app itself, in both of its forms: the Mac App
Store copy and the copy from the project's releases page. Effective
2026-12-03.

## What the app does not do

- It never connects to the internet. The App Sandbox gives it no network
  access at all.
- No analytics, no crash reporting service, no advertising, no tracking,
  no accounts, no in-app purchases.
- It does not capture the screen and does not look at other apps'
  windows.

## What the app reads

- **Display information** from macOS: size, scale, menu bar height,
  whether a display has a camera housing, and its name (shown in
  Settings).
- **The wallpaper setting** of each display: which file it shows and how
  it is placed, through the macOS wallpaper API.
- **Wallpaper image files**, only those it may read: files inside its own
  folder, and a file you choose yourself with Allow Access to File… in
  Settings.
- **The menu bar text color** macOS chose (light or dark), to tell you
  when the text is hard to read.

## What the app stores, on your Mac only

Everything lives inside the app's sandbox folder,
`~/Library/Containers/io.kwap.blendedPill/`:

- Your settings: effect on or off, which displays, corner radius, safety
  margin, whether the welcome window was answered.
- For each display, a read-only bookmark to the wallpaper file you chose,
  so the app can read it again after a restart.
- Copies of your wallpapers with the black bar baked in, and a record of
  the original each copy replaced (its location and placement), so the
  app can put your original back. When you gave the app access to the
  original, the record also keeps a security-scoped bookmark to it: a
  read-only link that lets the app find and read that file again after
  a restart, even if you moved or renamed it. Turning the black menu
  bar off does not delete the record; deleting the app's folder (below)
  does.

Like every app, it writes messages to the macOS log on your Mac. Error
details that could name your files are marked private, so macOS hides
them.

"Open at login" is not stored by the app: when you turn it on, macOS
keeps the app in its list of login items (System Settings › General ›
Login Items), and the app reads it from there.

## What the app changes

Nothing, until you turn the black menu bar on. Then only the wallpaper
of a display that shows one of your own image files: the app replaces it
with its baked copy and puts the original back when you turn the effect
off or quit. It never changes Apple's wallpapers. The only other setting
it changes is its own login item, and only when you flip "Open at
login".

## The Mac App Store

If you get the app from the Mac App Store, Apple handles the purchase.
Apple may give the developer aggregate numbers such as downloads and
sales, and, if you chose to share with app developers, crash reports and
usage data that Apple collects. The app itself sends nothing. See
Apple's privacy policy for what Apple collects.

## Removing everything

1. Turn the black menu bar off and visit every Space on every display, so
   all your original wallpapers are back.
2. Turn "Open at login" off, quit the app and move it to the Trash.
3. Delete the folder `~/Library/Containers/io.kwap.blendedPill`.

## Questions and changes

Ask questions in the project's issue tracker. Changes to this statement
are recorded in the project's history, with a new effective date.
