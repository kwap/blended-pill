import CoreGraphics

/// How macOS "Fill Screen" places an image on a screen.
///
/// The image is scaled uniformly until it covers the screen and centered,
/// and the overflow is cropped equally on both sides. This is the default
/// placement for desktop pictures.
struct FillPlacement: Equatable {
    /// Screen pixels per image pixel.
    let scale: Double

    /// Image pixels cropped off the left edge (and as many off the right).
    let hiddenLeft: Double

    /// Image pixels cropped off the top edge (and as many off the bottom).
    let hiddenTop: Double

    /// Places an image of the given size on a screen of the given size.
    ///
    /// - Parameters:
    ///   - imageWidth: The upright image width in pixels, greater than 0.
    ///   - imageHeight: The upright image height in pixels, greater than 0.
    ///   - screenWidth: The screen width in pixels, greater than 0.
    ///   - screenHeight: The screen height in pixels, greater than 0.
    init(imageWidth: Int, imageHeight: Int, screenWidth: Int, screenHeight: Int) {
        let scale = max(
            Double(screenWidth) / Double(imageWidth),
            Double(screenHeight) / Double(imageHeight)
        )
        self.scale = scale
        hiddenLeft = (Double(imageWidth) - Double(screenWidth) / scale) / 2
        hiddenTop = (Double(imageHeight) - Double(screenHeight) / scale) / 2
    }

    /// The image x coordinate shown at a screen x coordinate.
    func imageX(screenX: Double) -> Double { hiddenLeft + screenX / scale }

    /// The image y coordinate (from the top) shown at a screen y coordinate.
    func imageY(screenY: Double) -> Double { hiddenTop + screenY / scale }
}

/// The black shapes for one frame, in the frame's upright pixels: origin at
/// the top left, y pointing down.
struct BlackoutLayout: Equatable {
    /// How far above a whole number a row edge may be and still count as
    /// that whole row.
    ///
    /// Keeps floating-point noise from adding a row.
    static let rowTolerance = 0.001

    /// Image rows from the top that show the strip and the safety margin.
    ///
    /// These must decode as exactly #000000.
    let coveredRows: Int

    /// Image rows from the top that are painted black: ``coveredRows`` plus
    /// the format's bleed rows, extended to the format's next coding block
    /// boundary of the stored image.
    let paintedRows: Int

    /// The corner fillets, or nil when the radius is 0.
    let fillets: Fillets?

    /// Lays out the black shapes for one upright frame.
    ///
    /// - Parameters:
    ///   - width: The upright frame width in pixels.
    ///   - height: The upright frame height in pixels.
    ///   - parameters: Validated bake parameters.
    ///   - format: The output format, which sets the block alignment.
    ///   - gridStartsAtTop: Whether the stored pixel grid starts at the
    ///     upright top edge. It does not when the frame's orientation turns
    ///     the stored bottom or right edge to the top.
    init(width: Int, height: Int, parameters: BakeParameters, format: WallpaperFormat, gridStartsAtTop: Bool) {
        let placement = FillPlacement(
            imageWidth: width,
            imageHeight: height,
            screenWidth: parameters.screenWidth,
            screenHeight: parameters.screenHeight
        )
        let edge = placement.imageY(screenY: Double(parameters.blackEdge))
        let covered = min(height, Self.coveringRows(edge))
        coveredRows = covered
        paintedRows = Self.alignedRows(
            covering: covered,
            length: height,
            format: format,
            gridStartsAtTop: gridStartsAtTop
        )
        if parameters.filletRadius > 0 {
            fillets = Fillets(
                top: edge,
                radius: Double(parameters.filletRadius) / placement.scale,
                left: placement.imageX(screenX: 0),
                right: placement.imageX(screenX: Double(parameters.screenWidth))
            )
        } else {
            fillets = nil
        }
    }

    /// The whole rows needed to cover everything above `edge`.
    static func coveringRows(_ edge: Double) -> Int {
        let nearest = edge.rounded()
        if abs(edge - nearest) <= rowTolerance {
            return max(0, Int(nearest))
        }
        return max(0, Int(edge.rounded(.up)))
    }

    /// Extends `rows` past the format's bleed rows and on to its coding
    /// block boundary of the stored pixel grid, so `rows` decode as #000000.
    ///
    /// - Parameters:
    ///   - rows: The rows that must be black, from the upright top.
    ///   - length: The upright height of the frame.
    ///   - format: The output format: see ``WallpaperFormat/codingBlockSize``
    ///     and ``WallpaperFormat/bleedRows``.
    ///   - gridStartsAtTop: Whether block 0 of the stored grid is at the
    ///     upright top. If not, it is at the upright bottom, so the boundary
    ///     is counted from there.
    /// - Returns: The rows to paint, at least `rows` and at most `length`.
    static func alignedRows(covering rows: Int, length: Int, format: WallpaperFormat, gridStartsAtTop: Bool) -> Int {
        guard rows > 0 else {
            return 0
        }
        let block = format.codingBlockSize
        let needed = min(length, rows + format.bleedRows)
        if gridStartsAtTop {
            return min(length, (needed + block - 1) / block * block)
        }
        let unpainted = (length - needed) / block * block
        return length - unpainted
    }
}

/// The two concave corner fillets below the strip, at the left and right
/// screen edges, in upright image pixels (origin top left, y down).
///
/// Each fillet is a square of side ``radius`` whose top edge lies on the
/// black edge, minus a quarter circle centered at the square's inner bottom
/// corner. It fills the triangle beside the rounded top corner of a window
/// that starts at the menu bar bottom (ADR 0001, decision 3).
///
/// This is a local copy of the fillets in `DisplayGeometry.BlackoutShape`,
/// which the overlay draws. The module graph (ADR 0003) does not let
/// `WallpaperProcessing` import `DisplayGeometry`. This copy also works in
/// image pixels, y down, with the fillets at the visible edges of a
/// cropped image. Keep the two shapes in step; sharing one needs a change
/// to ADR 0003.
struct Fillets: Equatable {
    /// The y coordinate of the fillets' top edge: the black edge.
    let top: Double

    /// The fillet radius in image pixels.
    let radius: Double

    /// The image x coordinate of the screen's left edge.
    let left: Double

    /// The image x coordinate of the screen's right edge.
    let right: Double

    /// Both fillets as one closed path, in the same coordinates.
    func path() -> CGPath {
        let path = CGMutablePath()
        // The arc angles are measured from +x toward +y. With y down, -pi/2
        // points up, so the left arc runs from the top point to the left
        // point by decreasing angle (clockwise: true), the right arc from
        // the top point to the right point by increasing angle.
        path.move(to: CGPoint(x: left, y: top))
        path.addLine(to: CGPoint(x: left + radius, y: top))
        path.addArc(
            center: CGPoint(x: left + radius, y: top + radius),
            radius: radius,
            startAngle: -.pi / 2,
            endAngle: -.pi,
            clockwise: true
        )
        path.closeSubpath()
        path.move(to: CGPoint(x: right, y: top))
        path.addLine(to: CGPoint(x: right - radius, y: top))
        path.addArc(
            center: CGPoint(x: right - radius, y: top + radius),
            radius: radius,
            startAngle: -.pi / 2,
            endAngle: 0,
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}
