import CoreGraphics
import DisplayGeometry
import Testing

@Suite("Blackout shape")
struct BlackoutShapeTests {
    /// The shape on the target Mac: 45 pt menu bar, 28 pt fillets, 2x.
    let targetMac = BlackoutShape(
        screenFrame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
        backingScaleFactor: 2,
        stripHeight: 45
    )

    @Test("The strip sits at the top of the screen, 45 pt and 90 px tall")
    func stripRects() {
        #expect(targetMac.stripRect == CGRect(x: 0, y: 1088, width: 1736, height: 45))
        #expect(targetMac.stripPixelRect == CGRect(x: 0, y: 0, width: 3472, height: 90))
    }

    @Test("The frame adds the fillet radius below the strip")
    func frameIncludesFillets() {
        #expect(targetMac.frame == CGRect(x: 0, y: 1060, width: 1736, height: 73))
        // CoreGraphics leaves floating-point noise at the arc ends.
        #expect(targetMac.path.boundingBoxOfPath.isNear(CGRect(x: 0, y: 0, width: 1736, height: 73)))
    }

    @Test("Rects follow a screen that is not at the origin")
    func externalScreen() {
        let shape = BlackoutShape(
            screenFrame: CGRect(x: 1736, y: -307, width: 2560, height: 1440),
            backingScaleFactor: 1,
            stripHeight: 24
        )
        #expect(shape.frame == CGRect(x: 1736, y: 1081, width: 2560, height: 52))
        #expect(shape.stripRect == CGRect(x: 1736, y: 1109, width: 2560, height: 24))
        #expect(shape.stripPixelRect == CGRect(x: 0, y: 0, width: 2560, height: 24))
    }

    @Test("A partly covered pixel row counts in the pixel rect")
    func fractionalStrip() {
        let shape = BlackoutShape(
            screenFrame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
            backingScaleFactor: 2,
            stripHeight: 44.3
        )
        #expect(shape.stripPixelRect.height == 89)
    }

    @Test(
        "The path covers the strip and the outer corner of each fillet square",
        arguments: [
            CGPoint(x: 868, y: 72),  // strip, under the island
            CGPoint(x: 0.5, y: 46),  // strip, left end
            CGPoint(x: 4, y: 24),  // left fillet, near the screen edge
            CGPoint(x: 0.5, y: 8),  // left fillet, low on the screen edge
            CGPoint(x: 1732, y: 24),  // right fillet
            CGPoint(x: 1735.5, y: 8),
        ])
    func covers(point: CGPoint) {
        #expect(targetMac.path.contains(point))
    }

    @Test(
        "The path leaves the wallpaper below the strip and inside the fillet arcs",
        arguments: [
            CGPoint(x: 868, y: 14),  // below the strip, middle
            CGPoint(x: 20, y: 8),  // inside the left arc: a window's rounded corner
            CGPoint(x: 1716, y: 8),  // inside the right arc
            CGPoint(x: 29, y: 27),  // right of the left fillet square
        ])
    func leavesClear(point: CGPoint) {
        #expect(!targetMac.path.contains(point))
    }

    @Test("Drawn into a 2x screen image, black ends at row 90 and fills the corners")
    func rendersIntoImage() throws {
        let pixels = try render(targetMac, scale: 2)
        let island = 1736
        let blackRowsUnderIsland = (0..<pixels.height).prefix { pixels[island, $0] == 0 }.count
        #expect(blackRowsUnderIsland == 90)
        #expect(pixels[0, 91] == 0)  // top-left fillet, just below the strip
        #expect(pixels[3471, 91] == 0)  // top-right fillet
        #expect(pixels[40, 140] == 255)  // inside the left arc
        #expect(pixels[island, 140] == 255)
        #expect(pixels[0, pixels.height - 1] == 255)  // bottom of the screen
    }

    @Test("A zero radius gives the strip alone")
    func noFillets() {
        let shape = BlackoutShape(
            screenFrame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
            backingScaleFactor: 2,
            stripHeight: 45,
            filletRadius: 0
        )
        #expect(shape.frame == shape.stripRect)
        #expect(shape.path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 1736, height: 45))
    }

    @Test(
        "Unusable radii are clamped",
        arguments: [
            (radius: -5.0, expected: 0.0),
            (radius: .nan, expected: 0.0),
            (radius: .infinity, expected: 0.0),
            (radius: 5000.0, expected: 868.0),  // half the screen width
        ])
    func clampsRadius(radius: Double, expected: Double) {
        let shape = BlackoutShape(
            screenFrame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
            backingScaleFactor: 2,
            stripHeight: 45,
            filletRadius: radius
        )
        #expect(shape.filletRadius == expected)
    }

    @Test("A strip taller than the screen is clamped and leaves no room for fillets")
    func clampsStrip() {
        let shape = BlackoutShape(
            screenFrame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
            backingScaleFactor: 2,
            stripHeight: 2000
        )
        #expect(shape.stripHeight == 1133)
        #expect(shape.filletRadius == 0)
        #expect(shape.frame == CGRect(x: 0, y: 0, width: 1736, height: 1133))
    }
}

extension CGRect {
    /// Whether every edge is within a nanopoint of the other rect's.
    fileprivate func isNear(_ other: CGRect) -> Bool {
        [minX - other.minX, minY - other.minY, maxX - other.maxX, maxY - other.maxY]
            .allSatisfy { abs($0) < 1e-9 }
    }
}

/// An 8-bit gray image, indexed by column and row from the top left.
private struct GrayPixels {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    subscript(column: Int, row: Int) -> UInt8 {
        bytes[row * width + column]
    }
}

private struct RenderError: Error {}

/// Fills a white image of the whole screen at `scale`, then paints the
/// shape's path black with the recipe in ``BlackoutShape/path``.
private func render(_ shape: BlackoutShape, scale: Double) throws -> GrayPixels {
    let width = Int(shape.screenFrame.width * scale)
    let height = Int(shape.screenFrame.height * scale)
    var bytes = [UInt8](repeating: 0, count: width * height)
    try bytes.withUnsafeMutableBytes { buffer in
        guard
            let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        else {
            throw RenderError()
        }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // The screen spans the whole image: left 0, top at the image height.
        context.translateBy(x: 0, y: Double(height) - shape.frame.height * scale)
        context.scaleBy(x: scale, y: scale)
        context.addPath(shape.path)
        context.setFillColor(gray: 0, alpha: 1)
        context.fillPath()
    }
    return GrayPixels(width: width, height: height, bytes: bytes)
}
