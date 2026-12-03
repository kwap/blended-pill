import Foundation
import Observation
import Testing

@testable import Settings

/// What the user sets survives a relaunch, stays in range, and reaches
/// SwiftUI through observation.
///
/// The tests use ``InMemoryKeyValueStore``, which stores property list
/// copies like `UserDefaults`. A real `UserDefaults` suite is not used: even
/// after `removePersistentDomain` it leaves an empty plist in
/// `~/Library/Preferences` on every run.
@MainActor
@Suite("Preferences model")
struct PreferencesModelTests {
    @Test("A first launch starts from the documented defaults")
    func defaults() {
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: FakeBookmarks())

        #expect(!model.preferences.isEnabled)
        #expect(model.preferences.displayScope == .cameraHousingOnly)
        #expect(model.preferences.cornerRadius == 28)
        #expect(model.preferences.safetyMargin == 0)
        #expect(!model.preferences.hasCompletedFirstRun)
        #expect(model.preferences.wallpaperBookmarks.isEmpty)
    }

    @Test("Every preference survives a relaunch")
    func persists() {
        let store = InMemoryKeyValueStore()
        let changed = Preferences(
            isEnabled: true,
            displayScope: .allDisplays,
            cornerRadius: 24.5,
            safetyMargin: 2,
            hasCompletedFirstRun: true,
            wallpaperBookmarks: ["display-a": Data([1, 2, 3])]
        )

        PreferencesModel(store: store, bookmarks: FakeBookmarks()).preferences = changed
        let relaunched = PreferencesModel(store: store, bookmarks: FakeBookmarks())

        #expect(relaunched.preferences == changed)
    }

    @Test("Changing one preference stores only that one, so defaults can still change in a later version")
    func storesOnlyChanges() {
        let store = InMemoryKeyValueStore()
        let model = PreferencesModel(store: store, bookmarks: FakeBookmarks())

        model.preferences.hasCompletedFirstRun = true

        #expect(store.object(forKey: PreferenceKey.hasCompletedFirstRun) as? Bool == true)
        for key in PreferenceKey.all where key != PreferenceKey.hasCompletedFirstRun {
            #expect(store.object(forKey: key) == nil, "\(key) was written")
        }
    }

    @Test(
        "Out-of-range values are clamped when set",
        arguments: [
            (radius: -5.0, margin: -1, expectedRadius: 0.0, expectedMargin: 0),
            (radius: 500.0, margin: 3, expectedRadius: 64.0, expectedMargin: 2),
            (radius: .nan, margin: 1, expectedRadius: 28.0, expectedMargin: 1),
            (radius: .infinity, margin: .max, expectedRadius: 28.0, expectedMargin: 2),
        ])
    func clampsWhenSet(radius: Double, margin: Int, expectedRadius: Double, expectedMargin: Int) {
        let store = InMemoryKeyValueStore()
        let model = PreferencesModel(store: store, bookmarks: FakeBookmarks())

        model.preferences.cornerRadius = radius
        model.preferences.safetyMargin = margin

        #expect(model.preferences.cornerRadius == expectedRadius)
        #expect(model.preferences.safetyMargin == expectedMargin)
        let relaunched = PreferencesModel(store: store, bookmarks: FakeBookmarks())
        #expect(relaunched.preferences == model.preferences)
    }

    @Test("Stored values that are out of range or of the wrong type fall back safely")
    func toleratesBadStoredValues() {
        let store = InMemoryKeyValueStore()
        store.set(-3.0, forKey: PreferenceKey.cornerRadius)
        store.set(7, forKey: PreferenceKey.safetyMargin)
        store.set("sometimes", forKey: PreferenceKey.isEnabled)
        store.set("everywhere", forKey: PreferenceKey.displayScope)
        store.set(["display-a": "not data"], forKey: PreferenceKey.wallpaperBookmarks)

        let model = PreferencesModel(store: store, bookmarks: FakeBookmarks())

        #expect(model.preferences.cornerRadius == 0)
        #expect(model.preferences.safetyMargin == 2)
        #expect(!model.preferences.isEnabled)
        #expect(model.preferences.displayScope == .cameraHousingOnly)
        #expect(model.preferences.wallpaperBookmarks.isEmpty)
    }

    @Test("A change notifies observers such as SwiftUI views")
    func observable() {
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: FakeBookmarks())
        let changes = Counter()
        withObservationTracking {
            _ = model.preferences.isEnabled
        } onChange: {
            changes.increment()
        }

        model.preferences.isEnabled = true

        #expect(changes.value == 1)
    }

    @Test("The in-memory store returns property list copies, as UserDefaults does")
    func inMemoryStoreBridgesLikeUserDefaults() {
        let store = InMemoryKeyValueStore()

        store.set(30, forKey: "radius")
        #expect(store.object(forKey: "radius") as? Double == 30)

        store.set(nil, forKey: "radius")
        #expect(store.object(forKey: "radius") == nil)
    }
}

/// The wallpaper the user picked for each display, kept as a bookmark.
@MainActor
@Suite("Wallpaper bookmarks")
struct WallpaperBookmarkTests {
    let dunes = URL(filePath: "/Users/someone/Pictures/Dunes.heic")
    let forest = URL(filePath: "/Users/someone/Pictures/Forest.heic")

    @Test("Each display gives access to its own chosen wallpaper")
    func perDisplay() async throws {
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: FakeBookmarks())

        try model.setWallpaper(dunes, forDisplay: "built-in")
        try model.setWallpaper(forest, forDisplay: "external")

        #expect(try await model.withWallpaperAccess(forDisplay: "built-in") { $0 } == dunes)
        #expect(try await model.withWallpaperAccess(forDisplay: "external") { $0 } == forest)
        await #expect(throws: WallpaperAccessError.noBookmark(displayID: "other")) {
            try await model.withWallpaperAccess(forDisplay: "other") { $0 }
        }
    }

    @Test("A wallpaper that cannot be bookmarked leaves the previous choice")
    func failedChoice() throws {
        let bookmarks = FakeBookmarks()
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: bookmarks)
        try model.setWallpaper(dunes, forDisplay: "built-in")
        let before = model.preferences

        bookmarks.script { $0.creationFails = true }

        #expect(throws: FakeBookmarks.Failure.self) {
            try model.setWallpaper(forest, forDisplay: "built-in")
        }
        #expect(model.preferences == before)
    }

    @Test("A stale bookmark is replaced in the stored preferences")
    func storesRefreshedBookmark() async throws {
        let store = InMemoryKeyValueStore()
        let bookmarks = FakeBookmarks()
        let model = PreferencesModel(store: store, bookmarks: bookmarks)
        try model.setWallpaper(dunes, forDisplay: "built-in")
        let moved = URL(filePath: "/Users/someone/Wallpapers/Dunes.heic")
        bookmarks.script { $0.movedFiles[dunes.path] = moved }

        _ = try await model.withWallpaperAccess(forDisplay: "built-in") { $0 }

        let relaunched = PreferencesModel(store: store, bookmarks: FakeBookmarks())
        #expect(try await relaunched.withWallpaperAccess(forDisplay: "built-in") { $0 } == moved)
    }

    @Test("The chosen file is found where it is now, without starting access; none when unknown")
    func chosenWallpaper() throws {
        let bookmarks = FakeBookmarks()
        let model = PreferencesModel(store: InMemoryKeyValueStore(), bookmarks: bookmarks)
        try model.setWallpaper(dunes, forDisplay: "built-in")
        let moved = URL(filePath: "/Users/someone/Wallpapers/Dunes.heic")
        bookmarks.script { $0.movedFiles[dunes.path] = moved }

        #expect(model.chosenWallpaper(forDisplay: "built-in") == moved)
        #expect(model.chosenWallpaper(forDisplay: "external") == nil)
        #expect(!bookmarks.calls.contains { if case .start = $0 { true } else { false } })

        bookmarks.script { $0.resolutionFails = true }
        #expect(model.chosenWallpaper(forDisplay: "built-in") == nil)
    }
}
