import CoreGraphics
import ImageIO
import Testing

@testable import WallpaperProcessing

/// Bakes of wallpapers with an EXIF orientation: the black goes to the top
/// as displayed, while block alignment follows the stored pixel grid.
///
/// Fixtures are shown on the 1280 x 800 px screen of ``WallpaperBakerTests``.
@Suite("EXIF orientation")
struct OrientationTests {
    static let parameters = WallpaperBakerTests.parameters

    @Test("The strip lands at the displayed top for every EXIF orientation", arguments: 1...8)
    func orientation(_ rawOrientation: UInt32) async throws {
        let orientation = try #require(CGImagePropertyOrientation(rawValue: rawOrientation))
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("oriented.png")
        try Fixture.write(
            [try Fixture.frame(width: 320, height: 200)],
            to: source,
            type: "public.png",
            orientation: orientation
        )
        #expect(try ImageFile(source).orientation(0) == rawOrientation)  // the fixture really is oriented

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        let output = try ImageFile(baked.url)
        #expect(output.orientation(0) == rawOrientation)
        let before = try ImageFile(source).uprightPixels(0)
        let after = try output.uprightPixels(0)
        // Upright 320 x 200 on 1280 x 800 is scale 4: 15 rows. Upright
        // 200 x 320 is scale 6.4 with 97.5 rows hidden: 107 rows.
        let covered = rawOrientation >= 5 ? 107 : 15
        #expect(after.maxChannel(rows: 0..<covered) == 0)
        let middle = after.width / 2
        #expect(after.rgb(middle, covered) == before.rgb(middle, covered))  // PNG paints no extra rows
        let bottom = (after.height - 20)..<after.height
        #expect(after.meanDifference(to: before, rows: bottom) == 0)
    }

    @Test("A JPEG's black ends on a 16 px line of the stored grid for every EXIF orientation", arguments: 1...8)
    func jpegStoredGrid(_ rawOrientation: UInt32) async throws {
        let orientation = try #require(CGImagePropertyOrientation(rawValue: rawOrientation))
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("oriented.jpg")
        // 328 and 200 px are not multiples of 16, so a grid counted from the
        // wrong edge would show.
        try Fixture.write(
            [try Fixture.frame(width: 328, height: 200)],
            to: source,
            type: "public.jpeg",
            orientation: orientation
        )

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        let output = try ImageFile(baked.url)
        let upright = try output.uprightPixels(0)
        // Upright 328 x 200 on 1280 x 800 is scale 4: 15 rows. Upright
        // 200 x 328 is scale 6.4 with 101.5 rows hidden: 111 rows.
        let covered = rawOrientation >= 5 ? 111 : 15
        #expect(upright.maxChannel(rows: 0..<covered) == 0)

        // In stored pixels, the black run starts or ends on a 16 px line.
        let stored = try output.pixels(0)
        let swaps = rawOrientation >= 5
        let length = swaps ? stored.width : stored.height
        let isBlack = (0..<length).map { position in
            let pixel = swaps ? stored.rgb(position, stored.height / 2) : stored.rgb(stored.width / 2, position)
            return pixel == [0, 0, 0]
        }
        let blackAtStart = isBlack[0]
        let boundary = try #require(blackAtStart ? isBlack.firstIndex(of: false) : isBlack.firstIndex(of: true))
        #expect(boundary.isMultiple(of: 16), "black boundary at stored position \(boundary)")
        #expect(blackAtStart == orientation.storedGridStartsAtUprightTop)
    }
}
