import Foundation
import Settings
import WallpaperService
import os

/// Grants access to the user's wallpaper files through the security-scoped
/// bookmarks in ``Preferences/wallpaperBookmarks``.
///
/// For a file URL it looks for a bookmark that resolves to the same file:
/// first the one passed in (for example the bookmark the ledger recorded),
/// then the user's choices in the preferences. With one, access is started
/// for the call and stopped after it. Without one, the work runs with the
/// access the app already has, which is enough for its own container.
///
/// A stale bookmark from the preferences is replaced there while access is
/// held, and ``didRefresh`` is told first, so the coordinator does not take
/// its own write for a new choice by the user.
///
/// Resolving a bookmark never shows UI or mounts a volume, so the main
/// actor waits only for local metadata. Within ``duringPass(_:)`` each
/// bookmark is resolved at most once.
@MainActor
final class BookmarkFileAccess: FileAccessProviding {
    /// A bookmark that resolves to the requested file.
    private struct Grant {
        /// The bookmark.
        let bookmark: Data
        /// Where it resolves to now.
        let resolved: ResolvedBookmark
        /// The preferences key it is stored under, or `nil` when it came
        /// from elsewhere.
        let preferenceKey: String?
    }

    /// Called with the preferences key and the new bookmark just before a
    /// stale bookmark is replaced in the preferences.
    var didRefresh: ((_ key: String, _ bookmark: Data) -> Void)?

    private let preferences: PreferencesModel
    private let bookmarks: any SecurityScopedBookmarks
    /// The bookmarks resolved in the current pass, or `nil` outside one.
    private var resolvedInPass: [Data: Result<ResolvedBookmark, any Error>]?

    /// Creates the provider.
    ///
    /// - Parameters:
    ///   - preferences: The preferences that hold the user's choices.
    ///   - bookmarks: The bookmark calls, live or fake.
    init(preferences: PreferencesModel, bookmarks: any SecurityScopedBookmarks) {
        self.preferences = preferences
        self.bookmarks = bookmarks
    }

    /// Runs one pass over the displays, resolving each bookmark at most once
    /// in it.
    ///
    /// Outside a pass, for example while a bake runs, every lookup resolves
    /// anew, so a file moved meanwhile is still found.
    ///
    /// - Parameter body: The pass.
    /// - Returns: The result of `body`.
    func duringPass<Value>(_ body: () -> Value) -> Value {
        resolvedInPass = [:]
        defer { resolvedInPass = nil }
        return body()
    }

    /// The user's bookmark for a file, if one of their choices resolves to it.
    ///
    /// - Parameter url: A file URL.
    /// - Returns: The bookmark data, to record with the original.
    func bookmark(for url: URL) -> Data? {
        grant(for: url, preferred: nil)?.bookmark
    }

    /// Runs `body` while the app may read the file.
    ///
    /// - Parameters:
    ///   - url: The file.
    ///   - bookmark: A bookmark to try first, if any.
    ///   - body: The work.
    /// - Returns: The result of `body`.
    /// - Throws: The error from `body`.
    func withAccess<Value>(to url: URL, bookmark: Data?, _ body: () throws -> Value) throws -> Value {
        guard let grant = grant(for: url, preferred: bookmark) else {
            return try body()
        }
        let started = bookmarks.startAccessing(grant.resolved.url)
        defer {
            if started {
                bookmarks.stopAccessing(grant.resolved.url)
            }
        }
        refreshIfStale(grant)
        return try body()
    }

    /// Runs asynchronous work, such as a bake, while the app may read the file.
    ///
    /// Access is held across the suspension points of `body`; the main
    /// actor is free meanwhile.
    ///
    /// - Parameters:
    ///   - url: The file.
    ///   - bookmark: A bookmark to try first, if any.
    ///   - body: The work. It receives `url`.
    /// - Returns: The result of `body`.
    /// - Throws: The error from `body`.
    func withReadAccess<Value>(
        to url: URL,
        bookmark: Data?,
        _ body: (URL) async throws -> Value
    ) async throws -> Value {
        guard let grant = grant(for: url, preferred: bookmark) else {
            return try await body(url)
        }
        let started = bookmarks.startAccessing(grant.resolved.url)
        defer {
            if started {
                bookmarks.stopAccessing(grant.resolved.url)
            }
        }
        refreshIfStale(grant)
        return try await body(url)
    }

    /// Finds a bookmark that resolves to the file: `preferred` first, then
    /// the user's choices in key order.
    private func grant(for url: URL, preferred: Data?) -> Grant? {
        let chosen = preferences.preferences.wallpaperBookmarks.sorted { $0.key < $1.key }
        var candidates: [(bookmark: Data, key: String?)] = []
        if let preferred {
            candidates.append((preferred, chosen.first { $0.value == preferred }?.key))
        }
        candidates += chosen.filter { $0.value != preferred }.map { ($0.value, $0.key) }
        for candidate in candidates {
            guard let resolved = resolve(candidate.bookmark), resolved.url.isSameFile(as: url) else {
                continue
            }
            return Grant(bookmark: candidate.bookmark, resolved: resolved, preferenceKey: candidate.key)
        }
        return nil
    }

    /// Resolves a bookmark, or reuses the result from earlier in the pass.
    private func resolve(_ bookmark: Data) -> ResolvedBookmark? {
        if let known = resolvedInPass?[bookmark] {
            return try? known.get()
        }
        let result = Result { try bookmarks.resolve(bookmark) }
        resolvedInPass?[bookmark] = result
        return try? result.get()
    }

    /// Replaces a stale bookmark from the preferences.
    ///
    /// Call it while access is held.
    private func refreshIfStale(_ grant: Grant) {
        guard grant.resolved.isStale, let key = grant.preferenceKey else {
            return
        }
        do {
            let fresh = try bookmarks.bookmark(for: grant.resolved.url)
            didRefresh?(key, fresh)
            preferences.preferences.wallpaperBookmarks[key] = fresh
        } catch {
            logger.error("Could not refresh a stale wallpaper bookmark: \(error, privacy: .private)")
        }
    }
}

extension URL {
    /// Whether two file URLs name the same file, comparing standardized
    /// paths and paths with symlinks resolved.
    func isSameFile(as other: URL) -> Bool {
        standardizedFileURL.path == other.standardizedFileURL.path
            || standardizedFileURL.resolvingSymlinksInPath().path
                == other.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Whether this file URL lies inside a folder, at any depth.
    func isInside(_ folder: URL) -> Bool {
        let files = [standardizedFileURL, standardizedFileURL.resolvingSymlinksInPath()].map(\.pathComponents)
        let folders = [folder.standardizedFileURL, folder.standardizedFileURL.resolvingSymlinksInPath()]
            .map(\.pathComponents)
        return files.contains { file in
            folders.contains { file.count > $0.count && file.starts(with: $0) }
        }
    }
}

let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "IsletKit", category: "Coordinator")
