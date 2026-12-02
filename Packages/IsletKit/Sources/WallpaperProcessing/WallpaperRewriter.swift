import CoreGraphics
import Foundation
import ImageIO

/// A source wallpaper opened with ImageIO, checked to be a supported format.
struct SourceWallpaper {
    /// The ImageIO source, which does not cache decoded frames.
    let source: CGImageSource

    /// The file format, which the output keeps.
    let format: WallpaperFormat

    /// The number of frames: 1 for a static image.
    let frameCount: Int

    /// The index of the primary frame, which a viewer shows by default.
    let primaryIndex: Int

    /// Opens the image at `url`.
    ///
    /// - Throws: ``WallpaperProcessingError/notAnImage(_:)`` when ImageIO
    ///   does not recognize the data, and
    ///   ``WallpaperProcessingError/unsupportedFormat(_:)`` for other image
    ///   formats and animated PNGs.
    init(url: URL) throws(WallpaperProcessingError) {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
            let type = CGImageSourceGetType(source) as String?
        else {
            throw .notAnImage(url)
        }
        guard let format = WallpaperFormat(typeIdentifier: type) else {
            throw .unsupportedFormat(type)
        }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else {
            throw .notAnImage(url)
        }
        guard count == 1 || format.allowsMultipleFrames else {
            throw .unsupportedFormat("\(type) with \(count) frames")
        }
        self.source = source
        self.format = format
        frameCount = count
        primaryIndex = CGImageSourceGetPrimaryImageIndex(source)
    }
}

/// Writes a baked copy of a source wallpaper, one frame at a time.
enum WallpaperRewriter {
    /// Bakes every frame of `wallpaper` and writes the result to `output`.
    ///
    /// Each frame keeps its metadata (EXIF, TIFF, IPTC and XMP, including
    /// `apple_desktop`) and orientation, and the file keeps its frame count
    /// and primary index. Auxiliary images such as HDR gain maps and depth
    /// maps are not copied.
    ///
    /// ImageIO encodes all frames when the file is finalized and holds every
    /// image it was given until then. To bound memory, each composited frame
    /// is spooled to a raw file in `spoolDirectory` and handed over as an
    /// image backed by that file, so the encoder reads pixels from disk.
    ///
    /// - Parameters:
    ///   - wallpaper: The opened source.
    ///   - parameters: Validated bake parameters.
    ///   - output: Where to write the result. Its folder must exist.
    ///   - spoolDirectory: A scratch folder for one raw file per frame, on
    ///     a volume with room for the decoded frames.
    /// - Throws: ``WallpaperProcessingError`` or `CancellationError`.
    static func write(
        _ wallpaper: SourceWallpaper,
        parameters: BakeParameters,
        to output: URL,
        spoolDirectory: URL
    ) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(
                output as CFURL,
                wallpaper.format.typeIdentifier as CFString,
                wallpaper.frameCount,
                nil
            )
        else {
            throw WallpaperProcessingError.writeFailed("cannot create a \(wallpaper.format.fileExtension) file")
        }
        for index in 0..<wallpaper.frameCount {
            try Task.checkCancellation()
            try autoreleasepool {
                try addFrame(index, of: wallpaper, parameters: parameters, to: destination, spool: spoolDirectory)
            }
        }
        try Task.checkCancellation()
        guard CGImageDestinationFinalize(destination) else {
            throw WallpaperProcessingError.writeFailed("encoding the \(wallpaper.format.fileExtension) file failed")
        }
    }

    private static func addFrame(
        _ index: Int,
        of wallpaper: SourceWallpaper,
        parameters: BakeParameters,
        to destination: CGImageDestination,
        spool spoolDirectory: URL
    ) throws(WallpaperProcessingError) {
        let source = wallpaper.source
        let decodeOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let lazy = CGImageSourceCreateImageAtIndex(source, index, decodeOptions),
            let image = decoded(lazy)
        else {
            throw .frameNotDecodable(index: index)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] ?? [:]
        let orientationValue = (properties[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value
        let orientation = orientationValue.flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up
        guard
            let context = FrameCompositor.composite(
                image,
                orientation: orientation,
                parameters: parameters,
                format: wallpaper.format
            )
        else {
            throw .frameNotDecodable(index: index)
        }
        let spooled = try spool(context, to: spoolDirectory.appendingPathComponent("frame-\(index).raw"))

        var options: [String: Any] = [:]
        if let orientationValue {
            options[kCGImagePropertyOrientation as String] = orientationValue
        }
        if wallpaper.format.isLossy {
            options[kCGImageDestinationLossyCompressionQuality as String] = BakeConstants.compressionQuality
        }
        if wallpaper.format.allowsMultipleFrames && index == wallpaper.primaryIndex {
            options[kCGImagePropertyPrimaryImage as String] = true
        }
        let metadata = CGImageSourceCopyMetadataAtIndex(source, index, nil)
        CGImageDestinationAddImageAndMetadata(destination, spooled, metadata, options as CFDictionary)
    }

    /// Decodes a lazily decoded frame into memory, or returns nil if it
    /// cannot be decoded.
    ///
    /// For a truncated or damaged file, ImageIO still returns an image, and
    /// that image silently draws nothing, which would bake an all-black
    /// wallpaper. Only its pixel data is missing, so this asks for the data
    /// up front. Drawing the decoded copy afterwards costs no second decode.
    private static func decoded(_ image: CGImage) -> CGImage? {
        guard let pixels = image.dataProvider?.data,
            CFDataGetLength(pixels) >= image.bytesPerRow * image.height,
            let provider = CGDataProvider(data: pixels),
            let space = image.colorSpace
        else {
            return nil
        }
        return CGImage(
            width: image.width,
            height: image.height,
            bitsPerComponent: image.bitsPerComponent,
            bitsPerPixel: image.bitsPerPixel,
            bytesPerRow: image.bytesPerRow,
            space: space,
            bitmapInfo: image.bitmapInfo,
            provider: provider,
            decode: image.decode,
            shouldInterpolate: false,
            intent: image.renderingIntent
        )
    }

    /// Writes the context's pixels to `url` and returns an image with the
    /// same pixel format that reads them back from that file.
    private static func spool(_ context: CGContext, to url: URL) throws(WallpaperProcessingError) -> CGImage {
        guard let pixels = context.data, let space = context.colorSpace else {
            throw .writeFailed("the composited frame has no pixel buffer")
        }
        let bytes = Data(bytesNoCopy: pixels, count: context.bytesPerRow * context.height, deallocator: .none)
        do {
            try bytes.write(to: url)
        } catch {
            throw .writeFailed("cannot write a temporary frame file: \(error.localizedDescription)")
        }
        guard let provider = CGDataProvider(url: url as CFURL),
            let image = CGImage(
                width: context.width,
                height: context.height,
                bitsPerComponent: context.bitsPerComponent,
                bitsPerPixel: context.bitsPerPixel,
                bytesPerRow: context.bytesPerRow,
                space: space,
                bitmapInfo: context.bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        else {
            throw .writeFailed("cannot read back a temporary frame file")
        }
        return image
    }
}
