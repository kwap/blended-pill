import DisplayGeometry
import Foundation
import Settings
import Testing
import WallpaperService

@testable import Coordinator

/// Turning the effect off, quitting, and relaunching after a crash put the
/// user's wallpapers back, on every Space that shows a baked file once it
/// is visible, and never lose an original.
@MainActor
@Suite("Restore, quit and crash recovery")
struct RestoreTests {
    @Test("Turning the effect off removes the overlay and restores; other Spaces are restored when visited")
    func disable() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        let beach = try rig.folder.picture("Beach.jpg")
        rig.desktop.attach(
            builtIn, spaces: [DesktopImage(url: dunes, options: fill), DesktopImage(url: beach, options: fill)])
        let coordinator = await rig.started()
        rig.desktop.switchSpace(of: builtIn, to: 1)
        rig.events.send(.activeSpaceChanged)
        await coordinator.settle()
        #expect(coordinator.state(of: builtIn) == .baked)

        rig.preferences.preferences.isEnabled = false
        await coordinator.settle()

        #expect(rig.windows.shown.isEmpty)
        #expect(coordinator.state(of: builtIn) == .inactive(.effectDisabled))
        #expect(rig.desktop.shown(on: builtIn)?.url == beach)
        #expect(rig.desktop.shown(on: builtIn, space: 0)?.url != dunes)

        rig.desktop.switchSpace(of: builtIn, to: 0)
        rig.events.send(.activeSpaceChanged)
        await coordinator.settle()

        #expect(rig.desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fill))
        #expect(rig.windows.shown.isEmpty)
    }

    @Test("Quitting removes the overlay, restores, and ignores later events")
    func quit() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()

        coordinator.stop()
        rig.events.send(.screenParametersChanged)
        await coordinator.settle()

        #expect(rig.desktop.shown(on: builtIn)?.url == dunes)
        #expect(rig.windows.shown.isEmpty)
        #expect(!rig.events.isStarted)
        #expect(rig.ledgerEntries.count == 1)
    }

    @Test("A failed restore at quit is reported and keeps the entry for the next launch")
    func quitRestoreFails() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()
        let baked = try #require(rig.desktop.shown(on: builtIn)?.url)
        try FileManager.default.removeItem(at: dunes)

        coordinator.stop()

        #expect(coordinator.status.displays.first?.restoreError != nil)
        #expect(rig.desktop.shown(on: builtIn)?.url == baked)
        #expect(rig.ledgerEntries.map(\.processedFile) == [baked])
    }

    @Test("After a crash, a launch with the effect off restores the original")
    func crashThenDisabled() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes, options: fill)
        _ = await rig.started()  // crashes: never stopped
        rig.preferences.preferences.isEnabled = false
        rig.relaunchPreferences()

        let relaunched = await rig.started()

        #expect(rig.desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fill))
        #expect(relaunched.state(of: builtIn) == .inactive(.effectDisabled))
    }

    @Test("After a crash, a launch with the same settings keeps the baked file without setting it again")
    func crashThenSameSettings() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        _ = await rig.started()
        let baked = rig.desktop.shown(on: builtIn)?.url

        let relaunched = await rig.started()

        #expect(rig.desktop.shown(on: builtIn)?.url == baked)
        #expect(rig.desktop.sets.count == 1)
        #expect(relaunched.state(of: builtIn) == .baked)
        // One check of the original per run: the second launch bakes it once
        // (a cache hit for the real baker), then never again.
        rig.events.send(.activeSpaceChanged)
        await relaunched.settle()
        #expect(await rig.baker.calls.count == 2)
    }

    @Test("After a crash, a launch with another corner radius re-bakes; restoring still gives the original")
    func crashThenNewRadius() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        _ = await rig.started()
        let first = rig.desktop.shown(on: builtIn)?.url
        rig.preferences.preferences.cornerRadius = 20
        rig.relaunchPreferences()

        let relaunched = await rig.started()

        let second = rig.desktop.shown(on: builtIn)?.url
        #expect(second != first)
        #expect(rig.ledgerEntries.map(\.original.url) == [dunes, dunes])
        relaunched.stop()
        #expect(rig.desktop.shown(on: builtIn)?.url == dunes)
    }

    @Test("A new display mode re-bakes over the baked file; quitting still restores the original")
    func displayModeChanged() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()
        let first = try #require(rig.desktop.shown(on: builtIn)?.url)

        rig.displays.current = DisplaySnapshot(screens: [builtInLargerText])
        rig.events.send(.screenParametersChanged)
        await coordinator.settle()

        let calls = await rig.baker.calls
        #expect(calls.map(\.source) == [dunes, dunes])
        #expect(calls.map(\.parameters.screenWidth) == [3472, 2992])
        #expect(rig.desktop.shown(on: builtIn)?.url != first)
        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(rig.ledgerEntries.map(\.original.url) == [dunes, dunes])

        coordinator.stop()

        #expect(rig.desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fill))
    }

    @Test("A display that no longer qualifies gets its original back")
    func noLongerQualifies() async throws {
        let rig = try Rig(screens: [builtInScreen, externalScreen])
        rig.preferences.preferences.displayScope = .allDisplays
        let beach = try rig.folder.picture("Beach.jpg")
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        rig.desktop.attach(external, showing: beach)
        let coordinator = await rig.started()
        #expect(coordinator.state(of: external) == .baked)

        rig.preferences.preferences.displayScope = .cameraHousingOnly
        await coordinator.settle()

        #expect(rig.desktop.shown(on: external)?.url == beach)
        #expect(coordinator.state(of: external) == .inactive(.notSelected))
        #expect(coordinator.state(of: builtIn) == .baked)
    }

    @Test("When the user picks another placement for the baked file, the original comes back with it")
    func placementChanged() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()
        let baked = try #require(rig.desktop.shown(on: builtIn)?.url)

        rig.desktop.userChooses(baked, options: fit, on: builtIn)
        rig.events.send(.activeSpaceChanged)
        await coordinator.settle()

        #expect(rig.desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fit))
        #expect(coordinator.state(of: builtIn) == .overlayOnly(.notFillScreen))
    }

    @Test(
        "Quitting or turning the effect off keeps a placement the user chose for the baked file",
        arguments: [true, false])
    func placementKeptOnRestore(quits: Bool) async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()
        let baked = try #require(rig.desktop.shown(on: builtIn)?.url)

        // No event in between: the restore itself must notice the change.
        rig.desktop.userChooses(baked, options: fit, on: builtIn)
        if quits {
            coordinator.stop()
        } else {
            rig.preferences.preferences.isEnabled = false
            await coordinator.settle()
        }

        #expect(rig.desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fit))
    }

    @Test("A baked file shown with no reported options keeps the recorded Fill Screen, and is restored with it")
    func noReportedOptions() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()
        let baked = try #require(rig.desktop.shown(on: builtIn)?.url)

        // desktopImageOptions(for:) returns nil or an empty dictionary.
        rig.desktop.userChooses(baked, options: WallpaperOptions(), on: builtIn)
        rig.events.send(.activeSpaceChanged)
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(rig.desktop.shown(on: builtIn)?.url == baked)

        coordinator.stop()

        #expect(rig.desktop.shown(on: builtIn) == DesktopImage(url: dunes, options: fill))
    }

    @Test("A damaged ledger is reported; a baked file it recorded is reported and kept")
    func damagedLedger() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        _ = await rig.started()
        let baked = try #require(rig.desktop.shown(on: builtIn)?.url)
        try Data("{\"entries\": [".utf8).write(to: rig.folder.ledger)

        let relaunched = await rig.started()

        guard case .setAside = relaunched.status.ledgerIssue else {
            Issue.record(
                "Expected the ledger to be set aside, got \(String(describing: relaunched.status.ledgerIssue))")
            return
        }
        #expect(relaunched.state(of: builtIn) == .overlayOnly(.unknownOriginal(baked)))
        #expect(rig.desktop.shown(on: builtIn)?.url == baked)
        #expect(FileManager.default.fileExists(atPath: baked.path))
        #expect(rig.windows.shown.count == 1)
    }

    @Test("A ledger from a newer version blocks baking, and the overlay still shows")
    func newerLedger() async throws {
        let rig = try Rig()
        let contents = Data("{\"version\": 99, \"entries\": []}".utf8)
        try contents.write(to: rig.folder.ledger)
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))

        let coordinator = await rig.started()

        guard case .unavailable = coordinator.status.ledgerIssue else {
            Issue.record(
                "Expected the ledger to be unavailable, got \(String(describing: coordinator.status.ledgerIssue))")
            return
        }
        #expect(coordinator.state(of: builtIn) == .overlayOnly(.ledgerUnavailable))
        #expect(rig.desktop.sets.isEmpty)
        #expect(try Data(contentsOf: rig.folder.ledger) == contents)
        #expect(rig.windows.shown.count == 1)
    }

    @Test("While another user has the screen nothing changes; on return the coordinator catches up")
    func fastUserSwitching() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()

        rig.events.send(.sessionDidResignActive)
        rig.preferences.preferences.isEnabled = false
        rig.events.send(.screenParametersChanged)
        await coordinator.settle()
        #expect(rig.desktop.shown(on: builtIn)?.url != dunes)

        rig.events.send(.sessionDidBecomeActive)
        await coordinator.settle()
        #expect(rig.desktop.shown(on: builtIn)?.url == dunes)
        #expect(rig.ledgerEntries.count == 1)
    }
}
