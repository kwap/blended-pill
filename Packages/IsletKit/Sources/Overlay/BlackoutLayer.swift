import DisplayGeometry
import QuartzCore

/// The layer of a live overlay window: the shape's path in opaque black,
/// everything else clear.
///
/// Core Animation draws it, so the window never runs a draw cycle. The
/// path is in the shape's local coordinates (bottom left, y up), which is
/// the layer's own orientation on macOS.
final class BlackoutLayer: CAShapeLayer {
    /// Creates a layer that paints nothing until ``paint(_:)``.
    override init() {
        super.init()
        // Gray 0 is the color space's black point, which every conversion
        // maps to zero components, so the display gets #000000 whatever its
        // profile. The tests render it into several color spaces.
        fillColor = CGColor(gray: 0, alpha: 1)
        strokeColor = nil
        backgroundColor = nil
        isOpaque = false
    }

    /// Creates a copy for Core Animation's presentation layer.
    ///
    /// - Parameter layer: The layer to copy.
    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable, message: "Overlay layers are never decoded")
    required init?(coder: NSCoder) {
        nil
    }

    /// Paints a shape, replacing the previous one.
    ///
    /// - Parameter shape: The black area of one screen.
    func paint(_ shape: BlackoutShape) {
        contentsScale = shape.backingScaleFactor
        path = shape.path
    }

    /// Returns no action for any change, so a new shape appears at once
    /// instead of morphing over a quarter second.
    ///
    /// - Parameter event: The changed property or event.
    /// - Returns: Always nil.
    override func action(forKey event: String) -> (any CAAction)? {
        nil
    }
}
