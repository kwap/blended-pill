import Foundation
import Testing

@testable import Coordinator

/// Stepping the corner radius or the safety margin bakes once, after the
/// last step, instead of once per step: each bake the ledger records stays
/// on disk.
@MainActor
@Suite("Shape changes")
struct ShapeChangeTests {
    @Test("Stepping the corner radius bakes once, after the last step; passes meanwhile keep the shape in use")
    func steppingBakesOnce() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        // Long enough that the wait ends only when the test ends it.
        let coordinator = rig.makeCoordinator(shapeSettleDelay: .seconds(3600))
        coordinator.start()
        await coordinator.settle()

        for radius in stride(from: 30.0, through: 40.0, by: 2) {
            rig.preferences.preferences.cornerRadius = radius
            await coordinator.settlePasses()
        }
        rig.preferences.preferences.safetyMargin = 1
        await coordinator.settlePasses()
        rig.events.send(.activeSpaceChanged)
        await coordinator.settlePasses()

        #expect(await rig.baker.calls.count == 1)
        #expect(rig.windows.shown.first?.filletRadius == 28)
        #expect(coordinator.state(of: builtIn) == .baked)

        coordinator.endShapeWait()
        await coordinator.settle()

        #expect(await rig.baker.calls.map(\.parameters.filletRadius) == [56, 80])
        #expect(await rig.baker.calls.last?.parameters.safetyMargin == 1)
        #expect(rig.windows.shown.first?.filletRadius == 40)
        #expect(coordinator.state(of: builtIn) == .baked)
    }

    @Test("Another preference change does not wait, and takes a waiting shape change along")
    func otherChangeTakesShapeAlong() async throws {
        let rig = try Rig(screens: [builtInScreen, externalScreen])
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        rig.desktop.attach(external, showing: try rig.folder.picture("Beach.jpg"))
        let coordinator = rig.makeCoordinator(shapeSettleDelay: .seconds(3600))
        coordinator.start()
        await coordinator.settle()

        rig.preferences.preferences.cornerRadius = 12
        await coordinator.settlePasses()
        rig.preferences.preferences.displayScope = .allDisplays
        await coordinator.settlePasses()
        coordinator.endShapeWait()  // finds nothing left to do
        await coordinator.settle()

        #expect(rig.windows.shown.map(\.filletRadius) == [12, 12])
        #expect(coordinator.state(of: external) == .baked)
        #expect(await rig.baker.calls.map(\.parameters.filletRadius) == [56, 24, 12])
    }
}
