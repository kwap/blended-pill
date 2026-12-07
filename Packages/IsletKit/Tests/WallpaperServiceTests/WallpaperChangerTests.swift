import DisplayGeometry
import Foundation
import Testing

@testable import WallpaperService

/// Applying a processed file records the user's original first, and
/// restoring sets exactly that original back, on every Space and display
/// where the processed file shows up, and nowhere else.
@MainActor
@Suite("Applying and restoring")
struct WallpaperChangerTests {
    let folder: TestFolder
    let desktop = FakeDesktop()
    let access = FakeFileAccess()
    let dunes: URL
    let baked: URL

    init() throws {
        folder = try TestFolder()
        dunes = try folder.picture("Dunes.heic")
        baked = try folder.processed("Dunes-black.heic")
    }

    var ledgerOnDisk: [LedgerEntry] {
        LedgerStore(url: folder.ledger).load().entries
    }

    @Test("The original is on disk before the processed file is set, and comes back with its options")
    func applyThenRestore() throws {
        desktop.attach(builtIn, showing: dunes, options: fit)
        let changer = makeChanger(desktop, folder, access: access)
        let bookmark = Data("bookmark".utf8)
        let expected = OriginalWallpaper(url: dunes, options: fit, bookmark: bookmark)
        var ledgerAtSet: [LedgerEntry] = []
        // Capture lists keep these closures from retaining the suite, which owns the desktop.
        desktop.beforeSet = { [ledger = folder.ledger] _, _ in ledgerAtSet = LedgerStore(url: ledger).load().entries }

        try changer.apply(baked, to: builtIn, originalBookmark: bookmark)

        #expect(ledgerAtSet == [LedgerEntry(processedFile: baked, original: expected, displays: [builtIn])])
        #expect(desktop.shown(on: builtIn) == DesktopImage(url: baked, options: fit))

        var accessAtSet: URL?
        desktop.beforeSet = { [access] _, _ in accessAtSet = access.heldFor }
        let outcome = try changer.restore(builtIn)

        #expect(outcome == .restored(expected))
        #expect(desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fit))
        #expect(accessAtSet == dunes)
        #expect(access.requests.last == FakeFileAccess.Request(url: dunes, bookmark: bookmark))
    }

    @Test("The processed file can be set with its own options")
    func ownOptions() throws {
        desktop.attach(builtIn, showing: dunes, options: fit)
        let changer = makeChanger(desktop, folder)

        try changer.apply(baked, to: builtIn, options: fill)

        #expect(desktop.shown(on: builtIn) == DesktopImage(url: baked, options: fill))
        #expect(changer.entries.first?.original.options == fit)
    }

    @Test("Applying a file the display already shows changes nothing")
    func applyTwice() throws {
        desktop.attach(builtIn, showing: dunes)
        let changer = makeChanger(desktop, folder)

        try changer.apply(baked, to: builtIn)
        try changer.apply(baked, to: builtIn)

        #expect(desktop.sets.count == 1)
        #expect(changer.entries.count == 1)
    }

    @Test("A wallpaper the user chose meanwhile is left alone, and the entry kept")
    func userChangedWallpaper() throws {
        let beach = try folder.picture("Beach.jpg")
        desktop.attach(builtIn, showing: dunes)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        desktop.userChooses(beach, on: builtIn)

        #expect(try changer.restore(builtIn) == .notOurs)
        #expect(desktop.shown(on: builtIn)?.url == beach)
        #expect(desktop.sets.count == 1)
        #expect(changer.entries.map(\.processedFile) == [baked])
    }

    @Test("Re-applying over a processed file keeps the user's original, never the app's output")
    func reapplyKeepsOriginal() throws {
        let rebaked = try folder.processed("Dunes-black-taller.heic")
        desktop.attach(builtIn, showing: dunes, options: fit)
        let changer = makeChanger(desktop, folder)

        try changer.apply(baked, to: builtIn)
        try changer.apply(rebaked, to: builtIn)

        #expect(ledgerOnDisk.map(\.original.url) == [dunes, dunes])
        #expect(desktop.shown(on: builtIn) == DesktopImage(url: rebaked, options: fit))
        #expect(try changer.restore(builtIn) == .restored(OriginalWallpaper(url: dunes, options: fit)))
    }

    @Test(
        "Only a readable image file or a recorded processed file is replaced",
        arguments: [
            ("/System/Library/CoreServices/DefaultDesktop.heic", WallpaperKind.placeholder),
            ("/Users/someone/Library/Application Support/com.apple.mobileAssetDesktop/Catalina.heic", .systemAsset),
            ("/Users/someone/Movies/Beach.mov", .video),
            ("/Users/someone/Pictures/Elsewhere.jpg", .unreadable),
        ])
    func refusesWhatCannotBeRestored(path: String, kind: WallpaperKind) throws {
        desktop.attach(builtIn, showing: URL(filePath: path))
        let changer = makeChanger(desktop, folder)

        #expect(throws: WallpaperServiceError.notReplaceable(kind)) {
            try changer.apply(baked, to: builtIn)
        }
        #expect(desktop.sets.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.ledger.path))
    }

    @Test("Only an existing file from the processed directory is applied")
    func refusesForeignFiles() throws {
        let missing = folder.processedDirectory.appending(path: "Missing.heic")
        desktop.attach(builtIn, showing: dunes)
        let changer = makeChanger(desktop, folder)

        #expect(throws: WallpaperServiceError.notAProcessedFile(dunes)) {
            try changer.apply(dunes, to: builtIn)
        }
        #expect(throws: WallpaperServiceError.notAProcessedFile(missing)) {
            try changer.apply(missing, to: builtIn)
        }
        #expect(desktop.sets.isEmpty)
    }

    @Test("Every Space that shows a processed file is restored once it becomes visible")
    func spaces() throws {
        let beach = try folder.picture("Beach.jpg")
        let bakedBeach = try folder.processed("Beach-black.jpg")
        let image = { (url: URL) in DesktopImage(url: url, options: fill) }
        desktop.attach(builtIn, spaces: [image(dunes), image(dunes), image(beach)])
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        desktop.switchSpace(of: builtIn, to: 1)
        try changer.apply(baked, to: builtIn)
        desktop.switchSpace(of: builtIn, to: 2)
        try changer.apply(bakedBeach, to: builtIn)

        // Turned off on Space 3: only the current Space changes.
        _ = changer.restoreAll()
        #expect(desktop.shown(on: builtIn, space: 0) == image(baked))
        // The other Spaces are restored when the user visits them.
        desktop.switchSpace(of: builtIn, to: 0)
        #expect(try changer.restore(builtIn) == .restored(OriginalWallpaper(url: dunes, options: fill)))
        desktop.switchSpace(of: builtIn, to: 1)
        #expect(try changer.restore(builtIn) == .restored(OriginalWallpaper(url: dunes, options: fill)))

        #expect((0...2).map { desktop.shown(on: builtIn, space: $0) } == [image(dunes), image(dunes), image(beach)])
        #expect(changer.entries.count == 2)
    }

    @Test("A newer bookmark for the same original replaces the recorded one; a missing one does not")
    func refreshesBookmark() throws {
        let image = DesktopImage(url: dunes, options: fill)
        desktop.attach(builtIn, spaces: [image, image, image])
        let changer = makeChanger(desktop, folder)

        try changer.apply(baked, to: builtIn, originalBookmark: Data("old".utf8))
        desktop.switchSpace(of: builtIn, to: 1)
        try changer.apply(baked, to: builtIn, originalBookmark: Data("new".utf8))
        desktop.switchSpace(of: builtIn, to: 2)
        try changer.apply(baked, to: builtIn)

        #expect(ledgerOnDisk.map(\.original.bookmark) == [Data("new".utf8)])
    }

    @Test("Re-applying over a processed file keeps the bookmark recorded for the new file")
    func reapplyKeepsBookmark() throws {
        let taller = try folder.processed("Dunes-black-taller.heic")
        let image = DesktopImage(url: dunes, options: fill)
        desktop.attach(builtIn, spaces: [image, image])
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn, originalBookmark: Data("old".utf8))
        desktop.switchSpace(of: builtIn, to: 1)
        try changer.apply(taller, to: builtIn, originalBookmark: Data("new".utf8))
        desktop.switchSpace(of: builtIn, to: 0)

        // Space 0 shows `baked`, whose entry holds the old bookmark. The
        // caller's bookmark is ignored there, and the old one is not copied
        // over the newer one recorded for `taller`.
        try changer.apply(taller, to: builtIn, originalBookmark: Data("ignored".utf8))

        #expect(ledgerOnDisk.map(\.original.bookmark) == [Data("old".utf8), Data("new".utf8)])
        #expect(desktop.shown(on: builtIn)?.url == taller)
    }

    // The second case: desktopImageOptions(for:) returned nil or an empty
    // dictionary, which must not turn Fill Screen into Fit to Screen.
    @Test(
        "Restoring keeps the options chosen while the processed file showed; with none reported, the recorded ones",
        arguments: [(fit, fit), (WallpaperOptions(), fill)])
    func restoreKeepsShownOptions(shown: WallpaperOptions, restored: WallpaperOptions) throws {
        desktop.attach(builtIn, showing: dunes, options: fill)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        desktop.userChooses(baked, options: shown, on: builtIn)

        let outcome = try changer.restore(builtIn)

        #expect(outcome == .restored(OriginalWallpaper(url: dunes, options: fill)))
        #expect(desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: restored))
    }

    @Test("A processed file recorded for other options is not applied on another Space")
    func conflictingOptions() throws {
        desktop.attach(
            builtIn, spaces: [DesktopImage(url: dunes, options: fill), DesktopImage(url: dunes, options: fit)])
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        desktop.switchSpace(of: builtIn, to: 1)

        #expect(throws: WallpaperServiceError.conflictingOriginal(processedFile: baked, recorded: dunes)) {
            try changer.apply(baked, to: builtIn)
        }
        #expect(desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fit))
        #expect(changer.entries.map(\.original.options) == [fill])
    }

    @Test("An unplugged display keeps its entry and is restored when it is plugged back in")
    func hotPlug() throws {
        desktop.attach(builtIn, showing: dunes)
        desktop.attach(external, showing: dunes)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        try changer.apply(baked, to: external)
        desktop.unplug(external)

        let results = changer.restoreAll()

        #expect(Array(results.keys) == [builtIn])
        #expect(throws: WallpaperServiceError.displayNotConnected(external)) {
            try changer.restore(external)
        }
        #expect(changer.entries.first?.displays == [builtIn, external])

        desktop.plugIn(external)
        #expect(try changer.restore(external) == .restored(OriginalWallpaper(url: dunes, options: fill)))
        #expect(desktop.shown(on: external)?.url == dunes)
    }

    @Test("A failed set while restoring is reported, keeps the processed file and entry, and others still restore")
    func restoreSetFails() throws {
        desktop.attach(builtIn, showing: dunes)
        desktop.attach(external, showing: dunes)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        try changer.apply(baked, to: external)
        desktop.beforeSet = { _, display in
            if display == builtIn { throw FakeDesktop.Refusal() }
        }

        let results = changer.restoreAll()

        #expect(throws: WallpaperServiceError.setFailed(builtIn, reason: "Refusal()")) {
            try results[builtIn]?.get()
        }
        #expect(try results[external]?.get() == .restored(OriginalWallpaper(url: dunes, options: fill)))
        #expect(desktop.shown(on: builtIn)?.url == baked)
        #expect(changer.entries.count == 1)
    }

    @Test("A missing original is reported and not set")
    func missingOriginal() throws {
        desktop.attach(builtIn, showing: dunes)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        try FileManager.default.removeItem(at: dunes)

        #expect(throws: WallpaperServiceError.originalUnavailable(dunes)) {
            try changer.restore(builtIn)
        }
        #expect(desktop.shown(on: builtIn)?.url == baked)
        #expect(changer.entries.count == 1)
    }

    @Test("Denied access to the original is reported and nothing is set")
    func accessDenied() throws {
        desktop.attach(builtIn, showing: dunes)
        let changer = makeChanger(desktop, folder, access: access)
        try changer.apply(baked, to: builtIn)
        access.denies = true

        #expect(throws: FakeFileAccess.Denied.self) {
            try changer.restore(builtIn)
        }
        #expect(desktop.shown(on: builtIn)?.url == baked)
    }

    @Test("A failed set while applying is reported and leaves the original")
    func applySetFails() throws {
        desktop.attach(builtIn, showing: dunes)
        let changer = makeChanger(desktop, folder)
        desktop.beforeSet = { _, _ in throw FakeDesktop.Refusal() }

        #expect(throws: WallpaperServiceError.setFailed(builtIn, reason: "Refusal()")) {
            try changer.apply(baked, to: builtIn)
        }
        #expect(desktop.shown(on: builtIn)?.url == dunes)
        #expect(try changer.restore(builtIn) == .notOurs)
    }
}
