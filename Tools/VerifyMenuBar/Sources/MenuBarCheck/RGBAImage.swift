import CoreGraphics
import Foundation
import ImageIO

/// An 8-bit RGB color, as stored in a capture.
public struct RGB: Hashable, Sendable, CustomStringConvertible {
    /// Pure black, #000000.
    public static let black = RGB(0, 0, 0)

    /// The red channel.
    public var red: UInt8
    /// The green channel.
    public var green: UInt8
    /// The blue channel.
    public var blue: UInt8

    /// Creates a color from its channels.
    ///
    /// - Parameters:
    ///   - red: The red channel.
    ///   - green: The green channel.
    ///   - blue: The blue channel.
    public init(_ red: UInt8, _ green: UInt8, _ blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// The largest channel value.
    public var maxChannel: UInt8 {
        max(red, green, blue)
    }

    /// The relative luminance from 0 to 1 (sRGB transfer, Rec. 709 weights).
    ///
    /// Captures are in the display's color space, so this is an
    /// approximation, close enough to tell light text from dark.
    public var luminance: Double {
        0.2126 * Self.linear[Int(red)] + 0.7152 * Self.linear[Int(green)] + 0.0722 * Self.linear[Int(blue)]
    }

    /// `rgb(r,g,b)`.
    public var description: String {
        "rgb(\(red),\(green),\(blue))"
    }

    /// The sRGB transfer function for each 8-bit value.
    private static let linear: [Double] = (0...255).map { value in
        let channel = Double(value) / 255
        return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
}

/// The pixels of an image as 8-bit RGB, row 0 at the top.
///
/// Values stay in the image's own RGB color space: a capture's #000000
/// reads as #000000, whatever the display profile.
public struct RGBAImage: Sendable {
    /// The width in pixels.
    public let width: Int
    /// The height in pixels.
    public let height: Int
    /// RGBA bytes, row by row from the top.
    private var bytes: [UInt8]

    /// Creates an image filled with one color.
    ///
    /// - Parameters:
    ///   - width: The width in pixels, at least 1.
    ///   - height: The height in pixels, at least 1.
    ///   - color: The fill color.
    public init(width: Int, height: Int, color: RGB) {
        self.width = max(1, width)
        self.height = max(1, height)
        bytes = [UInt8](repeating: 255, count: self.width * self.height * 4)
        for index in stride(from: 0, to: bytes.count, by: 4) {
            bytes[index] = color.red
            bytes[index + 1] = color.green
            bytes[index + 2] = color.blue
        }
    }

    /// Reads the first image of a file, such as a PNG from `screencapture`.
    ///
    /// - Parameter url: The image file.
    /// - Throws: ``ImageError`` when the file cannot be read or decoded.
    public init(contentsOf url: URL) throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw ImageError.unreadable(url.path)
        }
        try self.init(image: image)
    }

    /// Copies the pixels of an image.
    ///
    /// - Parameter image: The image. RGB images keep their color space;
    ///   others are converted to sRGB.
    /// - Throws: ``ImageError/noContext`` when no bitmap context can be made.
    public init(image: CGImage) throws {
        width = image.width
        height = image.height
        let own = image.colorSpace
        let space =
            own.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil }
            ?? CGColorSpace(name: CGColorSpace.sRGB)
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let space,
                let context = CGContext(
                    data: raw.baseAddress,
                    width: image.width,
                    height: image.height,
                    bitsPerComponent: 8,
                    bytesPerRow: image.width * 4,
                    space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            else {
                return false
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else {
            throw ImageError.noContext
        }
        bytes = buffer
    }

    /// The color at a pixel.
    ///
    /// - Parameters:
    ///   - column: The column from the left, `0..<width`.
    ///   - row: The row from the top, `0..<height`.
    public subscript(column: Int, row: Int) -> RGB {
        get {
            let index = (row * width + column) * 4
            return RGB(bytes[index], bytes[index + 1], bytes[index + 2])
        }
        set {
            let index = (row * width + column) * 4
            bytes[index] = newValue.red
            bytes[index + 1] = newValue.green
            bytes[index + 2] = newValue.blue
            bytes[index + 3] = 255
        }
    }

    /// An opaque sRGB `CGImage` of these pixels, for writing test images.
    ///
    /// - Throws: ``ImageError/noContext`` when the image cannot be made.
    public func cgImage() throws -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let provider = CGDataProvider(data: Data(bytes) as CFData),
            let image = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        else {
            throw ImageError.noContext
        }
        return image
    }
}

/// Why an image could not be read.
public enum ImageError: Error, Equatable, CustomStringConvertible {
    /// The file is missing or is not an image ImageIO can decode.
    case unreadable(String)
    /// CoreGraphics could not make a bitmap for the pixels.
    case noContext

    /// A message for the command line.
    public var description: String {
        switch self {
        case .unreadable(let path): "cannot read an image from \(path)"
        case .noContext: "cannot create a bitmap context"
        }
    }
}
