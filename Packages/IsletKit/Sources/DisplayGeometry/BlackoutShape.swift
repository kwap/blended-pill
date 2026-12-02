import CoreGraphics

/// The black area at the top of one screen: the menu bar strip and a concave
/// corner fillet below it at each side edge.
///
/// The fillets cover the wallpaper triangles beside the rounded top corners
/// of windows that fill the screen (ADR 0001). The overlay window draws
/// ``path``. Wallpaper baking draws the same shape from its own copy in
/// `WallpaperProcessing`, in image pixels, because that module may not
/// import this one (ADR 0003). Keep the two in step.
public struct BlackoutShape: Sendable, Equatable {
    /// The default corner fillet radius in points.
    ///
    /// It covers every partly transparent corner pixel of maximized windows
    /// on macOS 27 (ADR 0001).
    public static let defaultFilletRadius = 28.0

    /// The whole screen in global points.
    public let screenFrame: CGRect
    /// Pixels per point of the screen.
    public let backingScaleFactor: Double
    /// The strip height in points: the menu bar height, at most the screen height.
    public let stripHeight: Double
    /// The fillet radius in points: at most half the screen width and the
    /// space below the strip; 0 means no fillets.
    public let filletRadius: Double

    /// Creates the shape for a screen.
    ///
    /// Negative or non-finite lengths become 0, and lengths that do not fit
    /// the screen are clamped.
    ///
    /// - Parameters:
    ///   - screenFrame: The whole screen in global points.
    ///   - backingScaleFactor: Pixels per point.
    ///   - stripHeight: The menu bar height in points.
    ///   - filletRadius: The corner fillet radius in points.
    public init(
        screenFrame: CGRect,
        backingScaleFactor: Double,
        stripHeight: Double,
        filletRadius: Double = BlackoutShape.defaultFilletRadius
    ) {
        let width = Double(screenFrame.width)
        let height = Double(screenFrame.height)
        let strip = Self.clamp(stripHeight, to: height)
        self.screenFrame = screenFrame
        self.backingScaleFactor = backingScaleFactor
        self.stripHeight = strip
        self.filletRadius = Self.clamp(filletRadius, to: min(width / 2, height - strip))
    }

    /// The strip and fillets together in global points.
    ///
    /// The full screen width at the top, ``stripHeight`` plus
    /// ``filletRadius`` tall. Use it as the overlay window frame.
    public var frame: CGRect {
        let height = stripHeight + filletRadius
        return CGRect(
            x: screenFrame.minX,
            y: screenFrame.maxY - height,
            width: screenFrame.width,
            height: height
        )
    }

    /// The strip alone in global points.
    public var stripRect: CGRect {
        CGRect(
            x: screenFrame.minX,
            y: screenFrame.maxY - stripHeight,
            width: screenFrame.width,
            height: stripHeight
        )
    }

    /// The strip in the screen's backing pixels.
    ///
    /// The origin is the top left of the screen, y down, as in a screenshot.
    /// A partly covered pixel row counts as a full row (``PixelRounding``).
    public var stripPixelRect: CGRect {
        CGRect(
            x: 0,
            y: 0,
            width: PixelRounding.pixelsCovering(points: Double(screenFrame.width), scale: backingScaleFactor),
            height: PixelRounding.pixelsCovering(points: stripHeight, scale: backingScaleFactor)
        )
    }

    /// The strip and both fillets as one closed path, in points, in the
    /// local coordinates of ``frame``: origin at its bottom left, y up.
    ///
    /// The strip spans the top ``stripHeight`` points. Below it, each fillet
    /// is the corner of a ``filletRadius`` square that lies outside a quarter
    /// circle, so it runs one radius along the strip and one radius down the
    /// screen edge.
    ///
    /// An overlay view fills it as is (a non-flipped view, or a shape layer).
    /// To draw it into an image of the screen, in a y-up `CGContext` where
    /// the screen spans `left` to the right and down from `top` (in pixels),
    /// with `scale` pixels per point: `translateBy(x: left, y: top - frame.height * scale)`,
    /// then `scaleBy(x: scale, y: scale)`, then fill the path. The
    /// wallpaper baker does not use this path; see the type's overview.
    public var path: CGPath {
        let width = Double(screenFrame.width)
        let radius = filletRadius
        let path = CGMutablePath()
        path.addRect(CGRect(x: 0, y: radius, width: width, height: stripHeight))
        guard radius > 0 else {
            return path
        }
        // Each fillet: from the corner where the strip meets the screen edge,
        // one radius along the strip, a quarter circle tangent to the strip
        // and the edge down to one radius below the corner, then back up.
        for (edgeX, inward) in [(0.0, radius), (width, -radius)] {
            let corner = CGPoint(x: edgeX, y: radius)
            path.move(to: corner)
            path.addLine(to: CGPoint(x: edgeX + inward, y: radius))
            path.addArc(tangent1End: corner, tangent2End: CGPoint(x: edgeX, y: 0), radius: radius)
            path.closeSubpath()
        }
        return path
    }

    /// Returns the value limited to 0 through `limit`; non-finite values give 0.
    private static func clamp(_ value: Double, to limit: Double) -> Double {
        guard value.isFinite, value > 0, limit > 0 else {
            return 0
        }
        return min(value, limit)
    }
}
