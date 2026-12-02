// Overlay: one borderless, click-through black window per screen at
// desktop window level + 1, covering the menu bar strip and the concave
// corner fillets below it. Main-actor AppKit code; geometry comes from
// DisplayGeometry as plain values. OverlayController owns the lifecycle and
// reaches AppKit only through OverlayWindowFactory, so tests run without a
// window server. See docs/ARCHITECTURE.md and ADR 0001.

import DisplayGeometry

/// One overlay window, as ``OverlayController`` drives it.
///
/// The live window comes from ``SystemOverlayWindowFactory``. Tests use a
/// fake that records the calls.
@MainActor
public protocol OverlayWindow: AnyObject {
    /// Covers the shape's frame, paints its path black, and puts the window
    /// on screen.
    ///
    /// The controller calls it once for a new window and again only when the
    /// display's shape changes.
    ///
    /// - Parameter shape: The black area of one screen.
    func show(_ shape: BlackoutShape)

    /// Takes the window off screen for good.
    ///
    /// The controller then drops the window and never shows it again.
    func close()
}

/// Makes overlay windows.
@MainActor
public protocol OverlayWindowFactory {
    /// Returns a new window that is not on screen yet.
    func makeWindow() -> any OverlayWindow
}
