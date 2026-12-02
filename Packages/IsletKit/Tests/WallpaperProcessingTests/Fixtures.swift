import CoreGraphics
import Foundation
import ImageIO

/// A folder for one test's files, to ``remove()`` when the test ends.
struct Workspace {
    /// The folder.
    let url: URL

    /// A cache folder inside it that does not exist yet.
    var cache: URL { url.appendingPathComponent("cache", isDirectory: true) }

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("WallpaperProcessingTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// A file URL inside the folder.
    func file(_ name: String) -> URL { url.appendingPathComponent(name) }

    /// Deletes the folder and everything in it.
    func remove() {
        try? FileManager.default.removeItem(at: url)
    }

    /// The names of the files in the cache folder, or an empty list.
    func cachedFiles() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: cache.path)) ?? []
    }
}

/// Test images generated in code.
///
/// Frames are bright and textured, so codec bleed into black rows and
/// changes below the strip both show.
enum Fixture {
    static let appleDesktopNamespace = "http://ns.apple.com/namespace/1.0/"
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// Realistic `apple_desktop` values: base64 binary property lists like
    /// those in third-party dynamic wallpapers.
    static func appleDesktopTags(_ key: String) throws -> [String: String] {
        let appearance: [String: Int] = ["l": 0, "d": 2]
        let value: Any =
            switch key {
            case "solar":
                [
                    "si": [
                        ["a": -30.0, "z": 0.0, "i": 0], ["a": 0.0, "z": 90.0, "i": 1],
                        ["a": 60.0, "z": 180.0, "i": 2], ["a": 0.0, "z": 270.0, "i": 3],
                    ],
                    "ap": appearance,
                ]
            case "h24":
                [
                    "ti": [["t": 0.0, "i": 0], ["t": 0.25, "i": 1], ["t": 0.5, "i": 2], ["t": 0.75, "i": 3]],
                    "ap": appearance,
                ]
            default:
                ["l": 0, "d": 1]
            }
        let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
        return [key: data.base64EncodedString()]
    }

    /// A textured frame of the given size: a 4 px checker over gradients.
    ///
    /// `seed` changes the colors, so the frames of a dynamic fixture differ.
    static func frame(
        width: Int,
        height: Int,
        seed: Int = 0,
        space: CGColorSpace = srgb,
        bitsPerComponent: Int = 8
    ) throws -> CGImage {
        try render(width: width, height: height, space: space, bitsPerComponent: bitsPerComponent) { context in
            // Context y is up; row 0 of the image is at the top.
            for row in 0..<height {
                for column in stride(from: 0, to: width, by: 4) {
                    let checker = (column / 4 + row / 4).isMultiple(of: 2) ? 0.0 : 0.12
                    let red = 0.70 + 0.25 * Double((column + seed * 37) % 97) / 97 - checker
                    let green = 0.65 + 0.30 * Double((row * 3 + seed * 11) % 89) / 89
                    let blue = 0.95 - checker
                    context.setFillColor(CGColor(colorSpace: space, components: [red, green, blue, 1]) ?? .white)
                    context.fill(CGRect(x: column, y: height - row - 1, width: 4, height: 1))
                }
            }
        }
    }

    /// A smooth diagonal gradient with scattered solid ellipses.
    ///
    /// At large sizes HEVC codes the smooth parts in its largest (32 px)
    /// transform blocks, unlike the textured
    /// ``frame(width:height:seed:space:bitsPerComponent:)``.
    static func smoothFrame(width: Int, height: Int) throws -> CGImage {
        try render(width: width, height: height, space: srgb, bitsPerComponent: 8) { context in
            let colors = [
                CGColor(srgbRed: 0, green: 0.5, blue: 0.9, alpha: 1),
                CGColor(srgbRed: 0.1, green: 0, blue: 0.2, alpha: 1),
            ]
            guard let gradient = CGGradient(colorsSpace: srgb, colors: colors as CFArray, locations: [0, 1]) else {
                throw FixtureError("no gradient")
            }
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
            for shape in 0..<200 {
                let red = Double(shape % 7) / 7
                let green = Double(shape % 5) / 5
                let blue = Double(shape % 3) / 3
                context.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
                let origin = CGPoint(x: shape * 97 % width, y: shape * 53 % height)
                context.fillEllipse(in: CGRect(origin: origin, size: CGSize(width: 120, height: 80)))
            }
        }
    }

    private static func render(
        width: Int,
        height: Int,
        space: CGColorSpace,
        bitsPerComponent: Int,
        draw: (CGContext) throws -> Void
    ) throws -> CGImage {
        let info =
            bitsPerComponent > 8
            ? CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
            : CGImageAlphaInfo.noneSkipLast.rawValue
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: bitsPerComponent,
                bytesPerRow: 0,
                space: space,
                bitmapInfo: info
            )
        else {
            throw FixtureError("no fixture context")
        }
        try draw(context)
        guard let image = context.makeImage() else {
            throw FixtureError("no fixture image")
        }
        return image
    }

    /// Writes `frames` to `url` as one image file, at quality 0.9.
    ///
    /// - Parameters:
    ///   - frames: The frames, in order.
    ///   - url: The file to write.
    ///   - type: The ImageIO type identifier.
    ///   - primaryIndex: The frame to mark as primary.
    ///   - appleDesktop: `apple_desktop` tags to put on frame 0, as Apple
    ///     and third-party dynamic wallpapers do.
    ///   - orientation: An EXIF orientation to record for every frame.
    /// - Throws: ``FixtureError`` when ImageIO cannot write the file.
    static func write(
        _ frames: [CGImage],
        to url: URL,
        type: String = "public.heic",
        primaryIndex: Int = 0,
        appleDesktop: [String: String] = [:],
        orientation: CGImagePropertyOrientation? = nil
    ) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, frames.count, nil)
        else {
            throw FixtureError("no destination for \(type)")
        }
        for (index, frame) in frames.enumerated() {
            var options: [String: Any] = [kCGImageDestinationLossyCompressionQuality as String: 0.9]
            if index == primaryIndex {
                options[kCGImagePropertyPrimaryImage as String] = true
            }
            if let orientation {
                options[kCGImagePropertyOrientation as String] = orientation.rawValue
            }
            let metadata = index == 0 && !appleDesktop.isEmpty ? try makeMetadata(appleDesktop) : nil
            CGImageDestinationAddImageAndMetadata(destination, frame, metadata, options as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else {
            throw FixtureError("cannot write \(url.lastPathComponent)")
        }
    }

    private static func makeMetadata(_ tags: [String: String]) throws -> CGImageMetadata {
        let metadata = CGImageMetadataCreateMutable()
        guard
            CGImageMetadataRegisterNamespaceForPrefix(
                metadata,
                appleDesktopNamespace as CFString,
                "apple_desktop" as CFString,
                nil
            )
        else {
            throw FixtureError("cannot register the apple_desktop namespace")
        }
        for (key, value) in tags {
            guard CGImageMetadataSetValueWithPath(metadata, nil, "apple_desktop:\(key)" as CFString, value as CFString)
            else {
                throw FixtureError("cannot set apple_desktop:\(key)")
            }
        }
        return metadata
    }
}

/// An image file read back for checks.
struct ImageFile {
    let source: CGImageSource
    let type: String
    let frameCount: Int
    let primaryIndex: Int

    init(_ url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let type = CGImageSourceGetType(source) as String?
        else {
            throw FixtureError("cannot open \(url.lastPathComponent)")
        }
        self.source = source
        self.type = type
        frameCount = CGImageSourceGetCount(source)
        primaryIndex = CGImageSourceGetPrimaryImageIndex(source)
    }

    /// The decoded frame in stored orientation.
    func image(_ index: Int) throws -> CGImage {
        guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else {
            throw FixtureError("cannot decode frame \(index)")
        }
        return image
    }

    /// The frame's pixels in stored orientation.
    func pixels(_ index: Int) throws -> Bitmap {
        try Bitmap(image(index))
    }

    /// The frame's pixels turned upright by ImageIO, an oracle independent
    /// of the baker's own orientation math.
    func uprightPixels(_ index: Int) throws -> Bitmap {
        let stored = try image(index)
        let options: [String: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceCreateThumbnailWithTransform as String: true,
            kCGImageSourceThumbnailMaxPixelSize as String: max(stored.width, stored.height),
        ]
        guard let upright = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else {
            throw FixtureError("cannot turn frame \(index) upright")
        }
        return try Bitmap(upright)
    }

    /// The frame's EXIF orientation, 1 if none is recorded.
    func orientation(_ index: Int) -> UInt32 {
        (property(kCGImagePropertyOrientation, of: index) as? NSNumber)?.uint32Value ?? 1
    }

    /// The bits per sample stored in the file for the frame.
    func depth(_ index: Int) -> Int? {
        (property(kCGImagePropertyDepth, of: index) as? NSNumber)?.intValue
    }

    private func property(_ key: CFString, of index: Int) -> Any? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any]
        return properties?[key as String]
    }

    /// The frame's `apple_desktop` tags: name to value, found by namespace.
    func appleDesktopTags(_ index: Int) -> [String: String] {
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, index, nil),
            let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag]
        else {
            return [:]
        }
        var result: [String: String] = [:]
        for tag in tags where CGImageMetadataTagCopyNamespace(tag) as String? == Fixture.appleDesktopNamespace {
            if let name = CGImageMetadataTagCopyName(tag) as String?,
                let value = CGImageMetadataTagCopyValue(tag) as? String
            {
                result[name] = value
            }
        }
        return result
    }
}

/// The 8-bit RGBA pixels of an image, row 0 at the top.
///
/// They are drawn in the image's own RGB color space (sRGB for other
/// models), so black stays exactly 0.
struct Bitmap {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ image: CGImage) throws {
        width = image.width
        height = image.height
        let own = image.colorSpace
        let space = own?.model == .rgb && own?.supportsOutput == true ? own ?? Fixture.srgb : Fixture.srgb
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard
                let context = CGContext(
                    data: raw.baseAddress,
                    width: image.width,
                    height: image.height,
                    bitsPerComponent: 8,
                    bytesPerRow: image.width * 4,
                    space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                )
            else {
                return false
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else {
            throw FixtureError("cannot draw a \(image.bitsPerComponent) bpc image")
        }
        bytes = buffer
    }

    /// The red, green and blue values at a pixel.
    func rgb(_ column: Int, _ row: Int) -> [UInt8] {
        let start = (row * width + column) * 4
        return Array(bytes[start..<start + 3])
    }

    /// The largest color value in a block of pixels.
    func maxChannel(rows: Range<Int>) -> UInt8 {
        var result: UInt8 = 0
        for row in rows {
            for column in 0..<width {
                result = max(result, rgb(column, row).max() ?? 0)
            }
        }
        return result
    }

    /// The mean absolute color difference to `other` over whole rows.
    func meanDifference(to other: Bitmap, rows: Range<Int>) -> Double {
        var sum = 0
        for row in rows {
            for column in 0..<width {
                sum += zip(rgb(column, row), other.rgb(column, row)).map { abs(Int($0) - Int($1)) }.reduce(0, +)
            }
        }
        return Double(sum) / Double(max(1, rows.count * width * 3))
    }
}

/// A fixture could not be built or read.
struct FixtureError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
