import CoreGraphics
import DisplayGeometry
import Foundation
import ImageIO
import Settings
import Testing
import WallpaperProcessing

@testable import Coordinator

/// The overlay and the baked wallpaper paint the same black.
///
/// The overlay draws `DisplayGeometry.BlackoutShape`; baking draws
/// `WallpaperProcessing`'s own copy of the fillets. The two modules may not
/// share code (ADR 0003), so this compares pixels for the same screen and
/// preferences.
@Suite("Overlay and baked wallpaper agree")
struct GeometryAgreementTests {
    /// A 400 x 250 pt screen at 2x with a 20 pt housing and a 24 pt menu bar.
    static let screen = ScreenMetrics(
        id: DisplayID(rawValue: "small"),
        frame: CGRect(x: 0, y: 0, width: 400, height: 250),
        visibleFrame: CGRect(x: 0, y: 0, width: 400, height: 226),
        backingScaleFactor: 2,
        safeAreaTop: 20
    )

    @Test("The plan's overlay and bake parameters come from the same values")
    func plan() throws {
        let preferences = Preferences(isEnabled: true, cornerRadius: 28, safetyMargin: 2)
        let plan = DisplayPlan(snapshot: DisplaySnapshot(screens: [Self.screen]), preferences: preferences)

        guard case .active(let shape, let bake) = try #require(plan.targets.first).assignment else {
            Issue.record("Expected the screen to be active")
            return
        }
        #expect(shape.stripHeight == 25)
        #expect(shape.filletRadius == 28)
        #expect(
            bake
                == BakeParameters(
                    screenWidth: 800, screenHeight: 500, stripHeight: 48, filletRadius: 56, safetyMargin: 2))
    }

    @Test("A radius too large for the screen is clamped the same way in both")
    func clampedRadius() throws {
        var tiny = Self.screen
        tiny.frame = CGRect(x: 0, y: 0, width: 100, height: 60)
        tiny.visibleFrame = CGRect(x: 0, y: 0, width: 100, height: 36)
        let plan = DisplayPlan(
            snapshot: DisplaySnapshot(screens: [tiny]), preferences: Preferences(isEnabled: true, cornerRadius: 64))

        guard case .active(let shape, let bake) = try #require(plan.targets.first).assignment else {
            Issue.record("Expected the screen to be active")
            return
        }
        #expect(shape.filletRadius == 36)
        #expect(bake.filletRadius == 72)
    }

    @Test(
        "Baked black and overlay black cover the same pixels", arguments: [(28.0, 0), (28.0, 2), (12.0, 1), (0.0, 0)])
    func pixels(radius: Double, margin: Int) async throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "GeometryAgreementTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let preferences = Preferences(isEnabled: true, cornerRadius: radius, safetyMargin: margin)
        let plan = DisplayPlan(snapshot: DisplaySnapshot(screens: [Self.screen]), preferences: preferences)
        guard case .active(let shape, let bake) = try #require(plan.targets.first).assignment else {
            Issue.record("Expected the screen to be active")
            return
        }
        // A white image of exactly the screen's pixel size, so Fill Screen
        // maps image pixels one to one.
        let source = folder.appending(path: "white.png")
        try Raster.writeWhitePNG(width: bake.screenWidth, height: bake.screenHeight, to: source)

        let baked = try await WallpaperBaker(cacheDirectory: folder.appending(path: "baked"))
            .bake(source, with: bake, variant: "test")

        let bakedPixels = try Raster.gray(of: baked.url, width: bake.screenWidth, height: bake.screenHeight)
        let overlayPixels = try Raster.gray(of: shape, width: bake.screenWidth, height: bake.screenHeight)
        var black = (baked: 0, overlay: 0)
        var opposite = 0
        for (bakedValue, overlayValue) in zip(bakedPixels, overlayPixels) {
            black.baked += bakedValue < 128 ? 1 : 0
            black.overlay += overlayValue < 128 ? 1 : 0
            // Edge pixels may differ in anti-aliasing, never black against white.
            opposite += abs(Int(bakedValue) - Int(overlayValue)) > 200 ? 1 : 0
        }
        #expect(opposite == 0)
        #expect(abs(black.baked - black.overlay) <= bake.screenWidth / 100)
        #expect(black.baked >= bake.screenWidth * (bake.stripHeight + margin))
    }
}

/// Pixel helpers for the agreement test.
enum Raster {
    struct Failure: Error {}

    static let gray = CGColorSpaceCreateDeviceGray()

    static func writeWhitePNG(width: Int, height: Int, to url: URL) throws {
        let context = try grayContext(width: width, height: height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage(),
            let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
        else {
            throw Failure()
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw Failure()
        }
    }

    /// The image's pixels as 8-bit gray, top row first.
    static func gray(of url: URL, width: Int, height: Int) throws -> [UInt8] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw Failure()
        }
        return try render(width: width, height: height) { context in
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    /// The overlay shape drawn black on white over a screen of this pixel
    /// size, as `BlackoutShape.path` documents, top row first.
    static func gray(of shape: BlackoutShape, width: Int, height: Int) throws -> [UInt8] {
        try render(width: width, height: height) { context in
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let scale = shape.backingScaleFactor
            context.translateBy(x: 0, y: CGFloat(Double(height) - Double(shape.frame.height) * scale))
            context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            context.addPath(shape.path)
            context.setFillColor(gray: 0, alpha: 1)
            context.fillPath()
        }
    }

    private static func render(width: Int, height: Int, draw: (CGContext) -> Void) throws -> [UInt8] {
        let context = try grayContext(width: width, height: height)
        draw(context)
        guard let data = context.data else {
            throw Failure()
        }
        // Context rows run top to bottom in memory.
        let bytes = data.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * height)
        return (0..<height).flatMap { row in
            (0..<width).map { bytes[row * context.bytesPerRow + $0] }
        }
    }

    private static func grayContext(width: Int, height: Int) throws -> CGContext {
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: gray,
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        else {
            throw Failure()
        }
        return context
    }
}
