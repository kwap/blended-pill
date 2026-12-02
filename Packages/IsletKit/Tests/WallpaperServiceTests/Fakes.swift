import DisplayGeometry
import Foundation

@testable import WallpaperService

let builtIn = DisplayID(rawValue: "built-in")
let external = DisplayID(rawValue: "external")

/// Fill: scaled proportionally, clipped to fill the screen.
let fill = WallpaperOptions(imageScaling: 3, allowClipping: true)
/// Fit: scaled proportionally, with a dark blue fill color around it.
let fit = WallpaperOptions(imageScaling: 3, allowClipping: false, fillColor: RGBColor(red: 0, green: 0, blue: 0.4))

/// A desktop with Spaces, standing in for `NSWorkspace`.
///
/// Each display has a list of Spaces and one current Space; reads and sets
/// act on the current Space only, like the real API. Nothing here touches
/// the real wallpaper.
@MainActor
final class FakeDesktop: DesktopImageProviding {
    struct Crash: Error {}
    struct Refusal: Error {}

    struct SetCall: Equatable {
        var url: URL
        var options: WallpaperOptions
        var display: DisplayID
    }

    private var spaces: [DisplayID: [DesktopImage]] = [:]
    private var currentSpace: [DisplayID: Int] = [:]
    private var attached: [DisplayID] = []
    /// Every set, in order.
    private(set) var sets: [SetCall] = []
    /// Runs before each set; throwing from it means the set did not happen.
    var beforeSet: (@MainActor (URL, DisplayID) throws -> Void)?

    /// Attaches a display with one Space per wallpaper; the first is current.
    func attach(_ display: DisplayID, spaces images: [DesktopImage]) {
        attached.append(display)
        spaces[display] = images
        currentSpace[display] = 0
    }

    /// Attaches a display with one Space.
    func attach(_ display: DisplayID, showing url: URL?, options: WallpaperOptions = fill) {
        attach(display, spaces: [DesktopImage(url: url, options: options)])
    }

    func unplug(_ display: DisplayID) {
        attached.removeAll { $0 == display }
    }

    func plugIn(_ display: DisplayID) {
        attached.append(display)
    }

    func switchSpace(of display: DisplayID, to index: Int) {
        currentSpace[display] = index
    }

    /// The user picks a wallpaper in System Settings for the current Space.
    func userChooses(_ url: URL, options: WallpaperOptions = fill, on display: DisplayID) {
        replaceCurrent(DesktopImage(url: url, options: options), on: display)
    }

    /// The current Space's wallpaper, whether or not the display is attached.
    func shown(on display: DisplayID) -> DesktopImage? {
        guard let space = currentSpace[display] else {
            return nil
        }
        return spaces[display]?[space]
    }

    func shown(on display: DisplayID, space: Int) -> DesktopImage? {
        spaces[display]?[space]
    }

    var connectedDisplays: [DisplayID] { attached }

    func desktopImage(for display: DisplayID) throws -> DesktopImage {
        guard attached.contains(display), let image = shown(on: display) else {
            throw WallpaperServiceError.displayNotConnected(display)
        }
        return image
    }

    func setDesktopImage(_ url: URL, options: WallpaperOptions, for display: DisplayID) throws {
        guard attached.contains(display) else {
            throw WallpaperServiceError.displayNotConnected(display)
        }
        try beforeSet?(url, display)
        sets.append(SetCall(url: url, options: options, display: display))
        replaceCurrent(DesktopImage(url: url, options: options), on: display)
    }

    private func replaceCurrent(_ image: DesktopImage, on display: DisplayID) {
        guard let space = currentSpace[display] else {
            return
        }
        spaces[display]?[space] = image
    }
}

/// Grants security-scoped access the way the coordinator will, and records it.
@MainActor
final class FakeFileAccess: FileAccessProviding {
    struct Request: Equatable {
        var url: URL
        var bookmark: Data?
    }

    struct Denied: Error {}

    private(set) var requests: [Request] = []
    /// The file access is held for right now, if any.
    private(set) var heldFor: URL?
    var denies = false

    func withAccess<Value>(to url: URL, bookmark: Data?, _ body: () throws -> Value) throws -> Value {
        requests.append(Request(url: url, bookmark: bookmark))
        if denies {
            throw Denied()
        }
        heldFor = url
        defer { heldFor = nil }
        return try body()
    }
}

/// A temporary folder with the user's pictures, the app's processed directory and its ledger.
///
/// It is removed when the test ends.
final class TestFolder: Sendable {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "WallpaperServiceTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: processedDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: support.path)
        try? FileManager.default.removeItem(at: root)
    }

    var support: URL { root.appending(path: "Application Support", directoryHint: .isDirectory) }
    var ledger: URL { support.appending(path: "wallpaper-ledger.json") }
    var processedDirectory: URL { support.appending(path: "Processed", directoryHint: .isDirectory) }
    var pictures: URL { root.appending(path: "Pictures", directoryHint: .isDirectory) }

    /// Creates a user picture with placeholder bytes.
    ///
    /// Only the path and the readability matter to the service.
    func picture(_ name: String) throws -> URL {
        try file(pictures.appending(path: name))
    }

    /// Creates a processed file in the app's processed directory.
    func processed(_ name: String) throws -> URL {
        try file(processedDirectory.appending(path: name))
    }

    private func file(_ url: URL) throws -> URL {
        try Data("not really an image".utf8).write(to: url)
        return url
    }
}
