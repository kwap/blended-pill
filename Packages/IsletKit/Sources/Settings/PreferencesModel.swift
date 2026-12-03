import Foundation
import Observation

/// Why a chosen wallpaper could not be opened.
public enum WallpaperAccessError: Error, Equatable {
    /// No wallpaper was chosen for the display.
    case noBookmark(displayID: String)
}

/// The user's preferences, persisted and observable from SwiftUI.
///
/// Bind views to ``preferences`` (for example
/// `$model.preferences.isEnabled` through `@Bindable`). Every change is
/// clamped by ``Preferences`` and written to the store at once. Only the
/// preferences that changed are written.
@MainActor
@Observable
public final class PreferencesModel {
    /// The current preferences.
    public var preferences: Preferences {
        didSet {
            preferences.save(changedFrom: oldValue, to: store)
        }
    }

    @ObservationIgnored private let store: any KeyValueStore
    @ObservationIgnored private let bookmarks: any SecurityScopedBookmarks

    /// Loads the preferences from a store.
    ///
    /// - Parameters:
    ///   - store: Where preferences live, usually `UserDefaults.standard`.
    ///   - bookmarks: The bookmark implementation.
    public init(
        store: any KeyValueStore,
        bookmarks: any SecurityScopedBookmarks = SystemSecurityScopedBookmarks()
    ) {
        self.store = store
        self.bookmarks = bookmarks
        preferences = Preferences(loadingFrom: store)
    }

    /// Remembers the wallpaper file the user chose for a display.
    ///
    /// Call it while the app has access to the file, for example with the
    /// URL from an open panel. If the bookmark cannot be created, the previous
    /// choice stays.
    ///
    /// - Parameters:
    ///   - url: The wallpaper file.
    ///   - displayID: A stable display identifier, such as the display's UUID string.
    /// - Throws: The error from creating the bookmark.
    public func setWallpaper(_ url: URL, forDisplay displayID: String) throws {
        preferences.wallpaperBookmarks[displayID] = try bookmarks.bookmark(for: url)
    }

    /// Where the wallpaper file chosen for a display is now, to show its name.
    ///
    /// It only resolves the bookmark: it neither starts access nor
    /// refreshes a stale bookmark, and never shows UI or mounts a volume.
    ///
    /// - Parameter displayID: The identifier passed to ``setWallpaper(_:forDisplay:)``.
    /// - Returns: The file's URL, or `nil` when no file was chosen or the
    ///   bookmark no longer resolves.
    public func chosenWallpaper(forDisplay displayID: String) -> URL? {
        guard let bookmark = preferences.wallpaperBookmarks[displayID] else {
            return nil
        }
        return try? bookmarks.resolve(bookmark).url
    }

    /// Runs `body` with read access to the wallpaper chosen for a display.
    ///
    /// Access ends when `body` returns or throws. A stale bookmark is replaced
    /// in ``preferences`` before `body` runs. See
    /// ``SecurityScopedBookmarks/withAccess(to:isolation:refreshed:body:)``.
    ///
    /// - Parameters:
    ///   - displayID: The identifier passed to ``setWallpaper(_:forDisplay:)``.
    ///   - body: Work that reads the file at the resolved URL.
    /// - Returns: The result of `body`.
    /// - Throws: ``WallpaperAccessError/noBookmark(displayID:)`` if no wallpaper
    ///   was chosen, the error from resolving the bookmark, or the error from `body`.
    public func withWallpaperAccess<Result>(
        forDisplay displayID: String,
        _ body: (URL) async throws -> Result
    ) async throws -> Result {
        guard let bookmark = preferences.wallpaperBookmarks[displayID] else {
            throw WallpaperAccessError.noBookmark(displayID: displayID)
        }
        return try await bookmarks.withAccess(
            to: bookmark,
            refreshed: { preferences.wallpaperBookmarks[displayID] = $0 },
            body: body
        )
    }
}
