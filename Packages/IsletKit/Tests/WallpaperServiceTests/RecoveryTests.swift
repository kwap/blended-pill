import DisplayGeometry
import Foundation
import Testing

@testable import WallpaperService

/// A crash, or a damaged or missing ledger, never costs the user a
/// wallpaper the app could still restore, and never makes the app record
/// its own output as an original.
///
/// A relaunch is a new ``WallpaperChanger`` on the same ledger file.
@MainActor
@Suite("Crash recovery and the ledger")
struct RecoveryTests {
    let folder: TestFolder
    let desktop = FakeDesktop()
    let dunes: URL
    let baked: URL

    init() throws {
        folder = try TestFolder()
        dunes = try folder.picture("Dunes.heic")
        baked = try folder.processed("Dunes-black.heic")
    }

    @Test("After a crash, the next launch restores the original")
    func crashAfterSet() throws {
        desktop.attach(builtIn, showing: dunes, options: fit)
        try makeChanger(desktop, folder).apply(baked, to: builtIn)

        let relaunched = makeChanger(desktop, folder)
        let results = relaunched.restoreAll()

        #expect(relaunched.ledgerProblem == nil)
        #expect(try results[builtIn]?.get() == .restored(OriginalWallpaper(url: dunes, options: fit)))
        #expect(desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fit))
    }

    @Test("A crash between writing the ledger and setting the wallpaper leaves the original alone")
    func crashBeforeSet() throws {
        desktop.attach(builtIn, showing: dunes, options: fit)
        desktop.beforeSet = { _, _ in throw FakeDesktop.Crash() }
        #expect(throws: (any Error).self) {
            try makeChanger(desktop, folder).apply(baked, to: builtIn)
        }
        desktop.beforeSet = nil

        let relaunched = makeChanger(desktop, folder)
        let results = relaunched.restoreAll()

        #expect(relaunched.entries.map(\.processedFile) == [baked])
        #expect(try results[builtIn]?.get() == .notOurs)
        #expect(desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fit))
        #expect(desktop.sets.isEmpty)
    }

    @Test(
        "A ledger that does not decode is set aside unchanged and a new one started",
        arguments: [Data("{\"entries\": [".utf8), Data("{\"version\": 1, \"entries\": 7}".utf8)])
    func undecodableLedger(contents: Data) throws {
        try FileManager.default.createDirectory(at: folder.support, withIntermediateDirectories: true)
        try contents.write(to: folder.ledger)
        desktop.attach(builtIn, showing: baked)
        desktop.attach(external, showing: dunes)

        let changer = makeChanger(desktop, folder)
        let results = changer.restoreAll()

        guard case .setAside(let movedTo, _) = try #require(changer.ledgerProblem) else {
            Issue.record("Expected the ledger to be set aside, got \(String(describing: changer.ledgerProblem))")
            return
        }
        #expect(try Data(contentsOf: movedTo) == contents)
        #expect(changer.mayHaveLostEntries)
        // It stays known in later runs, which read the new ledger fine.
        #expect(makeChanger(desktop, folder).mayHaveLostEntries)
        // The processed file it may have recorded stays, and is reported.
        #expect(throws: WallpaperServiceError.unknownOriginal(processedFile: baked)) {
            try results[builtIn]?.get()
        }
        #expect(desktop.shown(on: builtIn)?.url == baked)
        // A new ledger works.
        try changer.apply(baked, to: external)
        #expect(makeChanger(desktop, folder).entries.map(\.original.url) == [dunes])
    }

    @Test("Without a ledger, a processed file on screen is reported and never recorded as an original")
    func lostLedger() throws {
        let rebaked = try folder.processed("Dunes-black-taller.heic")
        desktop.attach(builtIn, showing: baked)
        let changer = makeChanger(desktop, folder)

        #expect(throws: WallpaperServiceError.unknownOriginal(processedFile: baked)) {
            try changer.restore(builtIn)
        }
        #expect(throws: WallpaperServiceError.unknownOriginal(processedFile: baked)) {
            try changer.apply(rebaked, to: builtIn)
        }
        #expect(desktop.sets.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.ledger.path))
    }

    @Test("A ledger missing while processed files exist counts as lost, also in later runs")
    func missingLedgerIsLost() throws {
        desktop.attach(builtIn, showing: dunes)

        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)

        #expect(changer.mayHaveLostEntries)
        #expect(makeChanger(desktop, folder).mayHaveLostEntries)
    }

    @Test("A first run starts an empty ledger, so losing it later is noticed")
    func firstRunStartsLedger() throws {
        let fresh = try TestFolder()
        desktop.attach(builtIn, showing: dunes)

        let first = makeChanger(desktop, fresh)
        #expect(FileManager.default.fileExists(atPath: fresh.ledger.path))
        try first.apply(try fresh.processed("Dunes-black.heic"), to: builtIn)

        #expect(!first.mayHaveLostEntries)
        #expect(!makeChanger(desktop, fresh).mayHaveLostEntries)
        try FileManager.default.removeItem(at: fresh.ledger)
        #expect(makeChanger(desktop, fresh).mayHaveLostEntries)
    }

    @Test("A ledger from a newer version stays in place, and nothing new is applied")
    func newerLedger() throws {
        let contents = Data("{\"version\": 2, \"entries\": [], \"spaces\": {}}".utf8)
        try contents.write(to: folder.ledger)
        desktop.attach(builtIn, showing: dunes)

        let changer = makeChanger(desktop, folder)

        try expectUnavailable(changer)
        #expect(try Data(contentsOf: folder.ledger) == contents)
        #expect(desktop.sets.isEmpty)
    }

    @Test("A ledger the file system cannot read stays in place, and nothing new is applied")
    func ledgerReadFails() throws {
        let original = try folder.picture("Original.heic")
        let earlier = try folder.processed("Original-black.heic")
        desktop.attach(builtIn, showing: original)
        try makeChanger(desktop, folder).apply(earlier, to: builtIn)
        let contents = try Data(contentsOf: folder.ledger)
        try setPermissions(0o000, of: folder.ledger)
        desktop.attach(external, showing: dunes)

        let changer = makeChanger(desktop, folder)

        try expectUnavailable(changer)
        try setPermissions(0o644, of: folder.ledger)
        #expect(try Data(contentsOf: folder.ledger) == contents)
        #expect(desktop.sets.count == 1)
    }

    @Test("A ledger that can be neither decoded nor moved aside is never overwritten")
    func ledgerCannotBeSetAside() throws {
        let contents = Data("garbage".utf8)
        try contents.write(to: folder.ledger)
        try setPermissions(0o555, of: folder.support)
        desktop.attach(builtIn, showing: dunes)

        let changer = makeChanger(desktop, folder)

        try expectUnavailable(changer)
        #expect(try Data(contentsOf: folder.ledger) == contents)
        #expect(desktop.sets.isEmpty)
    }

    @Test("When the ledger cannot be written, the wallpaper is not changed")
    func ledgerWriteFails() throws {
        try setPermissions(0o555, of: folder.support)
        desktop.attach(builtIn, showing: dunes)
        let changer = makeChanger(desktop, folder)

        #expect(throws: (any Error).self) {
            try changer.apply(baked, to: builtIn)
        }
        #expect(desktop.sets.isEmpty)
        #expect(changer.entries.isEmpty)
    }

    @Test("When an existing ledger cannot be updated, it stays as it was and nothing is set")
    func ledgerUpdateFails() throws {
        let beach = try folder.picture("Beach.jpg")
        let bakedBeach = try folder.processed("Beach-black.jpg")
        desktop.attach(builtIn, showing: dunes)
        desktop.attach(external, showing: beach)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)
        let before = try Data(contentsOf: folder.ledger)
        try setPermissions(0o555, of: folder.support)

        #expect(throws: (any Error).self) {
            try changer.apply(bakedBeach, to: external)
        }
        #expect(try Data(contentsOf: folder.ledger) == before)
        #expect(changer.entries.map(\.processedFile) == [baked])
        #expect(desktop.shown(on: external)?.url == beach)
        #expect(desktop.sets.count == 1)
    }

    /// Expects ``LedgerProblem/unavailable(reason:)``, and that applying is refused with its reason.
    private func expectUnavailable(_ changer: WallpaperChanger) throws {
        guard case .unavailable(let reason) = try #require(changer.ledgerProblem) else {
            Issue.record("Expected the ledger to be unavailable, got \(String(describing: changer.ledgerProblem))")
            return
        }
        #expect(throws: WallpaperServiceError.ledgerUnavailable(reason: reason)) {
            try changer.apply(baked, to: external)
        }
    }

    /// Changes POSIX permissions; ``TestFolder`` makes the support folder writable again when the test ends.
    private func setPermissions(_ permissions: Int, of url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
    }
}
