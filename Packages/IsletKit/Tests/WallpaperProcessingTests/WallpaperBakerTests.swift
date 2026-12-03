import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import WallpaperProcessing

/// End-to-end bakes of generated wallpapers.
///
/// Most fixtures are 640 x 400 px shown on a 1280 x 800 px screen, so one
/// image pixel is two screen pixels: the 60 px strip covers 30 image rows.
/// HEIC paints them to 64 (three bleed rows, then a 32 px line), JPEG to 32
/// (a 16 px line) and PNG paints just the 30. The 120 px fillets have a
/// 60 px radius, reaching below the painted rows.
@Suite("Wallpaper baker")
struct WallpaperBakerTests {
    static let parameters = BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: 60, filletRadius: 120)
    static let coveredRows = 30
    static let heicPaintedRows = 64
    static let filletRadius = 60

    @Test("A dynamic HEIC keeps frames, primary index and apple_desktop metadata", arguments: ["solar", "h24", "apr"])
    func dynamicHEIC(key: String) async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("dynamic.heic")
        let tags = try Fixture.appleDesktopTags(key)
        let frames = try (0..<4).map { try Fixture.frame(width: 640, height: 400, seed: $0) }
        try Fixture.write(frames, to: source, primaryIndex: 2, appleDesktop: tags)

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        #expect(!baked.wasCached)
        let original = try ImageFile(source)
        let output = try ImageFile(baked.url)
        #expect(output.type == "public.heic")
        #expect(output.frameCount == 4)
        #expect(output.primaryIndex == 2)
        #expect(output.appleDesktopTags(0) == tags)
        for index in 0..<4 {
            #expect(output.appleDesktopTags(index) == original.appleDesktopTags(index))
            let before = try original.image(index)
            let after = try output.image(index)
            #expect(after.width == before.width && after.height == before.height)
            #expect(after.bitsPerComponent == before.bitsPerComponent)
            #expect(after.colorSpace?.name == before.colorSpace?.name)

            let pixels = try Bitmap(after)
            #expect(pixels.maxChannel(rows: 0..<Self.coveredRows) == 0, "strip of frame \(index) is not #000000")
            // Re-encoding this texture alone changes it by 3.3/255 on average
            // (second-generation HEVC loss); the PNG test checks exactness.
            let below = Self.heicPaintedRows + Self.filletRadius + 8
            let difference = pixels.meanDifference(to: try Bitmap(before), rows: below..<400)
            #expect(difference < 4, "frame \(index) changed by \(difference) on average")
        }
    }

    @Test(
        "HEVC bleed stays out of the covered rows when the black ends near a block boundary",
        arguments: [
            (strip: 58, covered: 29, painted: 32),  // three bleed rows left before the block line
            (strip: 60, covered: 30, painted: 64),  // not enough left: the next block is painted too
        ])
    func bleedAtBlockBoundary(strip: Int, covered: Int, painted: Int) async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("static.heic")
        try Fixture.write([try Fixture.frame(width: 640, height: 400)], to: source)
        let parameters = BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: strip, filletRadius: 0)

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: parameters)

        let pixels = try ImageFile(baked.url).pixels(0)
        #expect(pixels.maxChannel(rows: 0..<covered) == 0)
        #expect(pixels.maxChannel(rows: painted..<painted + 1) > 100)
    }

    @Test("Over smooth content, HEVC's 32 px transforms do not bleed into the covered rows")
    func bleedOverSmoothContent() async throws {
        // A 6016 x 3384 wallpaper on the built-in display covers 135 rows.
        // At this size the encoder codes smooth content in 32 px transform
        // blocks. Black that ended on the 16 px line at row 144, inside the
        // block of rows 128 to 159, leaked 1 to 2/255 into rows 127 to 142.
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("smooth.heic")
        try Fixture.write([try Fixture.smoothFrame(width: 6016, height: 3384)], to: source)
        let parameters = BakeParameters(screenWidth: 3472, screenHeight: 2266, stripHeight: 90, filletRadius: 0)

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: parameters)

        let pixels = try ImageFile(baked.url).pixels(0)
        #expect(pixels.maxChannel(rows: 0..<135) == 0)
        #expect(pixels.maxChannel(rows: 160..<161) > 30)
    }

    @Test("A deep Display P3 HEIC keeps its color space and bit depth")
    func deepColor() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("deep.heic")
        let displayP3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let frame = try Fixture.frame(width: 640, height: 400, space: displayP3, bitsPerComponent: 16)
        try Fixture.write([frame], to: source)
        let original = try ImageFile(source)
        #expect(original.depth(0) == 10)  // ImageIO stores 16-bit frames as 10-bit HEVC

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        let output = try ImageFile(baked.url)
        #expect(output.depth(0) == 10)
        let after = try output.image(0)
        #expect(after.bitsPerComponent == (try original.image(0)).bitsPerComponent)
        #expect(after.colorSpace?.name == CGColorSpace.displayP3)
        #expect(try Bitmap(after).maxChannel(rows: 0..<Self.coveredRows) == 0)
    }

    @Test("A PNG stays lossless: only the strip and the fillets change")
    func pngUnchangedOutsideBlack() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("static.png")
        try Fixture.write([try Fixture.frame(width: 640, height: 400)], to: source, type: "public.png")

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        let output = try ImageFile(baked.url)
        #expect(output.type == "public.png")
        #expect(baked.url.pathExtension == "png")
        let before = try ImageFile(source).pixels(0)
        let after = try output.pixels(0)
        #expect(after.maxChannel(rows: 0..<Self.coveredRows) == 0)
        // Lossless, so no extra rows: the row below the strip is untouched.
        #expect(after.rgb(320, Self.coveredRows) == before.rgb(320, Self.coveredRows))
        // Fillets (rows 30 to 90, circles centered at (60, 90) and (580, 90)):
        // black in the screen corners below the strip, untouched inside the
        // quarter circles and below them.
        let top = Self.coveredRows
        let radius = Self.filletRadius
        #expect(after.rgb(1, 66) == [0, 0, 0])
        #expect(after.rgb(638, 66) == [0, 0, 0])
        #expect(after.rgb(50, 85) == before.rgb(50, 85))
        #expect(after.rgb(1, top + radius + 1) == before.rgb(1, top + radius + 1))
        // Every pixel outside the strip and the fillet squares is identical.
        var changed = 0
        for row in Self.coveredRows..<400 {
            for column in 0..<640 {
                let inFillet = row < top + radius + 1 && (column <= radius || column >= 640 - radius - 1)
                if !inFillet && after.rgb(column, row) != before.rgb(column, row) {
                    changed += 1
                }
            }
        }
        #expect(changed == 0)
    }

    @Test("A JPEG stays a JPEG with a black strip")
    func jpeg() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("static.jpg")
        try Fixture.write([try Fixture.frame(width: 640, height: 400)], to: source, type: "public.jpeg")

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        let output = try ImageFile(baked.url)
        #expect(output.type == "public.jpeg")
        #expect(baked.url.pathExtension == "jpg")
        let after = try output.pixels(0)
        // Black to the 16 px line at row 32, exactly #000000.
        #expect(after.maxChannel(rows: 0..<32) == 0)
        #expect(after.maxChannel(rows: 32..<33) > 100)
        let below = 32 + Self.filletRadius + 8
        #expect(after.meanDifference(to: try ImageFile(source).pixels(0), rows: below..<400) < 2)
    }

    @Test("An image wider than the screen gets its fillets at the visible edges")
    func widerImage() async throws {
        // 960 x 400 on 1280 x 800: scale 2, 160 image px hidden on each side.
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("wide.png")
        try Fixture.write([try Fixture.frame(width: 960, height: 400)], to: source, type: "public.png")

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        let before = try ImageFile(source).pixels(0)
        let after = try ImageFile(baked.url).pixels(0)
        #expect(after.maxChannel(rows: 0..<Self.coveredRows) == 0)
        #expect(after.rgb(161, 66) == [0, 0, 0])  // just inside the left screen edge
        #expect(after.rgb(798, 66) == [0, 0, 0])  // just inside the right screen edge
        #expect(after.rgb(158, 66) == before.rgb(158, 66))  // hidden part, untouched
        #expect(after.rgb(1, 66) == before.rgb(1, 66))
        #expect(after.rgb(958, 66) == before.rgb(958, 66))
    }

    @Test("An image taller than the screen gets black over its hidden top rows too")
    func tallerImage() async throws {
        // 640 x 600 on 1280 x 800: scale 2, 100 image rows hidden at the top,
        // so the strip covers rows 0..<130. The fillets reach row 190.
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("tall.png")
        try Fixture.write([try Fixture.frame(width: 640, height: 600)], to: source, type: "public.png")

        let baked = try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)

        let before = try ImageFile(source).pixels(0)
        let after = try ImageFile(baked.url).pixels(0)
        #expect(after.maxChannel(rows: 0..<130) == 0)
        #expect(after.rgb(320, 130) == before.rgb(320, 130))
        #expect(after.meanDifference(to: before, rows: 192..<600) == 0)
    }

    @Test("A second bake of the same file and parameters comes from the cache")
    func cacheHit() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("static.heic")
        try Fixture.write([try Fixture.frame(width: 640, height: 400)], to: source)
        let baker = WallpaperBaker(cacheDirectory: workspace.cache)

        let first = try await baker.bake(source, with: Self.parameters)
        let fileNumber = try Self.fileNumber(first.url)
        let second = try await baker.bake(source, with: Self.parameters)

        #expect(!first.wasCached)
        #expect(second.wasCached)
        #expect(second.url == first.url)
        #expect(try Self.fileNumber(second.url) == fileNumber)  // not rewritten
        #expect(workspace.cachedFiles().count == 1)
    }

    @Test("Other parameters or other content make a new cache entry")
    func cacheKey() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("static.heic")
        try Fixture.write([try Fixture.frame(width: 640, height: 400)], to: source)
        let baker = WallpaperBaker(cacheDirectory: workspace.cache)

        let original = try await baker.bake(source, with: Self.parameters)
        let margin = BakeParameters(
            screenWidth: 1280,
            screenHeight: 800,
            stripHeight: 60,
            filletRadius: 48,
            safetyMargin: 1
        )
        let otherParameters = try await baker.bake(source, with: margin)
        try Fixture.write([try Fixture.frame(width: 640, height: 400, seed: 1)], to: source)
        let otherContent = try await baker.bake(source, with: Self.parameters)

        #expect(!otherParameters.wasCached)
        #expect(!otherContent.wasCached)
        #expect(Set([original.url, otherParameters.url, otherContent.url]).count == 3)
        #expect(workspace.cachedFiles().count == 3)
    }

    @Test("A variant gives the same content and parameters a file of its own")
    func variant() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("static.png")
        try Fixture.write([try Fixture.frame(width: 64, height: 40)], to: source, type: "public.png")
        let baker = WallpaperBaker(cacheDirectory: workspace.cache)

        let plain = try await baker.bake(source, with: Self.parameters)
        let first = try await baker.bake(source, with: Self.parameters, variant: "a1")
        let second = try await baker.bake(source, with: Self.parameters, variant: "b2")
        let again = try await baker.bake(source, with: Self.parameters, variant: "a1")

        #expect(Set([plain.url, first.url, second.url]).count == 3)
        #expect(first.url.lastPathComponent.hasSuffix("-a1.png"))
        #expect(again == BakedWallpaper(url: first.url, wasCached: true))
        await #expect(throws: WallpaperProcessingError.self) {
            try await baker.bake(source, with: Self.parameters, variant: "../escape")
        }
        await #expect(throws: WallpaperProcessingError.self) {
            try await baker.bake(source, with: Self.parameters, variant: "")
        }
        #expect(workspace.cachedFiles().count == 3)
    }

    static func fileNumber(_ url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return try #require(attributes[.systemFileNumber] as? Int)
    }
}
