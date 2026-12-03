import DisplayGeometry
import Foundation
import Settings
import Testing
import WallpaperService

@testable import Coordinator

/// Events are coalesced, a repeated pass is idempotent and cheap, bakes run
/// one at a time and stale ones are dropped, and the coordinator's own
/// writes never start a loop.
@MainActor
@Suite("Scheduling and housekeeping")
struct SchedulingTests {
    @Test("Once baked, further events neither bake nor set anything")
    func idempotent() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        let coordinator = await rig.started()

        for event in SystemEvent.allCases + [.sessionDidBecomeActive] {
            rig.events.send(event)
            await coordinator.settle()
        }
        coordinator.menuBarTextDidChange(.light)
        await coordinator.settle()

        #expect(await rig.baker.calls.count == 1)
        #expect(rig.desktop.sets.count == 1)
        #expect(coordinator.state(of: builtIn) == .baked)
    }

    @Test("A burst of events runs one pass")
    func coalesces() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: URL(filePath: "/Users/someone/Movies/Beach.mov"))
        let coordinator = await rig.started()
        let before = coordinator.passCount

        rig.events.send(.screenParametersChanged)
        rig.events.send(.screenParametersChanged)
        rig.events.send(.activeSpaceChanged)
        rig.events.send(.appearanceChanged)
        await coordinator.settle()

        #expect(coordinator.passCount == before + 1)
    }

    @Test("A preference the policy ignores runs no pass")
    func ignoredPreference() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        let coordinator = await rig.started()
        let before = coordinator.passCount

        rig.preferences.preferences.hasCompletedFirstRun = true
        await coordinator.settle()

        #expect(coordinator.passCount == before)
    }

    @Test("Bakes run one at a time, and a bake no display wants any more is cancelled")
    func oneAtATimeAndCancel() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        let beach = try rig.folder.picture("Beach.jpg")
        rig.desktop.attach(
            builtIn, spaces: [DesktopImage(url: dunes, options: fill), DesktopImage(url: beach, options: fill)])
        await rig.baker.setGated(true)
        let coordinator = rig.makeCoordinator()
        coordinator.start()
        await rig.baker.waitForGate()
        #expect(coordinator.state(of: builtIn) == .baking)

        // The user moves to a Space with another picture while Dunes bakes.
        rig.desktop.switchSpace(of: builtIn, to: 1)
        rig.events.send(.activeSpaceChanged)
        await coordinator.settlePasses()
        #expect(await rig.baker.calls.count == 1)  // Beach waits for Dunes to end

        await rig.baker.setGated(false)
        await rig.baker.release()
        await coordinator.settle()

        #expect(await rig.baker.cancelled == 1)
        #expect(await rig.baker.maxRunning == 1)
        #expect(await rig.baker.calls.map(\.source) == [dunes, beach])
        #expect(rig.desktop.shown(on: builtIn, space: 0)?.url == dunes)
        #expect(rig.ledgerEntries.map(\.original.url) == [beach])
        #expect(coordinator.state(of: builtIn) == .baked)
    }

    @Test("A bake that finishes after the user changed the wallpaper is not set over the new one")
    func wallpaperChangedDuringBake() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        let movie = URL(filePath: "/Users/someone/Movies/Beach.mov")
        rig.desktop.attach(builtIn, showing: dunes)
        await rig.baker.setGated(true)
        let coordinator = rig.makeCoordinator()
        coordinator.start()
        await rig.baker.waitForGate()

        // Without an event: macOS posts no public wallpaper notification.
        rig.desktop.userChooses(movie, on: builtIn)
        await rig.baker.setGated(false)
        await rig.baker.release()
        await coordinator.settle()

        #expect(rig.desktop.shown(on: builtIn)?.url == movie)
        #expect(rig.desktop.sets.isEmpty)
        #expect(coordinator.state(of: builtIn) == .overlayOnly(.video))
    }

    @Test("A display unplugged while its wallpaper bakes gets nothing; it is baked when it returns")
    func displayRemovedDuringBake() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        await rig.baker.setGated(true)
        let coordinator = rig.makeCoordinator()
        coordinator.start()
        await rig.baker.waitForGate()

        rig.displays.current = DisplaySnapshot(screens: [])
        rig.desktop.detach(builtIn)
        rig.events.send(.screenParametersChanged)
        await coordinator.settlePasses()
        await rig.baker.setGated(false)
        await rig.baker.release()
        await coordinator.settle()

        #expect(await rig.baker.cancelled == 1)
        #expect(rig.desktop.sets.isEmpty)
        #expect(rig.windows.shown.isEmpty)
        #expect(coordinator.status.displays.isEmpty)

        rig.displays.current = DisplaySnapshot(screens: [builtInScreen])
        rig.desktop.attach(builtIn, showing: dunes)
        rig.events.send(.screenParametersChanged)
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(rig.ledgerEntries.map(\.original.url) == [dunes])
    }

    @Test(
        "Quitting while a wallpaper bakes sets nothing afterwards, even if the bake still finishes",
        arguments: [false, true])
    func stopDuringBake(bakeFinishes: Bool) async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        await rig.baker.setGated(true)
        await rig.baker.setFinishesWhenCancelled(bakeFinishes)
        let coordinator = rig.makeCoordinator()
        coordinator.start()
        await rig.baker.waitForGate()

        coordinator.stop()
        await rig.baker.setGated(false)
        await rig.baker.release()
        await coordinator.settle()

        #expect(await rig.baker.cancelled == 1)
        #expect(rig.desktop.sets.isEmpty)
        #expect(rig.desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fill))
        #expect(rig.ledgerEntries.isEmpty)
        #expect(coordinator.state(of: builtIn) == .inactive(.effectDisabled))
    }

    @Test("Refreshing a stale bookmark updates the preferences without another pass")
    func staleBookmark() async throws {
        let rig = try Rig()
        let beach = try rig.folder.picture("Beach.jpg")
        try rig.bookmarks.protect(beach)
        // Fit to Screen: the file is read to classify it, but not baked.
        rig.desktop.attach(builtIn, showing: beach, options: fit)
        try rig.choose(beach, for: builtIn)
        let old = rig.preferences.preferences.wallpaperBookmarks[builtIn.rawValue]
        rig.bookmarks.markStale(beach)

        let coordinator = await rig.started()

        let refreshed = try #require(rig.preferences.preferences.wallpaperBookmarks[builtIn.rawValue])
        #expect(refreshed != old)
        #expect(try rig.bookmarks.resolve(refreshed).isStale == false)
        #expect(coordinator.passCount == 1)
        #expect(coordinator.state(of: builtIn) == .overlayOnly(.notFillScreen))

        rig.events.send(.activeSpaceChanged)
        await coordinator.settle()
        #expect(coordinator.passCount == 2)
        #expect(rig.preferences.preferences.wallpaperBookmarks[builtIn.rawValue] == refreshed)
    }

    @Test("A pass resolves each bookmark once, and the next pass anew")
    func resolvesOncePerPass() async throws {
        let rig = try Rig(screens: [builtInScreen, externalScreen])
        rig.preferences.preferences.displayScope = .allDisplays
        let dunes = try rig.folder.picture("Dunes.heic")
        let beach = try rig.folder.picture("Beach.jpg")
        // Fit to Screen: each file is read to classify it, but not baked.
        rig.desktop.attach(builtIn, showing: dunes, options: fit)
        rig.desktop.attach(external, showing: beach, options: fit)
        try rig.choose(dunes, for: builtIn)
        try rig.choose(beach, for: external)
        let before = rig.bookmarks.resolveCount

        let coordinator = await rig.started()
        #expect(rig.bookmarks.resolveCount == before + 2)

        rig.events.send(.activeSpaceChanged)
        await coordinator.settle()
        #expect(rig.bookmarks.resolveCount == before + 4)
    }

    @Test("Unrecorded old bakes are pruned; recorded and shown files stay")
    func prune() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        let beach = try rig.folder.picture("Beach.jpg")
        rig.desktop.attach(
            builtIn, spaces: [DesktopImage(url: dunes, options: fill), DesktopImage(url: beach, options: fill)])
        _ = await rig.started()
        rig.desktop.switchSpace(of: builtIn, to: 1)
        _ = await rig.started()
        let recorded = Set(rig.ledgerEntries.map(\.processedFile.lastPathComponent))
        try Data("left by an older version".utf8).write(to: rig.folder.baked.appending(path: "old-v1.heic"))
        try FileManager.default.createDirectory(
            at: rig.folder.baked.appending(path: "folder"),
            withIntermediateDirectories: true
        )

        _ = await rig.started()

        #expect(recorded.count == 2)
        #expect(rig.folder.bakedFiles() == recorded.union(["folder"]))
    }

    @Test("Nothing is pruned once the ledger went missing while baked files existed")
    func noPruneAfterLoss() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        _ = await rig.started()
        try FileManager.default.removeItem(at: rig.folder.ledger)
        let files = rig.folder.bakedFiles()
        try Data("unknown".utf8).write(to: rig.folder.baked.appending(path: "unknown.heic"))

        _ = await rig.started()
        _ = await rig.started()  // and in a later run

        #expect(files.count == 1)
        #expect(rig.folder.bakedFiles() == files.union(["unknown.heic"]))
    }

    @Test("Nothing is pruned once a damaged ledger was set aside")
    func noPruneAfterDamage() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        _ = await rig.started()
        try Data("garbage".utf8).write(to: rig.folder.ledger)
        _ = await rig.started()  // sets the ledger aside
        let files = rig.folder.bakedFiles()
        try Data("unknown".utf8).write(to: rig.folder.baked.appending(path: "unknown.heic"))

        _ = await rig.started()

        #expect(rig.folder.bakedFiles() == files.union(["unknown.heic"]))
    }
}
