import CoreGraphics
import Foundation
import ImageIO
import MenuBarCheck
import UniformTypeIdentifiers

/// Builds a capture of the top of a small 400 pt wide display at 2x: a
/// 45 pt menu bar, an island from 190 to 210 pt and 28 pt corner fillets,
/// as `verify-menubar` captures it (83 pt tall).
struct SyntheticCapture {
    static let layout = CaptureLayout(scale: 2, menuBarHeight: 45, island: 190...210, filletRadius: 28)
    static let bounds = CGRect(x: 0, y: 0, width: 400, height: 260)
    static let width = 800
    static let height = 166
    static let wallpaper = RGB(40, 90, 160)

    var image = RGBAImage(width: width, height: height, color: wallpaper)

    /// A capture of the wanted result: black strip and fillets, white menu
    /// titles, an orange status item, a black island.
    static var blackBar: SyntheticCapture {
        var capture = SyntheticCapture()
        capture.paintStrip(.black)
        capture.paintFillets(.black)
        capture.paintMenuTitles(RGB(255, 255, 255))
        capture.paintStatusItem(RGB(255, 149, 0))
        return capture
    }

    /// Fills a rectangle of pixels.
    mutating func fill(columns: Range<Int>, rows: Range<Int>, _ color: RGB) {
        for row in rows {
            for column in columns {
                image[column, row] = color
            }
        }
    }

    /// Paints the top `points` of the display, island included.
    mutating func paintStrip(_ color: RGB, points: Double = 45) {
        fill(columns: 0..<Self.width, rows: 0..<Int(points * 2), color)
    }

    /// Paints the concave fillets below a 45 pt strip: every pixel whose
    /// center lies outside the quarter circle, as the overlay draws them.
    mutating func paintFillets(_ color: RGB, sides: [Side] = [.left, .right]) {
        let radius = 56.0
        for row in 90..<146 {
            for offset in 0..<56 {
                let across = Double(offset) + 0.5
                let down = Double(row - 90) + 0.5
                guard hypot(radius - across, radius - down) > radius else {
                    continue
                }
                for side in sides {
                    image[side == .left ? offset : Self.width - 1 - offset, row] = color
                }
            }
        }
    }

    /// Paints glyph-like stripes for "File Edit View" left of the island,
    /// in the middle of the strip.
    mutating func paintMenuTitles(_ color: RGB) {
        for column in stride(from: 20, to: 160, by: 3) {
            fill(columns: column..<(column + 2), rows: 36..<54, color)
        }
    }

    /// Paints a solid status item right of the island.
    mutating func paintStatusItem(_ color: RGB) {
        fill(columns: 600..<640, rows: 26..<64, color)
    }

    /// Writes the capture as a PNG and returns its URL.
    @discardableResult
    func write(in directory: URL, name: String = "capture.png") throws -> URL {
        let url = directory.appendingPathComponent(name)
        try image.writePNG(to: url)
        return url
    }
}

extension RGBAImage {
    /// Writes the pixels as an sRGB PNG.
    func writePNG(to url: URL) throws {
        try Self.write(cgImage(), to: url)
    }

    /// Writes any image as a PNG.
    static func write(_ image: CGImage, to url: URL) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else {
            throw ImageError.unreadable(url.path)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageError.unreadable(url.path)
        }
    }
}

/// A temporary directory, removed by ``remove()``.
struct TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("verify-menubar-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
