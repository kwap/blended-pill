import AppKit
import DisplayGeometry
import Foundation
import Testing

@testable import WallpaperService

@MainActor
func makeChanger(
    _ desktop: FakeDesktop,
    _ folder: TestFolder,
    access: FakeFileAccess = FakeFileAccess()
) -> WallpaperChanger {
    WallpaperChanger(
        desktop: desktop,
        ledgerURL: folder.ledger,
        processedDirectory: folder.processedDirectory,
        fileAccess: access
    )
}

/// Only a plain image file the app can read counts as replaceable; every
/// wallpaper the public API cannot set back exactly is something else.
@MainActor
@Suite("Wallpaper classification")
struct WallpaperKindTests {
    let folder: TestFolder

    init() throws {
        folder = try TestFolder()
    }

    func current(_ url: URL?, bookmark: Data? = nil, access: FakeFileAccess = FakeFileAccess()) throws
        -> CurrentWallpaper
    {
        let desktop = FakeDesktop()
        desktop.attach(builtIn, showing: url, options: fit)
        return try makeChanger(desktop, folder, access: access).currentWallpaper(on: builtIn, bookmark: bookmark)
    }

    @Test(
        "Choices that are not files are placeholders",
        arguments: [
            nil,
            URL(string: "https://example.com/wallpaper.jpg"),
            URL(filePath: "/System/Library/CoreServices/DefaultDesktop.heic"),
            URL(filePath: "/System/Library/Wallpapers/.default/DefaultAerial.heic"),
        ])
    func placeholders(url: URL?) throws {
        let wallpaper = try current(url)
        #expect(wallpaper.kind == .placeholder)
        #expect(wallpaper.original == nil)
    }

    @Test(
        "Apple's own wallpapers are system assets",
        arguments: [
            "/Users/someone/Library/Application Support/com.apple.mobileAssetDesktop/Catalina.heic",
            "/System/Library/Desktop Pictures/Sonoma.heic",
            "/Library/Desktop Pictures/Tahoe.madesktop",
        ])
    func systemAssets(path: String) throws {
        #expect(try current(URL(filePath: path)).kind == .systemAsset)
    }

    @Test(
        "Movies are videos, including Apple's aerials",
        arguments: [
            "/Users/someone/Movies/Beach.mov",
            "/Library/Application Support/com.apple.idleassetsd/Customer/4KSDR240FPS/A1B2.mov",
        ])
    func videos(path: String) throws {
        #expect(try current(URL(filePath: path)).kind == .video)
    }

    @Test("A readable image file is replaceable, and is its own original")
    func readableImage() throws {
        let dunes = try folder.picture("Dunes.heic")
        let bookmark = Data("bookmark".utf8)

        let wallpaper = try current(dunes, bookmark: bookmark)

        #expect(wallpaper.kind == .image)
        #expect(wallpaper.original == OriginalWallpaper(url: dunes, options: fit, bookmark: bookmark))
    }

    @Test("Readability is checked with access to the file and its bookmark")
    func readabilityUsesAccess() throws {
        let dunes = try folder.picture("Dunes.heic")
        let bookmark = Data("bookmark".utf8)
        let access = FakeFileAccess()

        _ = try current(dunes, bookmark: bookmark, access: access)

        #expect(access.requests == [FakeFileAccess.Request(url: dunes, bookmark: bookmark)])
    }

    @Test("A missing file, or one the app gets no access to, is unreadable")
    func unreadable() throws {
        #expect(try current(folder.pictures.appending(path: "Gone.jpg")).kind == .unreadable)

        let denied = FakeFileAccess()
        denied.denies = true
        #expect(try current(try folder.picture("Locked.jpg"), access: denied).kind == .unreadable)
    }

    @Test("Files that are not images, and folders, are unsupported")
    func unsupported() throws {
        #expect(try current(try folder.picture("Poster.pdf")).kind == .unsupported)
        #expect(try current(folder.pictures).kind == .unsupported)
    }

    @Test("A file in the processed directory is the app's own, with or without a ledger entry")
    func processed() throws {
        let dunes = try folder.picture("Dunes.heic")
        let baked = try folder.processed("Dunes-black.heic")
        let leftover = try folder.processed("Unknown-black.heic")
        let desktop = FakeDesktop()
        desktop.attach(builtIn, showing: dunes, options: fit)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)

        let recorded = try changer.currentWallpaper(on: builtIn)
        desktop.userChooses(leftover, on: builtIn)
        let unrecorded = try changer.currentWallpaper(on: builtIn)

        #expect(recorded.kind == .processed)
        #expect(recorded.original == OriginalWallpaper(url: dunes, options: fit))
        #expect(unrecorded.kind == .processed)
        #expect(unrecorded.original == nil)
    }

    @Test("A display that is not attached is reported")
    func notAttached() throws {
        let changer = makeChanger(FakeDesktop(), folder)
        #expect(throws: WallpaperServiceError.displayNotConnected(external)) {
            try changer.currentWallpaper(on: external)
        }
    }
}

/// Path checks decide what counts as the app's own output, so prefixes,
/// `..` and symlinked spellings must not fool them.
@Suite("File paths")
struct FilePathTests {
    let processed = URL(filePath: "/Users/someone/Library/Containers/app/Data/Processed", directoryHint: .isDirectory)

    @Test(
        "Files below the folder are inside it, at any depth",
        arguments: ["Processed/a.heic", "Processed/sub/a.heic", "Processed/./a.heic", "Processed/sub/../a.heic"])
    func inside(relative: String) {
        let file = URL(filePath: "/Users/someone/Library/Containers/app/Data/\(relative)")
        #expect(file.isInside(processed))
        #expect(file.isInside(URL(filePath: processed.path)))
    }

    @Test(
        "The folder itself, siblings with the same prefix, and paths that climb out are not inside",
        arguments: ["Processed", "Processed/", "Processed-old/a.heic", "Processedx", "Processed/../Pictures/a.heic"])
    func outside(relative: String) {
        let file = URL(filePath: "/Users/someone/Library/Containers/app/Data/\(relative)")
        #expect(!file.isInside(processed))
    }

    @Test("A path spelled through a symlinked folder is the same file and inside")
    func symlinkedSpelling() throws {
        let folder = try TestFolder()
        let file = try folder.processed("Dunes-black.heic")
        let other = try Self.otherSpelling(of: file)

        #expect(other.isSameFile(as: file))
        #expect(FilePaths(other).isSameFile(as: FilePaths(file)))
        #expect(other.isInside(folder.processedDirectory))
        #expect(file.isInside(URL(filePath: other.deletingLastPathComponent().path)))
    }

    @MainActor
    @Test("A ledger entry is found when the display spells its processed file through a symlink")
    func entryThroughSymlink() throws {
        let folder = try TestFolder()
        let dunes = try folder.picture("Dunes.heic")
        let baked = try folder.processed("Dunes-black.heic")
        let desktop = FakeDesktop()
        desktop.attach(builtIn, showing: dunes, options: fill)
        let changer = makeChanger(desktop, folder)
        try changer.apply(baked, to: builtIn)

        desktop.userChooses(try Self.otherSpelling(of: baked), options: fill, on: builtIn)

        #expect(try changer.currentWallpaper(on: builtIn).original?.url == dunes)
        #expect(try changer.restore(builtIn) == .restored(OriginalWallpaper(url: dunes, options: fill)))
    }

    /// The same existing file, spelled with or without `/private`: `/var`
    /// is a symlink to `/private/var`, where the temporary folder lives.
    static func otherSpelling(of file: URL) throws -> URL {
        let path = file.resolvingSymlinksInPath().path
        let other = URL(filePath: path.hasPrefix("/private/") ? String(path.dropFirst(8)) : "/private\(path)")
        try #require(FileManager.default.fileExists(atPath: other.path))
        return other
    }
}

/// The `NSWorkspace` options dictionary survives the trip through the ledger.
@Suite("Desktop image options")
struct WallpaperOptionsTests {
    @Test("Every documented key converts both ways")
    func roundTrip() throws {
        let dictionary: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSNumber(value: NSImageScaling.scaleProportionallyUpOrDown.rawValue),
            .allowClipping: NSNumber(value: false),
            .fillColor: NSColor(calibratedRed: 0.1, green: 0.2, blue: 0.3, alpha: 1),
        ]

        let options = WallpaperOptions(dictionary)
        let back = options.dictionary
        let fillColor = try #require(back[.fillColor] as? NSColor)

        let expected = RGBColor(red: 0.1, green: 0.2, blue: 0.3)
        #expect(options == WallpaperOptions(imageScaling: 3, allowClipping: false, fillColor: expected))
        #expect((back[.imageScaling] as? NSNumber)?.uintValue == 3)
        #expect((back[.allowClipping] as? NSNumber)?.boolValue == false)
        #expect([fillColor.redComponent, fillColor.greenComponent, fillColor.blueComponent] == [0.1, 0.2, 0.3])
    }

    @Test("Absent keys stay absent")
    func absentKeys() {
        let options = WallpaperOptions([:])
        #expect(options == WallpaperOptions())
        #expect(options.dictionary.isEmpty)
    }
}
