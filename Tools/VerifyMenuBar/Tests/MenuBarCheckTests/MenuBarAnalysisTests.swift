import CoreGraphics
import Foundation
import MenuBarCheck
import Testing

/// Writes the capture as a PNG, reads it back and checks it, as the tool does.
private func analyze(
    _ capture: SyntheticCapture,
    layout: CaptureLayout = SyntheticCapture.layout
) throws -> MenuBarAnalysis {
    let directory = try TemporaryDirectory()
    defer { directory.remove() }
    let image = try RGBAImage(contentsOf: capture.write(in: directory.url))
    return try MenuBarAnalysis(image: image, layout: layout)
}

@Suite("Menu bar analysis")
struct MenuBarAnalysisTests {
    @Test func blackBarWithLightTextPasses() throws {
        let analysis = try analyze(.blackBar)

        #expect(analysis.passed)
        #expect(analysis.strip.passed)
        #expect(analysis.strip.blackShare > 0.9)
        #expect(analysis.strip.edgeRows == [0..<8, 82..<90])
        #expect(analysis.strip.edgeOffenders == 0)
        #expect(analysis.corners.map(\.side) == [.left, .right])
        #expect(analysis.text.isLight)
        #expect(analysis.text.contrast == 21)
        #expect(analysis.reportLines.allSatisfy { $0.contains(" PASS ") })
    }

    /// A bright wallpaper under the overlay: the system lightens the black to
    /// gray and draws dark text (spike capture 224318-q2-bright-static-overlay).
    @Test func grayBarWithDarkTextFailsEveryCheck() throws {
        var capture = SyntheticCapture()
        capture.paintStrip(RGB(115, 115, 115))
        capture.paintFillets(RGB(115, 115, 115))
        capture.paintMenuTitles(RGB(20, 20, 20))

        let analysis = try analyze(capture)

        #expect(!analysis.passed)
        #expect(!analysis.strip.passed)
        #expect(analysis.strip.mostCommon == RGB(115, 115, 115))
        #expect(analysis.strip.firstOffender == PixelSample(column: 0, row: 0, color: RGB(115, 115, 115)))
        #expect(analysis.corners.allSatisfy { !$0.passed && $0.inner.darkShare == 0 })
        #expect(!analysis.text.isLight)
        #expect(!analysis.text.passed)
        #expect(analysis.reportLines[0].contains("most common rgb(115,115,115)"))
        #expect(analysis.reportLines[2].contains("dark text"))
    }

    /// A strip as tall as the camera housing (40 pt) leaves a band of
    /// wallpaper under the 45 pt menu bar (spike capture q5-black-40pt).
    @Test func stripShorterThanMenuBarFailsOnItsBottomRows() throws {
        var capture = SyntheticCapture()
        capture.paintStrip(.black, points: 40)
        capture.paintFillets(.black)
        capture.paintMenuTitles(RGB(255, 255, 255))

        let analysis = try analyze(capture)

        #expect(analysis.strip.blackShare > Limits.minimumBlackShare)
        #expect(!analysis.strip.passed)
        #expect(analysis.strip.firstOffender == PixelSample(column: 0, row: 82, color: SyntheticCapture.wallpaper))
        #expect(analysis.text.passed)
        #expect(analysis.reportLines[0].contains("first rgb(40,90,160) at x 0, y 82"))
    }

    /// Lossy coding can leave 1/255 in a baked strip; the strip must be exact.
    @Test func nearlyBlackStripFails() throws {
        var capture = SyntheticCapture.blackBar
        capture.paintStrip(RGB(1, 1, 1))
        capture.paintMenuTitles(RGB(255, 255, 255))

        let analysis = try analyze(capture)

        #expect(!analysis.strip.passed)
        #expect(analysis.strip.mostCommon == RGB(1, 1, 1))
        #expect(analysis.corners.allSatisfy { $0.passed })
    }

    /// Content up to ``Limits/islandMargin`` past the housing is not checked.
    ///
    /// An expanded island reaches past the housing, into the strip's bottom
    /// rows (a gray outline 39 pt past each side in the spike's captures).
    @Test func contentNearTheIslandIsIgnored() throws {
        var expanded = SyntheticCapture.blackBar
        expanded.fill(columns: 302..<498, rows: 60..<84, RGB(42, 42, 42))
        var beyond = SyntheticCapture.blackBar
        beyond.fill(columns: 250..<260, rows: 82..<84, RGB(42, 42, 42))

        let expandedAnalysis = try analyze(expanded)
        let beyondAnalysis = try analyze(beyond)

        #expect(expandedAnalysis.passed)
        #expect(beyondAnalysis.strip.firstOffender == PixelSample(column: 250, row: 82, color: RGB(42, 42, 42)))
    }

    // MARK: - Corners

    /// With nothing over it, the inner area and the rest of the fillet are
    /// dark, and the report says so.
    @Test func bareFilledCornerIsDarkAsAWhole() throws {
        let analysis = try analyze(.blackBar)

        #expect(analysis.corners.allSatisfy { $0.passed && $0.rest.darkShare == 1 && $0.rest.pixels > 300 })
        #expect(analysis.corners.allSatisfy { $0.innerRadius == Limits.innerCornerRadius && $0.inner.pixels > 100 })
        #expect(
            analysis.reportLines[1]
                == "corners  PASS  left: inner 15 pt 100.0 % dark, rest of the fillet 100.0 % dark; "
                + "right: inner 15 pt 100.0 % dark, rest of the fillet 100.0 % dark "
                + "(28 pt fillets, dark: channels <= 24, min 99 %)"
        )
    }

    /// Under a maximized window only the inner area must be dark.
    ///
    /// The window covers most of the fillet with its own rounded corner,
    /// about 16.6 pt on macOS 27.2.1, and the fill shows only in the
    /// triangle beside the screen corner.
    @Test func filledCornerUnderARoundedWindowPassesOnTheInnerArea() throws {
        var capture = SyntheticCapture.blackBar
        capture.paintWindow(RGB(236, 236, 236), cornerRadius: 16.6)

        let analysis = try analyze(capture)

        #expect(analysis.passed)
        #expect(analysis.corners.allSatisfy { $0.passed && $0.inner.darkShare == 1 && !$0.rest.isDark })
        #expect(
            analysis.reportLines[1]
                == "corners  PASS  left: inner 15 pt 100.0 % dark, rest of the fillet 13.8 % dark, "
                + "not checked (a window's corner may cover it); right: inner 15 pt 100.0 % dark, "
                + "rest of the fillet 13.8 % dark, not checked (a window's corner may cover it) "
                + "(28 pt fillets, dark: channels <= 24, min 99 %)"
        )
    }

    /// Wallpaper, or the gray the overlay turns over a bright wallpaper,
    /// in the triangle between the screen corner and a window's rounded
    /// corner fails, even under a dark window.
    @Test(arguments: [SyntheticCapture.wallpaper, RGB(61, 61, 61)])
    func lightTriangleBesideAWindowFails(triangle: RGB) throws {
        var capture = SyntheticCapture.blackBar
        capture.paintFillets(triangle)
        capture.paintWindow(RGB(12, 14, 18), cornerRadius: 16.6)

        let analysis = try analyze(capture)

        #expect(!analysis.passed)
        #expect(analysis.corners.allSatisfy { !$0.passed && $0.inner.darkShare == 0 })
        #expect(analysis.reportLines[1].hasPrefix("corners  FAIL  left: inner 15 pt 0.0 % dark, brightest \(triangle)"))
    }

    /// A window whose corner is smaller than the inner area reaches into it,
    /// so a light one fails the check although the fill is there.
    @Test func windowWithASmallerCornerFails() throws {
        var capture = SyntheticCapture.blackBar
        capture.paintWindow(RGB(236, 236, 236), cornerRadius: 12)

        let analysis = try analyze(capture)

        #expect(analysis.corners.allSatisfy { !$0.passed && $0.inner.brightest?.color == RGB(236, 236, 236) })
        #expect(
            analysis.reportLines[1].hasSuffix(
                "; a desktop icon, or a window with a smaller corner, in the screen corner also fails this"
            )
        )
    }

    /// Without a window, a fill smaller than the fillet radius passes while
    /// it covers the inner area.
    ///
    /// The report says the rest was not checked. At 2x that is a fill from
    /// about 13.7 pt, since the check leaves out the pixels within one
    /// pixel of the inner arc.
    @Test func fillSmallerThanTheRadiusPassesWhileItCoversTheInnerArea() throws {
        var capture = SyntheticCapture()
        capture.paintStrip(.black)
        capture.paintMenuTitles(RGB(255, 255, 255))
        var smaller = capture
        smaller.paintFillets(.black, points: 20)
        var tooSmall = capture
        tooSmall.paintFillets(.black, points: 13)

        let smallerAnalysis = try analyze(smaller)
        let tooSmallAnalysis = try analyze(tooSmall)

        #expect(smallerAnalysis.passed)
        #expect(
            smallerAnalysis.reportLines[1]
                == "corners  PASS  left: inner 15 pt 100.0 % dark, rest of the fillet 42.5 % dark, "
                + "not checked (a window's corner may cover it); right: inner 15 pt 100.0 % dark, "
                + "rest of the fillet 42.5 % dark, not checked (a window's corner may cover it) "
                + "(28 pt fillets, dark: channels <= 24, min 99 %)"
        )
        #expect(tooSmallAnalysis.corners.allSatisfy { !$0.passed })
    }

    /// A fillet radius at or below the inner radius is checked whole, and
    /// the report calls it that.
    @Test(arguments: [10.0, 15.0])
    func filletNoLargerThanTheInnerAreaIsCheckedWhole(radius: Double) throws {
        var layout = SyntheticCapture.layout
        layout.filletRadius = radius
        var missing = SyntheticCapture()
        missing.paintStrip(.black)
        missing.paintMenuTitles(RGB(255, 255, 255))

        let filled = try analyze(.blackBar, layout: layout)
        let unfilled = try analyze(missing, layout: layout)

        #expect(filled.corners.allSatisfy { $0.passed && $0.innerRadius == radius && $0.rest.pixels == 0 })
        #expect(
            filled.reportLines[1]
                == "corners  PASS  left: whole fillet 100.0 % dark; right: whole fillet 100.0 % dark "
                + "(\(Int(radius)) pt fillets, dark: channels <= 24, min 99 %)"
        )
        #expect(
            unfilled.reportLines[1].hasPrefix(
                "corners  FAIL  left: whole fillet 0.0 % dark, brightest rgb(40,90,160) at x 0, y 90; "
                    + "right: whole fillet 0.0 % dark"
            )
        )
    }

    @Test func missingFilletFailsOnlyThatCorner() throws {
        var capture = SyntheticCapture()
        capture.paintStrip(.black)
        capture.paintFillets(.black, sides: [.left])
        capture.paintMenuTitles(RGB(255, 255, 255))

        let analysis = try analyze(capture)

        #expect(analysis.strip.passed)
        #expect(analysis.corners[0].passed)
        #expect(!analysis.corners[1].passed)
        #expect(!analysis.passed)
        #expect(
            analysis.reportLines[1].contains(
                "right: inner 15 pt 0.0 % dark, brightest rgb(40,90,160) at x 799, y 90 (28 pt fillets"
            )
        )
    }

    /// The fillets' anti-aliased arc is not checked: a fillet drawn one pixel
    /// short of the exact shape still passes.
    @Test func filletArcEdgeIsNotChecked() throws {
        var capture = SyntheticCapture.blackBar
        capture.fill(columns: 0..<56, rows: 90..<146, SyntheticCapture.wallpaper)
        // Black only where the pixel center is at least 1 px outside the arc.
        for row in 90..<146 {
            for column in 0..<56 {
                let across = Double(column) + 0.5
                let down = Double(row - 90) + 0.5
                if hypot(56 - across, 56 - down) >= 57 {
                    capture.image[column, row] = .black
                }
            }
        }

        #expect(try analyze(capture).corners[0].passed)
    }

    @Test func blackBarWithoutTextFails() throws {
        var capture = SyntheticCapture()
        capture.paintStrip(.black)
        capture.paintFillets(.black)

        let analysis = try analyze(capture)

        #expect(analysis.strip.passed)
        #expect(!analysis.text.passed)
        #expect(analysis.reportLines[2].contains("no visible menu text"))
    }

    @Test func dimTextFailsOnContrast() throws {
        var capture = SyntheticCapture.blackBar
        capture.paintMenuTitles(RGB(40, 40, 40))

        let analysis = try analyze(capture)

        #expect(analysis.text.isLight)
        #expect(analysis.text.contrast < Limits.minimumContrast)
        #expect(!analysis.passed)
    }

    @Test func captureTooShortForTheFilletsIsAnError() throws {
        var capture = SyntheticCapture.blackBar
        capture.image = RGBAImage(width: SyntheticCapture.width, height: 100, color: .black)

        #expect(throws: AnalysisError.tooShort(needed: 146, actual: 100, forCorners: true)) {
            try analyze(capture)
        }
    }

    @Test func zeroRadiusSkipsTheCorners() throws {
        var capture = SyntheticCapture()
        capture.paintStrip(.black)
        capture.paintMenuTitles(RGB(255, 255, 255))
        var layout = SyntheticCapture.layout
        layout.filletRadius = 0

        let analysis = try analyze(capture, layout: layout)

        #expect(analysis.corners.isEmpty)
        #expect(analysis.passed)
        #expect(analysis.reportLines[1].contains("SKIP"))
    }

    @Test func invalidLayoutIsAnError() {
        let image = RGBAImage(width: 10, height: 10, color: .black)
        let layout = CaptureLayout(scale: 0, menuBarHeight: 45, island: nil, filletRadius: 0)

        #expect(throws: AnalysisError.invalidLayout("scale must be positive")) {
            try MenuBarAnalysis(image: image, layout: layout)
        }
    }

    /// Reading keeps the values of the image's own color space.
    ///
    /// Captures come in the display's color space. Converting them would
    /// shift #000000 and the text values.
    @Test func readsPixelsInTheImageColorSpace() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let url = directory.url.appendingPathComponent("p3.png")
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let provider = try #require(CGDataProvider(data: Data([10, 200, 30, 255, 0, 0, 0, 255]) as CFData))
        let displayP3Image = try #require(
            CGImage(
                width: 2,
                height: 1,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: 8,
                space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
        try RGBAImage.write(displayP3Image, to: url)

        let image = try RGBAImage(contentsOf: url)

        #expect(image[0, 0] == RGB(10, 200, 30))
        #expect(image[1, 0] == .black)
    }

    @Test func unreadableFileIsAnError() {
        #expect(throws: ImageError.unreadable("/nonexistent/capture.png")) {
            try RGBAImage(contentsOf: URL(fileURLWithPath: "/nonexistent/capture.png"))
        }
    }
}
