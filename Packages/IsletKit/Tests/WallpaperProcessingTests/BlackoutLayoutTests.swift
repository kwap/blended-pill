import Testing

@testable import WallpaperProcessing

/// Screen pixels map to image pixels as macOS "Fill Screen" shows the
/// image: scaled to cover the screen, centered, overflow cropped.
@Suite("Blackout layout")
struct BlackoutLayoutTests {
    /// The built-in display measured in the spike: 3472 x 2266 px (1736 x 1133 pt at 2x),
    /// a 45 pt (90 px) menu bar, 28 pt (56 px) fillets.
    static let builtIn = BakeParameters(screenWidth: 3472, screenHeight: 2266, stripHeight: 90, filletRadius: 56)

    static func layout(
        _ width: Int,
        _ height: Int,
        _ parameters: BakeParameters = builtIn,
        format: WallpaperFormat = .heic
    ) -> BlackoutLayout {
        BlackoutLayout(width: width, height: height, parameters: parameters, format: format, gridStartsAtTop: true)
    }

    @Test("An image of the screen's size maps one to one; HEIC black ends on a 32 px line")
    func sameSize() throws {
        let layout = Self.layout(3472, 2266)
        #expect(layout.coveredRows == 90)
        #expect(layout.paintedRows == 96)
        let fillets = try #require(layout.fillets)
        #expect(fillets == Fillets(top: 90, radius: 56, left: 0, right: 3472))
    }

    @Test("The safety margin moves the black edge and the fillets down")
    func safetyMargin() throws {
        let parameters = BakeParameters(
            screenWidth: 3472,
            screenHeight: 2266,
            stripHeight: 90,
            filletRadius: 56,
            safetyMargin: 2
        )
        let layout = Self.layout(3472, 2266, parameters)
        #expect(layout.coveredRows == 92)
        #expect(layout.paintedRows == 96)
        #expect(try #require(layout.fillets).top == 92)
    }

    @Test("A larger image with the same aspect scales every length")
    func largerImage() throws {
        let layout = Self.layout(6944, 4532)  // twice the screen size
        #expect(layout.coveredRows == 180)
        #expect(layout.paintedRows == 192)
        #expect(try #require(layout.fillets) == Fillets(top: 180, radius: 112, left: 0, right: 6944))
    }

    @Test("A smaller image is scaled up, so it needs fewer rows")
    func smallerImage() {
        let layout = Self.layout(1736, 1133)  // half the screen size
        #expect(layout.coveredRows == 45)
        #expect(layout.paintedRows == 64)
    }

    @Test(
        "Each format paints only the extra rows its coder needs",
        arguments: [
            (format: WallpaperFormat.png, painted: 45),  // lossless: exactly the covered rows
            (format: .jpeg, painted: 48),  // the next 16 px line
            (format: .heic, painted: 64),  // three bleed rows, then the next 32 px line
        ])
    func paintedRowsPerFormat(format: WallpaperFormat, painted: Int) {
        let layout = Self.layout(1736, 1133, format: format)
        #expect(layout.coveredRows == 45)
        #expect(layout.paintedRows == painted)
    }

    @Test("A wider image is cropped at the sides: the fillets sit at the visible edges")
    func widerImage() throws {
        // 3000 x 1000 on 1600 x 1000: scale 1, 700 px hidden on each side.
        let parameters = BakeParameters(screenWidth: 1600, screenHeight: 1000, stripHeight: 60, filletRadius: 40)
        let layout = Self.layout(3000, 1000, parameters)
        #expect(layout.coveredRows == 60)
        #expect(try #require(layout.fillets) == Fillets(top: 60, radius: 40, left: 700, right: 2300))
    }

    @Test("A taller image is cropped at the top: the strip covers the hidden rows too")
    func tallerImage() throws {
        // 1600 x 2000 on 1600 x 1000: scale 1, 500 px hidden at the top.
        let parameters = BakeParameters(screenWidth: 1600, screenHeight: 1000, stripHeight: 60, filletRadius: 40)
        let layout = Self.layout(1600, 2000, parameters)
        #expect(layout.coveredRows == 560)
        #expect(layout.paintedRows == 576)
        #expect(try #require(layout.fillets) == Fillets(top: 560, radius: 40, left: 0, right: 1600))
    }

    @Test("A portrait image on a landscape screen is scaled by width and cropped at the top")
    func portraitImage() throws {
        // 1000 x 2000 on 2000 x 1000: scale 2, the image shows rows 750..1250.
        let parameters = BakeParameters(screenWidth: 2000, screenHeight: 1000, stripHeight: 90, filletRadius: 0)
        let layout = Self.layout(1000, 2000, parameters)
        #expect(layout.coveredRows == 795)  // 750 + 90 / 2
        #expect(layout.paintedRows == 800)
        #expect(layout.fillets == nil)
    }

    @Test("A row that is only partly covered is painted; floating-point noise is not")
    func rounding() {
        #expect(BlackoutLayout.coveringRows(44.3) == 45)
        #expect(BlackoutLayout.coveringRows(45.0000001) == 45)
        #expect(BlackoutLayout.coveringRows(-0.5) == 0)
    }

    @Test(
        "The black ends on the format's block line, past the format's bleed rows",
        arguments: [
            (rows: 1, length: 400, format: WallpaperFormat.heic, fromTop: true, painted: 32),
            (rows: 90, length: 2266, format: .heic, fromTop: true, painted: 96),  // the built-in display
            (rows: 93, length: 2266, format: .heic, fromTop: true, painted: 96),
            (rows: 94, length: 2266, format: .heic, fromTop: true, painted: 128),  // bleed rows need a new block
            (rows: 390, length: 400, format: .heic, fromTop: true, painted: 400),  // never past the image
            // Grid starting at the upright bottom: 400 - 33 = 367 rows may
            // stay, rounded down to 352, so 48 rows are painted.
            (rows: 30, length: 400, format: .heic, fromTop: false, painted: 48),
            (rows: 30, length: 410, format: .heic, fromTop: false, painted: 58),
            (rows: 0, length: 400, format: .heic, fromTop: false, painted: 0),
            (rows: 30, length: 400, format: .jpeg, fromTop: true, painted: 32),  // no bleed rows
            (rows: 32, length: 400, format: .jpeg, fromTop: true, painted: 32),
            (rows: 30, length: 410, format: .jpeg, fromTop: false, painted: 42),  // 368 rows stay
            (rows: 30, length: 400, format: .png, fromTop: true, painted: 30),  // no alignment
            (rows: 30, length: 410, format: .png, fromTop: false, painted: 30),
        ])
    func alignment(rows: Int, length: Int, format: WallpaperFormat, fromTop: Bool, painted: Int) {
        let aligned = BlackoutLayout.alignedRows(
            covering: rows,
            length: length,
            format: format,
            gridStartsAtTop: fromTop
        )
        #expect(aligned == painted)
    }
}
