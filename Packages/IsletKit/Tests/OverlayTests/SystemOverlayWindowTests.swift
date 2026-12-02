import AppKit
import DisplayGeometry
import Testing

@testable import Overlay

@MainActor
@Suite("Live overlay window")
struct BlackoutWindowTests {
    @Test("A new window is set up as ADR 0001 decides and is not on screen yet")
    func configuration() throws {
        let window = BlackoutWindow()

        // Just above the wallpaper, below the desktop icons and app windows.
        #expect(window.level.rawValue == Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        #expect(window.level.rawValue < Int(CGWindowLevelForKey(.desktopIconWindow)))
        #expect(window.level < .normal)
        // On every Space, fixed in Mission Control, out of cycling and the Window menu.
        #expect(window.collectionBehavior == [.canJoinAllSpaces, .stationary, .ignoresCycle])
        #expect(window.isExcludedFromWindowsMenu)
        // Screenshots show the black bar as the user sees it.
        #expect(window.sharingType == .readOnly)
        // Click-through and never active.
        #expect(window.ignoresMouseEvents)
        #expect(!window.canBecomeKey)
        #expect(!window.canBecomeMain)
        #expect(!window.canHide)
        // Owned by the controller, not released by AppKit on close.
        #expect(!window.isReleasedWhenClosed)
        // Clear except where the layer paints.
        #expect(!window.isOpaque)
        #expect(window.backgroundColor == .clear)
        #expect(!window.hasShadow)
        #expect(window.animationBehavior == .none)
        #expect(window.styleMask == .borderless)
        #expect(!window.isVisible)
        let layer = try #require(window.contentView?.layer)
        #expect(layer is BlackoutLayer)
    }
}

@MainActor
@Suite("Blackout layer")
struct BlackoutLayerTests {
    /// A small 2x screen with the target Mac's 45 pt strip and 28 pt fillets.
    ///
    /// The layer is 200 x 73 pt: 400 x 146 px, strip in rows 0 to 89.
    let shape = BlackoutShape(
        screenFrame: CGRect(x: 0, y: 0, width: 200, height: 300),
        backingScaleFactor: 2,
        stripHeight: 45
    )

    @Test(
        "The strip and fillets are opaque #000000 and the rest stays clear, in every color space",
        arguments: RenderTarget.all)
    func pureBlackInEveryColorSpace(target: RenderTarget) throws {
        let layer = BlackoutLayer()
        layer.paint(shape)
        let pixels = try target.render(layer, size: shape.frame.size, scale: shape.backingScaleFactor)

        // Every pixel of the 90 strip rows, edge to edge.
        let notBlack = (0..<90).flatMap { row in
            (0..<pixels.width).filter { pixels[$0, row] != .opaqueBlack }.map { (column: $0, row: row) }
        }
        #expect(notBlack.isEmpty, "\(notBlack.count) strip pixels not black: \(notBlack.prefix(3))")
        // Fillets, in points from the bottom left of the layer: just below
        // the strip, halfway down, and low on the screen edge.
        for point in [CGPoint(x: 1, y: 27), CGPoint(x: 2, y: 14), CGPoint(x: 0.25, y: 8)] {
            #expect(pixels[point, in: shape] == .opaqueBlack, "left fillet at \(point)")
            let mirrored = CGPoint(x: 200 - point.x, y: point.y)
            #expect(pixels[mirrored, in: shape] == .opaqueBlack, "right fillet at \(mirrored)")
        }
        // Clear: below the strip, beside a fillet, and inside both arcs,
        // where a maximized window's rounded corner is.
        for point in [CGPoint(x: 100, y: 14), CGPoint(x: 29, y: 27), CGPoint(x: 20, y: 8), CGPoint(x: 180, y: 8)] {
            #expect(pixels[point, in: shape] == .clear, "clear at \(point)")
        }
    }

    @Test("A new shape replaces the old one at once, without an animation")
    func noImplicitAnimation() {
        let layer = BlackoutLayer()
        layer.paint(shape)
        #expect(layer.action(forKey: "path") == nil)
        #expect(layer.action(forKey: "bounds") == nil)
        #expect(layer.path == shape.path)
        #expect(layer.contentsScale == 2)
    }
}

/// A bitmap format the window server might composite the overlay into.
struct RenderTarget: Sendable, CustomTestStringConvertible {
    /// The color space name, for example `CGColorSpace.sRGB`.
    let spaceName: String
    let bitsPerComponent: Int
    let isFloat: Bool

    var testDescription: String { "\(spaceName), \(bitsPerComponent) bit\(isFloat ? " float" : "")" }

    static let all = [
        RenderTarget(spaceName: CGColorSpace.sRGB as String, bitsPerComponent: 8, isFloat: false),
        RenderTarget(spaceName: CGColorSpace.displayP3 as String, bitsPerComponent: 8, isFloat: false),
        RenderTarget(spaceName: CGColorSpace.displayP3 as String, bitsPerComponent: 16, isFloat: false),
        RenderTarget(spaceName: CGColorSpace.itur_2020 as String, bitsPerComponent: 16, isFloat: false),
        RenderTarget(spaceName: CGColorSpace.adobeRGB1998 as String, bitsPerComponent: 8, isFloat: false),
        RenderTarget(spaceName: CGColorSpace.extendedLinearSRGB as String, bitsPerComponent: 32, isFloat: true),
        RenderTarget(spaceName: CGColorSpace.extendedLinearDisplayP3 as String, bitsPerComponent: 32, isFloat: true),
    ]

    /// Renders the layer into a transparent RGBA bitmap of `size` points at `scale`.
    func render(_ layer: CALayer, size: CGSize, scale: Double) throws -> RGBAPixels {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        var bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        if bitsPerComponent == 16 {
            bitmapInfo |= CGImageByteOrderInfo.order16Little.rawValue
        }
        if isFloat {
            bitmapInfo |= CGImageByteOrderInfo.order32Little.rawValue | CGBitmapInfo.floatComponents.rawValue
        }
        let space = try #require(CGColorSpace(name: spaceName as CFString))
        let context = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: bitsPerComponent,
                bytesPerRow: 0,
                space: space,
                bitmapInfo: bitmapInfo
            ))
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        layer.render(in: context)
        let data = try #require(context.data)

        let bytesPerComponent = bitsPerComponent / 8
        let values = (0..<height).flatMap { row in
            (0..<(width * 4)).map { index in
                let offset = row * context.bytesPerRow + index * bytesPerComponent
                switch (bitsPerComponent, isFloat) {
                case (8, false): return Double(data.load(fromByteOffset: offset, as: UInt8.self)) / 255
                case (16, false): return Double(data.load(fromByteOffset: offset, as: UInt16.self)) / 65535
                default: return Double(data.load(fromByteOffset: offset, as: Float.self))
                }
            }
        }
        return RGBAPixels(width: width, height: height, scale: scale, values: values)
    }
}

/// One pixel's components, normalized to 0...1 (float formats may exceed 1).
struct RGBA: Equatable, CustomStringConvertible {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    static let opaqueBlack = RGBA(red: 0, green: 0, blue: 0, alpha: 1)
    static let clear = RGBA(red: 0, green: 0, blue: 0, alpha: 0)

    var description: String { "(\(red), \(green), \(blue), \(alpha))" }
}

/// An RGBA image, indexed by column and row from the top left, as in a screenshot.
struct RGBAPixels {
    let width: Int
    let height: Int
    let scale: Double
    let values: [Double]

    subscript(column: Int, row: Int) -> RGBA {
        let start = (row * width + column) * 4
        return RGBA(red: values[start], green: values[start + 1], blue: values[start + 2], alpha: values[start + 3])
    }

    /// The pixel under a point in the shape's local coordinates (bottom left, y up).
    subscript(point: CGPoint, in shape: BlackoutShape) -> RGBA {
        let column = min(Int(point.x * scale), width - 1)
        let row = min(Int((shape.frame.height - point.y) * scale), height - 1)
        return self[column, row]
    }
}
