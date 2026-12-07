import DisplayGeometry
import Foundation
import Settings
import WallpaperService

@testable import Coordinator

/// A temporary folder with the user's pictures and the app's Application
/// Support folder.
///
/// It is removed when the test ends.
final class TestFolder: Sendable {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "CoordinatorTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    var support: URL { root.appending(path: "Application Support", directoryHint: .isDirectory) }
    var ledger: URL { support.appending(path: "wallpaper-ledger.json") }
    var baked: URL { support.appending(path: "Baked Wallpapers", directoryHint: .isDirectory) }
    var pictures: URL { root.appending(path: "Pictures", directoryHint: .isDirectory) }

    /// Creates a user picture with placeholder bytes; only its path and
    /// readability matter here.
    func picture(_ name: String) throws -> URL {
        let url = pictures.appending(path: name)
        try Data("picture \(name)".utf8).write(to: url)
        return url
    }

    /// The names of the files in the baked folder.
    func bakedFiles() -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: baked.path)) ?? [])
    }
}

/// Everything a coordinator needs, with fakes, on one temporary folder.
///
/// ``makeCoordinator(coalescingDelay:)`` can be called again to simulate a
/// relaunch: the ledger, files, desktop and preferences carry over.
@MainActor
final class Rig {
    let folder: TestFolder
    let displays: FakeDisplays
    let desktop = FakeDesktop()
    let windows = FakeOverlayWindows()
    let events = FakeEvents()
    let bookmarks = FakeBookmarks()
    let store = InMemoryKeyValueStore()
    let baker: FakeBaker
    private(set) var preferences: PreferencesModel

    /// Creates the fakes.
    ///
    /// - Parameters:
    ///   - screens: The screens the fake displays report.
    ///   - newInstall: Whether the preferences are a new install's
    ///     defaults. Otherwise the user has turned the effect on, as most
    ///     tests need.
    /// - Throws: The error from creating the temporary folder.
    init(screens: [ScreenMetrics] = [builtInScreen], newInstall: Bool = false) throws {
        folder = try TestFolder()
        displays = FakeDisplays(screens)
        baker = FakeBaker(cacheDirectory: folder.baked)
        preferences = PreferencesModel(store: store, bookmarks: bookmarks)
        if !newInstall {
            // Stored, so it survives relaunchPreferences().
            preferences.preferences.isEnabled = true
        }
    }

    /// Makes a coordinator on the fakes.
    ///
    /// - Parameters:
    ///   - coalescingDelay: The wait for more events; zero yields once.
    ///   - shapeSettleDelay: The wait for more shape changes; zero yields
    ///     once. A long one keeps a shape change waiting until the test
    ///     calls `endShapeWait()`.
    /// - Returns: A coordinator that is not started yet.
    func makeCoordinator(
        coalescingDelay: Duration = .zero,
        shapeSettleDelay: Duration = .zero
    ) -> BlackoutCoordinator {
        BlackoutCoordinator(
            preferences: preferences,
            ledgerURL: folder.ledger,
            displays: displays,
            desktop: desktop,
            overlayWindows: windows,
            baker: baker,
            bookmarks: bookmarks,
            events: events,
            coalescingDelay: coalescingDelay,
            shapeSettleDelay: shapeSettleDelay
        )
    }

    /// Simulates a relaunch: a new preferences model read from the same store.
    func relaunchPreferences() {
        preferences = PreferencesModel(store: store, bookmarks: bookmarks)
    }

    /// Starts a coordinator and waits until it is idle.
    func started() async -> BlackoutCoordinator {
        let coordinator = makeCoordinator()
        coordinator.start()
        await coordinator.settle()
        return coordinator
    }

    /// The user chooses a wallpaper file for a display in the app.
    func choose(_ url: URL, for display: DisplayID) throws {
        try preferences.setWallpaper(url, forDisplay: display.rawValue)
    }

    var ledgerEntries: [LedgerEntry] {
        WallpaperChanger(desktop: desktop, ledgerURL: folder.ledger, processedDirectory: folder.baked).entries
    }
}

extension BlackoutCoordinator {
    /// The state of one display in the status.
    func state(of display: DisplayID) -> DisplayState? {
        status.displays.first { $0.displayID == display.rawValue }?.state
    }
}
