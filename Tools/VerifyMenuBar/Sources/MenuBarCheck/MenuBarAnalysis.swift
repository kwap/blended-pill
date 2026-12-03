import Foundation

/// Where the menu bar, the camera housing and the corner fillets lie in a
/// capture of the top of one display.
///
/// Points are measured from the display's top-left corner. Row 0 of the
/// capture is the top edge of the display.
public struct CaptureLayout: Equatable, Sendable {
    /// Pixels per point in the capture.
    public var scale: Double
    /// The menu bar height in points: the strip that must be black.
    public var menuBarHeight: Double
    /// The camera housing's horizontal span in points, if the display has one.
    public var island: ClosedRange<Double>?
    /// The corner fillet radius in points; 0 skips the corner check.
    public var filletRadius: Double

    /// Creates a layout.
    ///
    /// - Parameters:
    ///   - scale: Pixels per point in the capture.
    ///   - menuBarHeight: The menu bar height in points.
    ///   - island: The camera housing's span in points, if any.
    ///   - filletRadius: The corner fillet radius in points; 0 for none.
    public init(scale: Double, menuBarHeight: Double, island: ClosedRange<Double>?, filletRadius: Double) {
        self.scale = scale
        self.menuBarHeight = menuBarHeight
        self.island = island
        self.filletRadius = filletRadius
    }

    /// Rows that lie wholly inside the menu bar.
    var stripRows: Int {
        Int((menuBarHeight * scale + 1e-9).rounded(.down))
    }
}

/// The pass limits of the checks.
///
/// They come from ADR 0001 and the spike's captures on the target Mac
/// (`docs/spike/shots`).
public enum Limits {
    /// The least share of exact #000000 pixels in the strip, island left out.
    ///
    /// Menu titles and status items take the rest; a full menu bar on the
    /// target Mac measured 92 to 94 %.
    public static let minimumBlackShare = 0.75
    /// Points at the top and at the bottom of the strip that hold no text or
    /// icons, so every pixel there must be #000000.
    public static let edgeBand = 4.0
    /// Points beside the camera housing that the strip and text checks leave out.
    ///
    /// An expanded island reaches past the housing: the spike's captures
    /// over bright wallpapers show a gray pill outline 39 pt past each side
    /// of it.
    public static let islandMargin = 60.0
    /// The brightest channel value a corner pixel may have to count as dark.
    public static let cornerDarkMaximum: UInt8 = 24
    /// The least share of dark pixels in each corner fillet.
    public static let minimumCornerDarkShare = 0.99
    /// The least contrast ratio of the menu text (WCAG AA, normal text).
    public static let minimumContrast = 4.5
}

/// A pixel position in a capture and its color.
public struct PixelSample: Equatable, Sendable {
    /// The column from the left.
    public var column: Int
    /// The row from the top.
    public var row: Int
    /// The pixel's color.
    public var color: RGB

    /// Creates a sample.
    ///
    /// - Parameters:
    ///   - column: The column from the left.
    ///   - row: The row from the top.
    ///   - color: The pixel's color.
    public init(column: Int, row: Int, color: RGB) {
        self.column = column
        self.row = row
        self.color = color
    }
}

/// Whether the strip is #000000 apart from menu titles, status items and the island.
public struct StripCheck: Equatable, Sendable {
    /// The strip spans rows `0..<rows`.
    public var rows: Int
    /// How many pixels were checked (island columns left out).
    public var pixels: Int
    /// The share of exact #000000 pixels.
    public var blackShare: Double
    /// The most common color.
    public var mostCommon: RGB
    /// The rows at the strip's top and bottom that must be all #000000.
    public var edgeRows: [Range<Int>]
    /// How many pixels in ``edgeRows`` are not #000000.
    public var edgeOffenders: Int
    /// The first pixel in ``edgeRows`` that is not #000000, row by row.
    public var firstOffender: PixelSample?

    /// True when enough of the strip is #000000 and the edge rows all are.
    public var passed: Bool {
        pixels > 0 && blackShare >= Limits.minimumBlackShare && edgeOffenders == 0
    }
}

/// A side of the display.
public enum Side: String, Sendable {
    /// The left edge.
    case left
    /// The right edge.
    case right
}

/// Whether one corner fillet below the strip is dark.
public struct CornerCheck: Equatable, Sendable {
    /// Which corner.
    public var side: Side
    /// How many fillet pixels were checked: those wholly outside the arc,
    /// so its anti-aliased edge does not count.
    public var pixels: Int
    /// The share of pixels whose channels are all at most ``Limits/cornerDarkMaximum``.
    public var darkShare: Double
    /// The share of exact #000000 pixels.
    public var blackShare: Double
    /// The pixel with the largest channel value.
    public var brightest: PixelSample?

    /// True when enough of the fillet is dark.
    public var passed: Bool {
        darkShare >= Limits.minimumCornerDarkShare
    }
}

/// How the menu titles stand out from the strip.
///
/// The background is the median luminance of the strip left of the island,
/// where the app menus are (status items are often colored). The text is
/// the brightest or darkest 0.1 %, whichever contrasts more.
public struct TextCheck: Equatable, Sendable {
    /// The background's relative luminance, 0 to 1.
    public var backgroundLuminance: Double
    /// The text's relative luminance, 0 to 1.
    public var textLuminance: Double
    /// True for light text, false for dark text.
    public var isLight: Bool
    /// The WCAG contrast ratio of text and background, 1 to 21.
    public var contrast: Double

    /// True for light text with at least ``Limits/minimumContrast``.
    public var passed: Bool {
        isLight && contrast >= Limits.minimumContrast
    }
}

/// Why a capture could not be checked.
public enum AnalysisError: Error, Equatable, CustomStringConvertible {
    /// The capture has fewer rows than the checks need.
    case tooShort(needed: Int, actual: Int, forCorners: Bool)
    /// The layout has a value that is not positive or not finite.
    case invalidLayout(String)

    /// A message for the command line.
    public var description: String {
        switch self {
        case .tooShort(let needed, let actual, let forCorners):
            "the image is \(actual) px tall; the \(forCorners ? "corner fillets" : "menu bar") needs \(needed) rows"
                + (forCorners ? ". Pass --fillet-radius 0 to skip the corner check" : "")
        case .invalidLayout(let reason):
            "invalid layout: \(reason)"
        }
    }
}

/// The pixel checks of one capture: black strip, dark corners, light text.
public struct MenuBarAnalysis: Equatable, Sendable {
    /// The layout the capture was checked against.
    public var layout: CaptureLayout
    /// The strip check.
    public var strip: StripCheck
    /// The corner checks, left then right; empty when the radius is 0.
    public var corners: [CornerCheck]
    /// The menu text check.
    public var text: TextCheck

    /// True when every check passed.
    public var passed: Bool {
        strip.passed && corners.allSatisfy(\.passed) && text.passed
    }

    /// Checks a capture.
    ///
    /// - Parameters:
    ///   - image: A capture of the top of one display, as wide as the display.
    ///   - layout: Where the menu bar, island and fillets are.
    /// - Throws: ``AnalysisError`` when the layout is invalid or the image
    ///   too short for the checks.
    public init(image: RGBAImage, layout: CaptureLayout) throws(AnalysisError) {
        try Self.validate(layout)
        let rows = layout.stripRows
        guard rows > 0, image.height >= rows else {
            throw .tooShort(needed: max(rows, 1), actual: image.height, forCorners: false)
        }
        self.layout = layout
        strip = Self.checkStrip(image, layout: layout)
        corners = try Self.checkCorners(image, layout: layout)
        text = Self.checkText(image, layout: layout)
    }

    // MARK: - Checks

    private static func validate(_ layout: CaptureLayout) throws(AnalysisError) {
        guard layout.scale.isFinite, layout.scale > 0 else {
            throw .invalidLayout("scale must be positive")
        }
        guard layout.menuBarHeight.isFinite, layout.menuBarHeight > 0 else {
            throw .invalidLayout("menu bar height must be positive")
        }
        guard layout.filletRadius.isFinite, layout.filletRadius >= 0 else {
            throw .invalidLayout("fillet radius must be 0 or more")
        }
    }

    /// Columns of the housing plus ``Limits/islandMargin`` on each side.
    private static func islandColumns(_ layout: CaptureLayout, width: Int) -> Range<Int> {
        guard let island = layout.island else {
            return 0..<0
        }
        let low = Int(((island.lowerBound - Limits.islandMargin) * layout.scale).rounded(.down))
        let high = Int(((island.upperBound + Limits.islandMargin) * layout.scale).rounded(.up))
        return min(max(0, low), width)..<min(max(0, high), width)
    }

    private static func checkStrip(_ image: RGBAImage, layout: CaptureLayout) -> StripCheck {
        let rows = layout.stripRows
        let island = islandColumns(layout, width: image.width)
        let band = min(rows / 2, max(1, Int((Limits.edgeBand * layout.scale).rounded())))
        let edgeRows = [0..<band, (rows - band)..<rows]
        var counts: [RGB: Int] = [:]
        var pixels = 0
        var black = 0
        var offenders = 0
        var first: PixelSample?
        for row in 0..<rows {
            let isEdge = edgeRows.contains { $0.contains(row) }
            for column in 0..<image.width where !island.contains(column) {
                let color = image[column, row]
                pixels += 1
                counts[color, default: 0] += 1
                if color == .black {
                    black += 1
                } else if isEdge {
                    offenders += 1
                    if first == nil {
                        first = PixelSample(column: column, row: row, color: color)
                    }
                }
            }
        }
        return StripCheck(
            rows: rows,
            pixels: pixels,
            blackShare: pixels > 0 ? Double(black) / Double(pixels) : 0,
            mostCommon: counts.max { $0.value < $1.value }?.key ?? .black,
            edgeRows: edgeRows,
            edgeOffenders: offenders,
            firstOffender: first
        )
    }

    /// Checks the pixels outside a quarter circle of the fillet radius in
    /// the square below the strip at each edge, as `BlackoutShape` draws it.
    private static func checkCorners(_ image: RGBAImage, layout: CaptureLayout) throws(AnalysisError) -> [CornerCheck] {
        guard layout.filletRadius > 0 else {
            return []
        }
        let radius = layout.filletRadius * layout.scale
        let top = layout.menuBarHeight * layout.scale
        let firstRow = Int(top.rounded(.up))
        let endRow = Int((top + radius).rounded(.up))
        guard image.height >= endRow else {
            throw .tooShort(needed: endRow, actual: image.height, forCorners: true)
        }
        let columns = min(image.width, Int(radius.rounded(.up)))
        return [Side.left, .right].map { side in
            var pixels = 0
            var dark = 0
            var black = 0
            var brightest: PixelSample?
            for row in firstRow..<endRow {
                for offset in 0..<columns {
                    // Pixel centers, measured from the screen edge and the strip.
                    let across = Double(offset) + 0.5
                    let down = Double(row) + 0.5 - top
                    // One pixel off the arc, so its anti-aliased edge is left out.
                    guard across < radius, down < radius,
                        hypot(radius - across, radius - down) >= radius + 1
                    else {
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
            return CornerCheck(
                side: side,
                pixels: pixels,
                darkShare: pixels > 0 ? Double(dark) / Double(pixels) : 1,
                blackShare: pixels > 0 ? Double(black) / Double(pixels) : 1,
                brightest: brightest
            )
        }
    }

    /// Measures the strip left of the island and its margin (or the left
    /// half without an island).
    private static func checkText(_ image: RGBAImage, layout: CaptureLayout) -> TextCheck {
        let end = layout.island == nil ? image.width / 2 : islandColumns(layout, width: image.width).lowerBound
        let columns = 0..<max(1, end)
        var histogram = [Int](repeating: 0, count: 1001)
        var pixels = 0
        for row in 0..<layout.stripRows {
            for column in columns {
                histogram[Int((image[column, row].luminance * 1000).rounded())] += 1
                pixels += 1
            }
        }
        func percentile(_ fraction: Double) -> Double {
            let target = Int((Double(pixels) * fraction).rounded(.down))
            var seen = 0
            for (bin, count) in histogram.enumerated() {
                seen += count
                if seen > target {
                    return Double(bin) / 1000
                }
            }
            return 1
        }
        let background = percentile(0.5)
        let brightest = percentile(0.999)
        let darkest = percentile(0.001)
        let light = (brightest + 0.05) / (background + 0.05)
        let dark = (background + 0.05) / (darkest + 0.05)
        return TextCheck(
            backgroundLuminance: background,
            textLuminance: light >= dark ? brightest : darkest,
            isLight: light >= dark,
            contrast: max(light, dark)
        )
    }
}
