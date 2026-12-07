import DisplayGeometry
import Foundation
import Testing
import WallpaperProcessing

@testable import Coordinator

/// Failed bakes and sets are reported and remembered, and tried again at
/// the events that may have fixed them, not when nothing can have changed.
@MainActor
@Suite("Failures and retries")
struct RetryTests {
    @Test(
        "A file that cannot be baked is reported, and tried again only once it changed",
        arguments: [WallpaperProcessingError.unsupportedFormat("TIFF"), .frameNotDecodable(index: 3)])
    func unsupported(error: WallpaperProcessingError) async throws {
        let rig = try Rig()
        let scan = try rig.folder.picture("Scan.tiff")
        rig.desktop.attach(builtIn, showing: scan)
        await rig.baker.fail(with: error)

        let coordinator = await rig.started()
        await rig.baker.fail(with: nil)  // would bake now, if it were tried
        for event in SystemEvent.allCases + [.sessionDidBecomeActive] {
            rig.events.send(event)
            await coordinator.settle()
        }
        rig.displays.current = DisplaySnapshot(screens: [builtInScreen, externalScreen])
        rig.desktop.attach(external, showing: nil)
        rig.events.send(.screenParametersChanged)
        coordinator.refresh()
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .overlayOnly(.unsupportedFile(scan)))
        #expect(await rig.baker.calls.count == 1)

        // The user saves the file again, for example in another format.
        try Data("the picture, saved again".utf8).write(to: scan)
        coordinator.refresh()
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(await rig.baker.calls.count == 2)
    }

    @Test(
        "A failure is retried after waking, a returning session or a change of the displays",
        arguments: [SystemEvent.systemDidWake, .screensDidWake, .sessionDidBecomeActive, .screenParametersChanged])
    func retryOnEvent(event: SystemEvent) async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        await rig.baker.fail(with: .sourceNotReadable(dunes))
        let coordinator = await rig.started()
        #expect(coordinator.state(of: builtIn) == .overlayOnly(.needsFileAccess(dunes)))

        await rig.baker.fail(with: nil)
        // An external display without a camera housing: the built-in
        // display's bake stays the same.
        rig.displays.current = DisplaySnapshot(screens: [builtInScreen, externalScreen])
        rig.desktop.attach(external, showing: nil)
        rig.events.send(event)
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(await rig.baker.calls.count == 2)
    }

    @Test("A screen parameter change that leaves the displays as they were retries nothing")
    func screenParametersUnchanged() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        await rig.baker.fail(with: .sourceNotReadable(dunes))
        let coordinator = await rig.started()

        await rig.baker.fail(with: nil)
        rig.events.send(.screenParametersChanged)
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .overlayOnly(.needsFileAccess(dunes)))
        #expect(await rig.baker.calls.count == 1)
    }

    @Test("A failed set is reported and the original stays")
    func setFails() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        rig.desktop.refusesSets = true

        let coordinator = await rig.started()

        guard case .overlayOnly(.failed) = coordinator.state(of: builtIn) else {
            Issue.record("Expected a failure, got \(String(describing: coordinator.state(of: builtIn)))")
            return
        }
        #expect(rig.desktop.shown(on: builtIn)?.url == dunes)
    }
}
