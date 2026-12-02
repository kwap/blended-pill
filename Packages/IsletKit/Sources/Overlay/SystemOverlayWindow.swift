// The AppKit edge of Overlay: the only file that creates windows. The
// window style follows ADR 0001 and was measured on the target Mac by the
// feasibility spike.

import AppKit
import DisplayGeometry

/// Makes the live overlay windows.
@MainActor
public struct SystemOverlayWindowFactory: OverlayWindowFactory {
    /// Creates the live window factory.
    public init() {}

    /// Returns a new borderless, click-through window that is not on screen yet.
    public func makeWindow() -> any OverlayWindow {
        BlackoutWindow()
    }
}

/// The window settings that place the overlay (ADR 0001).
@MainActor
enum OverlayWindowStyle {
    /// Just above the wallpaper: below the desktop icons, the Window Server
    /// "underbelly" scrim, every app window and the menu bar.
    ///
    /// A level above the underbelly turns a bright wallpaper's menus
    /// invisible, so there is no higher fallback.
    static let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)

    /// On every Space, fixed like the desktop in Mission Control and
    /// Exposé, and skipped when cycling windows.
    static let collectionBehavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

    /// Readable by other processes, the default.
    ///
    /// Screenshots and recordings then show the black bar as the user sees
    /// it, and `Tools/verify-menubar` can measure it. With `.none` they
    /// would show the wallpaper under the menu bar instead. The window shows
    /// nothing private, and window captures of other apps never include it.
    static let sharingType = NSWindow.SharingType.readOnly
}

/// A borderless, click-through window that paints one ``BlackoutShape``.
///
/// It never activates the app: it cannot become key or main, it ignores
/// the mouse, and it is ordered front without activation. It is not an
/// `NSPanel` with `.nonactivatingPanel`, because a panel hides when the app
/// deactivates unless told otherwise, and the spike measured this window.
final class BlackoutWindow: NSWindow, OverlayWindow {
    private let blackoutLayer = BlackoutLayer()

    /// Creates the window off screen, with nothing painted.
    init() {
        super.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        // The controller owns the window; AppKit must not release it on close.
        isReleasedWhenClosed = false
        level = OverlayWindowStyle.level
        collectionBehavior = OverlayWindowStyle.collectionBehavior
        sharingType = OverlayWindowStyle.sharingType
        ignoresMouseEvents = true
        isExcludedFromWindowsMenu = true
        canHide = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
        // A layer-hosting view: the black comes from the layer alone.
        let view = NSView()
        view.layer = blackoutLayer
        view.wantsLayer = true
        contentView = view
    }

    @available(*, unavailable, message: "Overlay windows are never decoded")
    required init?(coder: NSCoder) {
        nil
    }

    /// Always false: the overlay never takes keyboard focus.
    override var canBecomeKey: Bool { false }

    /// Always false: the overlay never becomes the main window.
    override var canBecomeMain: Bool { false }

    /// Returns the frame unchanged.
    ///
    /// AppKit documents that it calls this only for titled windows, so for
    /// this borderless window it is a safeguard: if AppKit ever constrains
    /// it, for example after a display change, the window still covers the
    /// menu bar area. The spike measured the window with this override.
    ///
    /// - Parameters:
    ///   - frameRect: The proposed frame.
    ///   - screen: The screen the window is on.
    /// - Returns: `frameRect`.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    /// Covers the shape's frame, paints its path black, and orders the
    /// window front without activating the app.
    ///
    /// - Parameter shape: The black area of one screen.
    func show(_ shape: BlackoutShape) {
        setFrame(shape.frame, display: false)
        blackoutLayer.paint(shape)
        orderFrontRegardless()
    }
}
