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
// 1024 px canvas. A wallpaper gradient, a black menu bar across the top
// with the concave corner fills the app draws below it, and the camera
// housing as a black pill in that bar, outlined faintly so it shows.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The canvas the drawing is made on; every size is scaled from it.
let canvas: CGFloat = 1024
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyRadius: CGFloat = 185.4
let barHeight: CGFloat = 200
let filletRadius: CGFloat = 56

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Draws the icon in canvas coordinates (origin bottom left).
func drawIcon(in context: CGContext) {
    let bodyPath = CGPath(
        roundedRect: body, cornerWidth: bodyRadius, cornerHeight: bodyRadius, transform: nil)

    // Shadow under the rounded square, as macOS icons have.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, alpha: 0.3))
    context.addPath(bodyPath)
    context.setFillColor(color(0x000000))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(bodyPath)
    context.clip()

    // The wallpaper: bright just below the bar, so the black stands out.
    let gradient = CGGradient(
        colorsSpace: sRGB,
        colors: [color(0xFFB86C), color(0xF2637E), color(0x5A3FD1)] as CFArray,
        locations: [0, 0.45, 1]
    )!
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: body.maxY - barHeight),
        end: CGPoint(x: 0, y: body.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // The black menu bar, and the concave corner fills below it.
    let barBottom = body.maxY - barHeight
    context.setFillColor(color(0x000000))
    context.fill(CGRect(x: body.minX, y: barBottom, width: body.width, height: barHeight))
    // Each is a square at the bar's lower corner minus a quarter circle
    // centered at the square's inner lower corner.
    for (squareX, centerX) in [(body.minX, body.minX + filletRadius), (body.maxX - filletRadius, body.maxX - filletRadius)]
    {
        let square = CGRect(x: squareX, y: barBottom - filletRadius, width: filletRadius, height: filletRadius)
        let circle = CGRect(
            x: centerX - filletRadius, y: barBottom - 2 * filletRadius,
            width: 2 * filletRadius, height: 2 * filletRadius)
        context.saveGState()
        context.clip(to: square)
        context.addRect(square)
        context.addEllipse(in: circle)
        context.fillPath(using: .evenOdd)
        context.restoreGState()
    }

    // Menu titles on the left, status items and the clock on the right.
    let barMid = barBottom + barHeight / 2
    context.setFillColor(color(0xFFFFFF, alpha: 0.9))
    for (x, width) in [(CGFloat(168), CGFloat(72)), (262, 86), (794, 70)] {
        let title = CGRect(x: x, y: barMid - 11, width: width, height: 22)
        context.addPath(CGPath(roundedRect: title, cornerWidth: 11, cornerHeight: 11, transform: nil))
        context.fillPath()
    }
    for x in [CGFloat(716), 760] {
        context.fillEllipse(in: CGRect(x: x - 12, y: barMid - 12, width: 24, height: 24))
    }

    // The camera housing: a black pill that blends into the bar, with a
    // faint rim and the camera lens.
    let pill = CGRect(x: 512 - 130, y: barMid - 38, width: 260, height: 76)
    let pillPath = CGPath(roundedRect: pill, cornerWidth: 38, cornerHeight: 38, transform: nil)
    context.addPath(pillPath)
    context.setFillColor(color(0x000000))
    context.fillPath()
    context.addPath(pillPath)
    context.setStrokeColor(color(0x4A4A50))
    context.setLineWidth(3)
    context.strokePath()
    let lens = CGPoint(x: pill.maxX - 38, y: barMid)
    context.setFillColor(color(0x1B2236))
    context.fillEllipse(in: CGRect(x: lens.x - 15, y: lens.y - 15, width: 30, height: 30))
    context.setFillColor(color(0x4B5D8A))
    context.fillEllipse(in: CGRect(x: lens.x - 2, y: lens.y + 2, width: 8, height: 8))

    context.restoreGState()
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
    context.scaleBy(x: CGFloat(pixels) / canvas, y: CGFloat(pixels) / canvas)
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
