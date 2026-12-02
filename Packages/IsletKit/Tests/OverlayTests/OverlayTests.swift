import CoreGraphics
import DisplayGeometry
import Overlay
import Testing

@MainActor
@Suite("Overlay controller")
struct OverlayControllerTests {
    let factory = FakeWindowFactory()

    /// The built-in display of the target Mac: 45 pt menu bar, 28 pt fillets.
    let builtIn = DisplayID(rawValue: "built-in")
    let builtInShape = BlackoutShape(
        screenFrame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
        backingScaleFactor: 2,
        stripHeight: 45
    )

    /// An external display right of the built-in one, 24 pt menu bar.
    let external = DisplayID(rawValue: "external")
    let externalShape = BlackoutShape(
        screenFrame: CGRect(x: 1736, y: -307, width: 2560, height: 1440),
        backingScaleFactor: 1,
        stripHeight: 24
    )

    @Test("Each display gets one window that shows its shape")
    func createsOneWindowPerDisplay() {
        let controller = OverlayController(factory: factory)
        controller.update([builtIn: builtInShape, external: externalShape])

        let shown = factory.windows.map(\.shown)
        #expect(shown.count == 2)
        #expect(shown.contains([builtInShape]))
        #expect(shown.contains([externalShape]))
        #expect(controller.shapes == [builtIn: builtInShape, external: externalShape])
    }

    @Test("Updating with the same shapes again touches no window")
    func sameShapesAreANoOp() {
        let controller = OverlayController(factory: factory)
        controller.update([builtIn: builtInShape, external: externalShape])
        controller.update([builtIn: builtInShape, external: externalShape])

        #expect(factory.windows.count == 2)
        #expect(factory.windows.allSatisfy { $0.shown.count == 1 && !$0.isClosed })
    }

    @Test("A changed shape is shown in the display's existing window")
    func changedShapeReusesWindow() throws {
        let controller = OverlayController(factory: factory)
        controller.update([builtIn: builtInShape])
        // The user sets the fillet radius to 0 in Settings.
        let noFillets = BlackoutShape(
            screenFrame: builtInShape.screenFrame,
            backingScaleFactor: 2,
            stripHeight: 45,
            filletRadius: 0
        )
        controller.update([builtIn: noFillets])

        let window = try #require(factory.windows.first)
        #expect(factory.windows.count == 1)
        #expect(window.shown == [builtInShape, noFillets])
        #expect(!window.isClosed)
        #expect(controller.shapes == [builtIn: noFillets])
    }

    @Test("A display that is gone or no longer wanted loses its window")
    func removedDisplayIsClosed() throws {
        let controller = OverlayController(factory: factory)
        controller.update([builtIn: builtInShape, external: externalShape])
        controller.update([builtIn: builtInShape])

        let builtInWindow = try #require(factory.windows.first { $0.shown == [builtInShape] })
        let externalWindow = try #require(factory.windows.first { $0.shown == [externalShape] })
        #expect(externalWindow.isClosed)
        #expect(!builtInWindow.isClosed)
        #expect(controller.shapes == [builtIn: builtInShape])
    }

    @Test("removeAll closes every window, and a later update makes new ones")
    func removeAllThenUpdate() {
        let controller = OverlayController(factory: factory)
        controller.update([builtIn: builtInShape, external: externalShape])
        controller.removeAll()

        #expect(factory.windows.allSatisfy { $0.isClosed })
        #expect(controller.shapes.isEmpty)

        controller.update([builtIn: builtInShape])
        #expect(factory.windows.count == 3)
        #expect(factory.windows.filter { !$0.isClosed }.map(\.shown) == [[builtInShape]])
    }

    @Test("An empty update closes every window")
    func emptyUpdateClosesAll() {
        let controller = OverlayController(factory: factory)
        controller.update([builtIn: builtInShape])
        controller.update([:])

        #expect(factory.windows.allSatisfy { $0.isClosed })
        #expect(controller.shapes.isEmpty)
    }

    @Test("Releasing the controller takes its windows off screen")
    func releaseClosesWindows() {
        var controller: OverlayController? = OverlayController(factory: factory)
        controller?.update([builtIn: builtInShape, external: externalShape])
        controller = nil

        #expect(factory.windows.count == 2)
        #expect(factory.windows.allSatisfy { $0.isClosed })
    }

    @Test("An update triggered from inside show does not make a second window")
    func reentrantUpdate() throws {
        let controller = OverlayController(factory: factory)
        let wanted = [builtIn: builtInShape]
        // As if ordering the window front posted a notification that makes
        // the coordinator update again before show returns.
        factory.onNextShow = { [weak controller] in controller?.update(wanted) }
        controller.update(wanted)

        let window = try #require(factory.windows.first)
        #expect(factory.windows.count == 1)
        #expect(window.shown == [builtInShape])
        #expect(controller.shapes == wanted)
    }
}

/// Records what the controller asks of a window.
@MainActor
final class FakeWindow: OverlayWindow {
    /// Every shape passed to ``show(_:)``, oldest first.
    private(set) var shown: [BlackoutShape] = []
    /// Whether ``close()`` was called.
    private(set) var isClosed = false
    /// Runs inside the first ``show(_:)``.
    var onShow: (() -> Void)?

    func show(_ shape: BlackoutShape) {
        #expect(!isClosed, "A closed window must not be shown again")
        shown.append(shape)
        let hook = onShow
        onShow = nil
        hook?()
    }

    func close() {
        #expect(!isClosed, "A window must be closed only once")
        isClosed = true
    }
}

/// Makes ``FakeWindow``s and keeps them, in creation order.
@MainActor
final class FakeWindowFactory: OverlayWindowFactory {
    private(set) var windows: [FakeWindow] = []
    /// Handed to the next window made, to run inside its first show.
    var onNextShow: (() -> Void)?

    func makeWindow() -> any OverlayWindow {
        let window = FakeWindow()
        window.onShow = onNextShow
        onNextShow = nil
        windows.append(window)
        return window
    }
}
