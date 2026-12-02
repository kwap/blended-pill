import CoreGraphics
import ImageIO

/// Paints the black strip and fillets into one decoded frame.
enum FrameCompositor {
    /// Returns a bitmap context that holds `image` with the black shapes of
    /// `parameters` painted on top.
    ///
    /// The context keeps the frame's stored pixel layout, color space and
    /// bit depth where Core Graphics can draw in them (see
    /// ``CanvasFormat/candidates(for:)``). The shapes are placed in upright
    /// coordinates, so a frame with an EXIF orientation gets the strip at
    /// the top as displayed.
    ///
    /// - Parameters:
    ///   - image: The decoded frame, in stored orientation.
    ///   - orientation: The frame's EXIF orientation.
    ///   - parameters: Validated bake parameters.
    ///   - format: The output format, which sets how far the black extends.
    /// - Returns: The painted context, or nil if no bitmap format fits.
    static func composite(
        _ image: CGImage,
        orientation: CGImagePropertyOrientation,
        parameters: BakeParameters,
        format: WallpaperFormat
    ) -> CGContext? {
        let storedWidth = image.width
        let storedHeight = image.height
        guard let (context, canvas) = makeContext(for: image) else {
            return nil
        }
        context.interpolationQuality = .none
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: storedWidth, height: storedHeight))
        context.setBlendMode(.normal)

        let upright = orientation.uprightSize(width: storedWidth, height: storedHeight)
        let layout = BlackoutLayout(
            width: upright.width,
            height: upright.height,
            parameters: parameters,
            format: format,
            gridStartsAtTop: orientation.storedGridStartsAtUprightTop
        )
        context.concatenate(orientation.uprightToContext(storedWidth: storedWidth, storedHeight: storedHeight))
        context.setFillColor(canvas.black)
        context.fill(CGRect(x: 0, y: 0, width: upright.width, height: layout.paintedRows))
        if let fillets = layout.fillets {
            context.addPath(fillets.path())
            context.fillPath()
        }
        return context
    }

    /// Creates a context in the first format of
    /// ``CanvasFormat/candidates(for:)`` that Core Graphics supports.
    private static func makeContext(for image: CGImage) -> (CGContext, CanvasFormat)? {
        for format in CanvasFormat.candidates(for: image) {
            if let context = CGContext(
                data: nil,
                width: image.width,
                height: image.height,
                bitsPerComponent: format.bitsPerComponent,
                bytesPerRow: 0,
                space: format.space,
                bitmapInfo: format.bitmapInfo
            ) {
                return (context, format)
            }
        }
        return nil
    }
}

/// A bitmap layout to composite one frame in.
struct CanvasFormat {
    /// The context's color space.
    let space: CGColorSpace

    /// Bits per color component: 8 or 16.
    let bitsPerComponent: Int

    /// Alpha, float and byte order flags for `CGContext`.
    let bitmapInfo: UInt32

    /// Opaque black in ``space``, with every color component at 0, so no
    /// color conversion can turn it into a near-black.
    var black: CGColor {
        let components = [CGFloat](repeating: 0, count: space.numberOfComponents) + [1]
        return CGColor(colorSpace: space, components: components) ?? CGColor(gray: 0, alpha: 1)
    }

    /// Formats to try for `image`, best first.
    ///
    /// First the frame's own RGB or gray color space at its own depth (16
    /// bits for deeper frames, half float for float frames) and with alpha
    /// only if the frame has alpha. Indexed frames use their base color
    /// space. Then sRGB at the same depth, then 8-bit sRGB, which Core
    /// Graphics always supports. CMYK frames, gray frames with alpha and
    /// color spaces that cannot be drawn into end up in sRGB.
    static func candidates(for image: CGImage) -> [CanvasFormat] {
        let deep = image.bitsPerComponent > 8
        let float = image.bitmapInfo.contains(.floatComponents)
        let alpha = image.hasAlpha
        var formats: [CanvasFormat] = []
        if let own = image.colorSpace.flatMap(drawableSpace) {
            switch own.model {
            case .rgb:
                formats += rgb(own, deep: deep, float: float, alpha: alpha)
            case .monochrome where !alpha:
                formats += gray(own, deep: deep)
            default:
                break
            }
        }
        let srgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        formats += rgb(srgb, deep: deep, float: false, alpha: alpha)
        return formats
    }

    /// The color space to draw a frame in, or nil if it cannot be a
    /// destination.
    private static func drawableSpace(_ space: CGColorSpace) -> CGColorSpace? {
        let candidate = space.model == .indexed ? space.baseColorSpace : space
        guard let candidate, candidate.supportsOutput else {
            return nil
        }
        return candidate
    }

    private static func rgb(_ space: CGColorSpace, deep: Bool, float: Bool, alpha: Bool) -> [CanvasFormat] {
        let alphaInfo = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        let little16 = CGBitmapInfo.byteOrder16Little.rawValue
        var formats: [CanvasFormat] = []
        if deep && float {
            let info = alphaInfo | little16 | CGBitmapInfo.floatComponents.rawValue
            formats.append(CanvasFormat(space: space, bitsPerComponent: 16, bitmapInfo: info))
        }
        if deep {
            formats.append(CanvasFormat(space: space, bitsPerComponent: 16, bitmapInfo: alphaInfo | little16))
        }
        formats.append(CanvasFormat(space: space, bitsPerComponent: 8, bitmapInfo: alphaInfo))
        return formats
    }

    private static func gray(_ space: CGColorSpace, deep: Bool) -> [CanvasFormat] {
        let none = CGImageAlphaInfo.none.rawValue
        var formats: [CanvasFormat] = []
        if deep {
            let info = none | CGBitmapInfo.byteOrder16Little.rawValue
            formats.append(CanvasFormat(space: space, bitsPerComponent: 16, bitmapInfo: info))
        }
        formats.append(CanvasFormat(space: space, bitsPerComponent: 8, bitmapInfo: none))
        return formats
    }
}

extension CGImage {
    /// Whether the image has an alpha channel.
    var hasAlpha: Bool {
        switch alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly:
            true
        default:
            false
        }
    }
}

extension CGImagePropertyOrientation {
    /// Whether turning the stored pixels upright swaps width and height.
    var swapsAxes: Bool {
        switch self {
        case .leftMirrored, .right, .rightMirrored, .left: true
        default: false
        }
    }

    /// Whether the stored pixel grid (row 0 or column 0) starts at the
    /// upright top edge, rather than at the upright bottom.
    var storedGridStartsAtUprightTop: Bool {
        switch self {
        case .up, .upMirrored, .leftMirrored, .right: true
        default: false
        }
    }

    /// The upright size of a frame stored with this orientation.
    func uprightSize(width: Int, height: Int) -> (width: Int, height: Int) {
        swapsAxes ? (height, width) : (width, height)
    }

    /// Maps upright image coordinates (origin top left, y down) to the
    /// coordinates of a bitmap context that holds the stored pixels (origin
    /// bottom left, y up).
    ///
    /// Derived from the EXIF definitions, where "row 0" and "column 0" are
    /// the stored ones. For example `.right` (6): row 0 is the upright right
    /// edge and column 0 the upright top edge, so the stored point is
    /// x = Y, y = height - X, which is context point (Y, X).
    func uprightToContext(storedWidth: Int, storedHeight: Int) -> CGAffineTransform {
        let width = CGFloat(storedWidth)
        let height = CGFloat(storedHeight)
        return switch self {
        case .up: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height)
        case .upMirrored: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: width, ty: height)
        case .down: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0)
        case .downMirrored: .identity
        case .leftMirrored: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: height)
        case .right: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        case .rightMirrored: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: width, ty: 0)
        case .left: CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: width, ty: height)
        }
    }
}
