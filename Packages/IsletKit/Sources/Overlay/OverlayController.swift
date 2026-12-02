import DisplayGeometry

/// Keeps one overlay window on each display that should be black, and none
/// anywhere else.
///
/// Pass the whole desired state to ``update(_:)`` whenever it may have
/// changed, for example after
/// `NSApplication.didChangeScreenParametersNotification`. The controller
/// compares it with what is on screen and only creates, moves or closes the
/// windows that differ, so a repeated call with the same shapes does nothing.
///
/// Releasing the controller closes its windows.
@MainActor
public final class OverlayController {
    /// A window on screen and the shape it shows.
    private struct Entry {
        let window: any OverlayWindow
        var shape: BlackoutShape
    }

    private let factory: any OverlayWindowFactory
    private var entries: [DisplayID: Entry] = [:]

    /// Creates a controller with no windows.
    ///
    /// - Parameter factory: Makes the windows. The default makes live AppKit
    ///   windows; tests pass a fake.
    public init(factory: any OverlayWindowFactory = SystemOverlayWindowFactory()) {
        self.factory = factory
    }

    isolated deinit {
        removeAll()
    }

    /// The shapes on screen now, by display.
    public var shapes: [DisplayID: BlackoutShape] {
        entries.mapValues(\.shape)
    }

    /// Shows exactly these shapes, one window per display.
    ///
    /// - A display without a window gets a new one.
    /// - A display whose shape changed keeps its window, which moves and
    ///   repaints.
    /// - A display whose shape is unchanged is left alone.
    /// - A window whose display is not in `shapes` is closed.
    ///
    /// - Parameter shapes: The black area for each display that should have
    ///   an overlay, usually from `DisplaySnapshot.blackoutShape(for:)` for
    ///   each qualifying screen. Displays left out get no overlay.
    public func update(_ shapes: [DisplayID: BlackoutShape]) {
        // Each entry is recorded before the window is called, so an update
        // that AppKit triggers from inside show or close (for example through
        // a notification) sees the new state and does not repeat the work.
        for (id, entry) in entries where shapes[id] == nil {
            entries[id] = nil
            entry.window.close()
        }
        for (id, shape) in shapes where entries[id]?.shape != shape {
            let window = entries[id]?.window ?? factory.makeWindow()
            entries[id] = Entry(window: window, shape: shape)
            window.show(shape)
        }
    }

    /// Closes every overlay window, for example when the effect is turned off.
    public func removeAll() {
        update([:])
    }
}
