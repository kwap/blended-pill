#!/usr/bin/env swift
// Draws the app icon and writes the asset catalog's icon set,
// App/Assets.xcassets/AppIcon.appiconset: ten PNGs (16 to 512 pt at 1x
// and 2x) and Contents.json.
//
// Usage, from the repository root:
//
//     Tools/make-app-icon.swift
//
// The PNGs are committed, so a build never runs this script. Run it again
// after changing the drawing, and commit the result together with the
// change.
//
// The drawing follows the macOS icon grid: a rounded square of 824 px on a
// 1024 px canvas. The top of a screen with the app on: a black menu bar
// with the camera housing hidden in it, given away only by a faint tint,
// and below it the wallpaper with the rounded corners the app draws under
// the bar. The wallpaper is the website demo's, in Tokyo Night colours: a
// sky from blue to magenta over two dark ridges. A hairline edge keeps the
// black top visible on dark backgrounds. The website's icon (index.html,
// hero and favicon) is the same drawing in SVG; change both together.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The canvas the drawing is made on; every size is scaled from it.
let canvas: CGFloat = 1024
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyRadius: CGFloat = 185
/// The bottom of the menu bar, from the top of the canvas.
let barBottom: CGFloat = 430
/// The radius of the rounded corners below the bar.
let cornerRadius: CGFloat = 96
/// The middle of the bar, where the camera housing sits.
let barMiddle: CGFloat = 272

/// Tokyo Night ("night") colours.
enum Night {
    static let blue: UInt32 = 0x7AA2F7
    static let blue0: UInt32 = 0x3D59A1
    static let blue7: UInt32 = 0x394B70
    static let magenta: UInt32 = 0xBB9AF7
    static let red: UInt32 = 0xF7768E
    static let bgHighlight: UInt32 = 0x292E42
    static let fg: UInt32 = 0xC0CAF5
}

/// The ridges, simplified from the website demo's: each a line of points
/// across the picture, filled down to the bottom.
let backRidge: [CGPoint] = [
    CGPoint(x: 100, y: 759.4), CGPoint(x: 257.9, y: 657.3), CGPoint(x: 628.6, y: 782.5), CGPoint(x: 924, y: 677),
]
let frontRidge: [CGPoint] = [
    CGPoint(x: 100, y: 838.5), CGPoint(x: 367.7, y: 802.2), CGPoint(x: 683.5, y: 864.8), CGPoint(x: 924, y: 833.5),
]

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Draws the icon in canvas coordinates. The context must have its origin at
/// the top left (y grows down), as `writeIcon` sets it up.
func drawIcon(in context: CGContext) {
    context.addPath(CGPath(roundedRect: body, cornerWidth: bodyRadius, cornerHeight: bodyRadius, transform: nil))
    context.clip()

    // The wallpaper below the bar: the sky, light just under the bar, so the
    // black stands out, then the ridges, darker towards the bottom.
    let sky = CGGradient(
        colorsSpace: sRGB,
        colors: [color(Night.blue), color(Night.magenta), color(Night.red)] as CFArray,
        locations: [0, 0.5, 1]
    )!
    context.drawLinearGradient(sky, start: CGPoint(x: 0, y: barBottom), end: CGPoint(x: 0, y: body.maxY), options: [])
    for (ridge, fill) in [(backRidge, Night.blue0), (frontRidge, Night.bgHighlight)] {
        context.addLines(between: ridge + [CGPoint(x: body.maxX, y: body.maxY), CGPoint(x: body.minX, y: body.maxY)])
        context.closePath()
        context.setFillColor(color(fill))
        context.fillPath()
    }

    // The black menu bar, and the rounded corners below it: at each side a
    // fill from the bar's bottom edge to a quarter circle that curves into it.
    context.setFillColor(color(0x000000))
    context.fill(CGRect(x: body.minX, y: body.minY, width: body.width, height: barBottom - body.minY))
    let handle = cornerRadius * (1 - 0.5523)
    for (edge, inward) in [(body.minX, CGFloat(1)), (body.maxX, CGFloat(-1))] {
        context.move(to: CGPoint(x: edge, y: barBottom - 3))
        context.addLine(to: CGPoint(x: edge + inward * cornerRadius, y: barBottom - 3))
        context.addLine(to: CGPoint(x: edge + inward * cornerRadius, y: barBottom))
        context.addCurve(
            to: CGPoint(x: edge, y: barBottom + cornerRadius),
            control1: CGPoint(x: edge + inward * handle, y: barBottom),
            control2: CGPoint(x: edge, y: barBottom + handle))
        context.closePath()
        context.fillPath()
    }

    // The camera housing, hidden in the black: only a faint blue tint around
    // it and on its rim gives it away. Then the camera lens.
    let pill = CGRect(x: 512 - 164, y: barMiddle - 84, width: 328, height: 168)
    let island = CGPath(roundedRect: pill, cornerWidth: 84, cornerHeight: 84, transform: nil)
    for (width, alpha) in [(CGFloat(60), CGFloat(0.04)), (40, 0.05), (24, 0.08), (12, 0.12)] {
        context.addPath(island)
        context.setStrokeColor(color(Night.blue, alpha: alpha))
        context.setLineWidth(width)
        context.strokePath()
    }
    context.addPath(island)
    context.setFillColor(color(0x000000))
    context.fillPath()
    context.addPath(island)
    context.setStrokeColor(color(Night.blue, alpha: 0.34))
    context.setLineWidth(4)
    context.strokePath()
    context.setFillColor(color(Night.blue7, alpha: 0.5))
    context.fillEllipse(in: CGRect(x: pill.maxX - 108, y: barMiddle - 24, width: 48, height: 48))
    context.setFillColor(color(Night.blue0))
    context.fillEllipse(in: CGRect(x: pill.maxX - 84, y: barMiddle - 15, width: 13, height: 13))

    // A hairline keeps the black top visible on dark backgrounds.
    context.addPath(
        CGPath(
            roundedRect: body.insetBy(dx: 2, dy: 2), cornerWidth: bodyRadius - 2, cornerHeight: bodyRadius - 2,
            transform: nil))
    context.setStrokeColor(color(Night.fg, alpha: 0.18))
    context.setLineWidth(4)
    context.strokePath()
}

/// Renders the icon at a pixel size and writes it as a PNG.
func writeIcon(pixels: Int, to url: URL) throws {
    guard
        let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else {
        throw IconError.context(pixels)
    }
    context.interpolationQuality = .high
    // Top-left origin, so the drawing's numbers read like the SVG's.
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: CGFloat(pixels) / canvas, y: -CGFloat(pixels) / canvas)
    drawIcon(in: context)
    guard let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else {
        throw IconError.write(url)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw IconError.write(url)
    }
}

enum IconError: Error {
    case context(Int)
    case write(URL)
}

let iconSet = URL(filePath: FileManager.default.currentDirectoryPath)
    .appending(path: "App/Assets.xcassets/AppIcon.appiconset", directoryHint: .isDirectory)
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@\(scale)x.png"
        try writeIcon(pixels: points * scale, to: iconSet.appending(path: name))
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try (json + Data("\n".utf8)).write(to: iconSet.appending(path: "Contents.json"))
let catalog = iconSet.deletingLastPathComponent().appending(path: "Contents.json")
try (Data(#"{"info":{"author":"xcode","version":1}}"#.utf8) + Data("\n".utf8)).write(to: catalog)
print("make-app-icon: wrote \(images.count) images to \(iconSet.path)")
