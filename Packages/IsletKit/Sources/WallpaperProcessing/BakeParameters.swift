/// What to paint into a wallpaper, in pixels of the screen that shows it.
///
/// All lengths are screen pixels (points times the backing scale factor),
/// not image pixels. ``WallpaperBaker`` maps them to each image for the
/// default "Fill Screen" placement: the image is scaled uniformly until it
/// covers the screen, centered, and the overflow is cropped.
public struct BakeParameters: Sendable, Hashable {
    /// The allowed values of ``safetyMargin``, in screen pixels.
    public static let safetyMarginRange = 0...2

    /// The width of the target screen in pixels.
    public let screenWidth: Int

    /// The height of the target screen in pixels.
    public let screenHeight: Int

    /// The height of the black strip in screen pixels: the menu bar height
    /// times the backing scale factor.
    public let stripHeight: Int

    /// The radius of the concave black corner fillets below the strip, at
    /// the left and right screen edges, in screen pixels. 0 draws none.
    public let filletRadius: Int

    /// Extra screen pixel rows, within ``safetyMarginRange``, that move the
    /// bottom edge of the black (strip and fillets) down.
    public let safetyMargin: Int

    /// Creates bake parameters. ``WallpaperBaker/bake(_:with:)`` checks the
    /// values and throws ``WallpaperProcessingError/invalidParameters(_:)``
    /// for values out of range.
    ///
    /// - Parameters:
    ///   - screenWidth: The screen width in pixels.
    ///   - screenHeight: The screen height in pixels.
    ///   - stripHeight: The black strip height in screen pixels.
    ///   - filletRadius: The corner fillet radius in screen pixels, or 0.
    ///   - safetyMargin: Extra black rows in screen pixels, 0 to 2.
    public init(
        screenWidth: Int,
        screenHeight: Int,
        stripHeight: Int,
        filletRadius: Int,
        safetyMargin: Int = 0
    ) {
        self.screenWidth = screenWidth
        self.screenHeight = screenHeight
        self.stripHeight = stripHeight
        self.filletRadius = filletRadius
        self.safetyMargin = safetyMargin
    }

    /// The bottom edge of the black, in screen pixel rows from the top.
    ///
    /// Use it only after ``validate()``, which rules out overflow.
    var blackEdge: Int { stripHeight + safetyMargin }

    /// Throws ``WallpaperProcessingError/invalidParameters(_:)`` naming the
    /// first value that is out of range.
    ///
    /// Any `Int` values are allowed in: the checks never overflow, so
    /// absurd values throw instead of trapping.
    func validate() throws(WallpaperProcessingError) {
        func fail(_ reason: String) -> WallpaperProcessingError { .invalidParameters(reason) }
        guard screenWidth > 0, screenHeight > 0 else {
            throw fail("screen size must be positive, got \(screenWidth) x \(screenHeight) px")
        }
        guard stripHeight > 0 else {
            throw fail("strip height must be positive, got \(stripHeight) px")
        }
        guard Self.safetyMarginRange.contains(safetyMargin) else {
            throw fail("safety margin must be 0 to 2 px, got \(safetyMargin) px")
        }
        guard filletRadius >= 0, filletRadius <= screenWidth / 2 else {
            throw fail("fillet radius must be 0 to half the screen width, got \(filletRadius) px")
        }
        let (edge, edgeOverflows) = stripHeight.addingReportingOverflow(safetyMargin)
        let (total, totalOverflows) = edge.addingReportingOverflow(filletRadius)
        guard !edgeOverflows, !totalOverflows, total < screenHeight else {
            throw fail(
                "strip (\(stripHeight) px), margin (\(safetyMargin) px) and fillet (\(filletRadius) px)"
                    + " must be shorter than the screen (\(screenHeight) px)"
            )
        }
    }
}
