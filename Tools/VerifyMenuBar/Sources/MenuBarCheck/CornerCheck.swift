import Foundation

/// How dark one area of a corner fillet is.
public struct CornerArea: Equatable, Sendable {
    /// How many pixels were checked: those wholly outside the area's arc,
    /// so its anti-aliased edge does not count.
    public var pixels: Int
    /// The share of pixels whose channels are all at most ``Limits/cornerDarkMaximum``.
    public var darkShare: Double
    /// The share of exact #000000 pixels.
    public var blackShare: Double
    /// The pixel with the largest channel value.
    public var brightest: PixelSample?

    /// True when at least ``Limits/minimumCornerDarkShare`` of the area is dark.
    public var isDark: Bool {
        darkShare >= Limits.minimumCornerDarkShare
    }
}

/// Whether one corner fillet below the strip is dark: its inner area must
/// be, since a maximized window may cover the rest with its rounded corner.
public struct CornerCheck: Equatable, Sendable {
    /// Which corner.
    public var side: Side
    /// The radius of ``inner`` in points: ``Limits/innerCornerRadius``, or
    /// the fillet radius when that is smaller.
    public var innerRadius: Double
    /// The area outside a quarter circle of ``innerRadius`` at the screen corner.
    public var inner: CornerArea
    /// The rest of the fillet of the layout's radius; empty when the
    /// fillet is no larger than the inner area.
    public var rest: CornerArea

    /// True when the inner area is dark; the rest does not count.
    public var passed: Bool {
        inner.isDark
    }
}

extension MenuBarAnalysis {
    /// Measures the inner area and the rest of the fillet below the strip at each edge.
    static func checkCorners(_ image: RGBAImage, layout: CaptureLayout) throws(AnalysisError) -> [CornerCheck] {
        guard layout.filletRadius > 0 else {
            return []
        }
        let radius = layout.filletRadius * layout.scale
        let top = layout.menuBarHeight * layout.scale
        let endRow = Int((top + radius).rounded(.up))
        guard image.height >= endRow else {
            throw .tooShort(needed: endRow, actual: image.height, forCorners: true)
        }
        let innerRadius = min(Limits.innerCornerRadius, layout.filletRadius)
        let inner = innerRadius * layout.scale
        return [Side.left, .right].map { side in
            CornerCheck(
                side: side,
                innerRadius: innerRadius,
                inner: measureCorner(image, side: side, top: top, radius: inner),
                rest: measureCorner(image, side: side, top: top, radius: radius, excluding: inner)
            )
        }
    }

    /// Measures the pixels of a fillet of `radius` pixels below the strip at
    /// one edge, as `BlackoutShape` draws it, minus a fillet of `excluded`
    /// pixels: the pixels whose center is in the square and at least one
    /// pixel outside the arc, so its anti-aliased edge is left out.
    private static func measureCorner(
        _ image: RGBAImage,
        side: Side,
        top: Double,
        radius: Double,
        excluding excluded: Double = 0
    ) -> CornerArea {
        func isInFillet(_ across: Double, _ down: Double, radius: Double) -> Bool {
            across < radius && down < radius && hypot(radius - across, radius - down) >= radius + 1
        }
        let columns = min(image.width, Int(radius.rounded(.up)))
        var pixels = 0
        var dark = 0
        var black = 0
        var brightest: PixelSample?
        for row in Int(top.rounded(.up))..<Int((top + radius).rounded(.up)) {
            for offset in 0..<columns {
                // Pixel centers, measured from the screen edge and the strip.
                let across = Double(offset) + 0.5
                let down = Double(row) + 0.5 - top
                guard isInFillet(across, down, radius: radius), !isInFillet(across, down, radius: excluded) else {
                    continue
                }
                let column = side == .left ? offset : image.width - 1 - offset
                let color = image[column, row]
                pixels += 1
                if color.maxChannel <= Limits.cornerDarkMaximum {
                    dark += 1
                }
                if color == .black {
                    black += 1
                }
                if color.maxChannel > brightest?.color.maxChannel ?? 0 {
                    brightest = PixelSample(column: column, row: row, color: color)
                }
            }
        }
        return CornerArea(
            pixels: pixels,
            darkShare: pixels > 0 ? Double(dark) / Double(pixels) : 1,
            blackShare: pixels > 0 ? Double(black) / Double(pixels) : 1,
            brightest: brightest
        )
    }
}
