# Contributing

Thanks for helping. This page covers the license, the setup, and the rules
every change has to meet.

## License and CLA

Blended Pill is licensed under [GPL-3.0-only](LICENSE). The same app is
also sold on the Mac App Store, whose terms are not compatible with the
GPL. So every contribution needs the
[Contributor License Agreement](CLA.md). You keep your copyright and give
the maintainer a license that also covers distribution under other terms.

To accept it, put this sentence in the description of your first pull
request:

> I have read the Contributor License Agreement in CLA.md (version 1.0)
> and I accept it for this and all my future contributions to Blended Pill.

Pull requests without it cannot be merged.

## Setup

You need macOS 27 and Xcode 27.2 or later, plus
[XcodeGen](https://github.com/yonaskolb/XcodeGen) and
[SwiftLint](https://github.com/realm/SwiftLint) (`brew install xcodegen swiftlint`).
`swift format` comes with Xcode.

```sh
make bootstrap   # checks the tools, generates BlendedPill.xcodeproj
make             # lint, test, build: the gate every change must pass
```

The Xcode project is generated from `project.yml` and is not in Git. Run
`make generate` after pulling. Change build settings in `Config/*.xcconfig`,
not in the Xcode UI, or they are lost on the next generation. The app name,
bundle ID, team and version live only in `Config/Identity.xcconfig`.

| Command | What it does |
| --- | --- |
| `make lint` | SwiftLint, `swift format lint`, private API source scan |
| `make format` | Rewrites Swift sources with `swift format` |
| `make test` | IsletKit tests and the tool self-tests |
| `make build` | Builds the app, fails on any warning or an out-of-date String Catalog, scans the binary for private API |
| `make verify` | Screenshot check of the menu bar (needs an unlocked screen and Screen Recording permission for the terminal) |
| `make strings` | Updates the String Catalogs from the strings the last build found in the code |
| `make coverage` | IsletKit line coverage; keep it at 80 % or more |
| `make archive-direct DRY_RUN=1` | Release archive with the distribution checks and an unsigned DMG, without an Apple account |

Manual tests that need a person at the Mac are in
[docs/TESTING.md](docs/TESTING.md).

User-facing text belongs in a String Catalog (English only for now):
`Text("...")` and `String(localized:)` in the app, and
`LocalizedStringResource(..., bundle: #bundle)` in the package. After
adding or changing text, run `make build`, then `make strings`, and commit
the catalog changes.

## Rules

- **Public API only.** No private frameworks, `dlopen`, lookups by name
  of private classes or selectors, or undocumented behavior. It must pass
  App Store review. `Tools/check-private-api` catches the obvious cases;
  reviewers catch the rest.
- **App Sandbox.** Do not add an entitlement without updating
  [ADR 0005](docs/adr/0005-sandbox-signing-privacy.md).
- **No polling.** React to notifications.
- **No third-party runtime dependencies.** Build tools must be
  GPL-compatible.
- **Swift 6, strict concurrency, no warnings.**
- **Logic goes in `Packages/IsletKit`**, behind protocols, with tests
  (Swift Testing). The app target only wires things together. Read
  [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) first.
- **Document every public declaration** with a DocC comment.
- **Architecture changes need an ADR** in [docs/adr](docs/adr/README.md).
- Update `README.md`, `docs/ARCHITECTURE.md` and `CHANGELOG.md`
  (under "Unreleased") when behavior changes.

## Branches and commits

- One change per branch: `feat/<name>`, `fix/<name>`, `docs/<name>`.
- [Conventional Commits](https://www.conventionalcommits.org/):
  `feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `build:`, `chore:`.
  Imperative mood, subject at most 50 characters. Use the body for the
  why when it is not obvious.
- Squash fixups before asking for review.
- For visual changes, attach before and after screenshots of the menu
  bar.

## Pull request checklist

- [ ] `make lint test build` passes with no warnings.
- [ ] New or changed behavior has tests.
- [ ] Public declarations have DocC comments.
- [ ] Docs and `CHANGELOG.md` are updated.
- [ ] CLA accepted (first pull request only).
