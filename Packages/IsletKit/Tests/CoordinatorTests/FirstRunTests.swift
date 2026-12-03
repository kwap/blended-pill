import DisplayGeometry
import Foundation
import Settings
import Testing
import WallpaperService

@testable import Coordinator

/// On a new install the coordinator starts at launch, as always, but
/// changes nothing on screen until the user turns the effect on in the
/// first-run window (ADR 0009).
@MainActor
@Suite("First run")
struct FirstRunGateTests {
    @Test("A new install neither bakes, sets a wallpaper nor shows an overlay before the user confirms")
    func nothingBeforeConfirming() async throws {
        let rig = try Rig(newInstall: true)
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)

        let coordinator = await rig.started()
        for event in SystemEvent.allCases + [.sessionDidBecomeActive] {
            rig.events.send(event)
        }
        coordinator.refresh()
        // "Not Now" ends the first run with the effect still off.
        rig.preferences.finishFirstRun(turningOn: false)
        await coordinator.settle()

        #expect(rig.desktop.sets.isEmpty)
        #expect(await rig.baker.calls.isEmpty)
        #expect(rig.windows.made.isEmpty)
        #expect(rig.desktop.shown(on: builtIn)?.url == dunes)
        #expect(coordinator.state(of: builtIn) == .inactive(.effectDisabled))
    }

    @Test("Turning the effect on in the first-run window bakes and sets the wallpaper, with the overlay")
    func confirming() async throws {
        let rig = try Rig(newInstall: true)
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        let coordinator = await rig.started()

        rig.preferences.finishFirstRun(turningOn: true)
        await coordinator.settle()

        #expect(rig.desktop.sets.count == 1)
        #expect(rig.ledgerEntries.map(\.original.url) == [dunes])
        #expect(rig.windows.shown.count == 1)
        #expect(coordinator.state(of: builtIn) == .baked)
    }
}
