import Foundation
import os

/// A bookmark resolved to the file's current location.
public struct ResolvedBookmark: Sendable, Equatable {
    /// The file's current URL.
    public var url: URL
    /// Whether the bookmark should be recreated, for example because the file moved.
    public var isStale: Bool

    /// Creates a resolved bookmark.
    ///
    /// - Parameters:
    ///   - url: The file's current URL.
    ///   - isStale: Whether the bookmark should be recreated.
    public init(url: URL, isStale: Bool) {
        self.url = url
        self.isStale = isStale
    }
}

/// The system calls behind security-scoped bookmarks.
///
/// Use ``withAccess(to:isolation:refreshed:body:)`` rather than calling
/// ``startAccessing(_:)`` and ``stopAccessing(_:)`` directly: it keeps them
/// balanced and refreshes stale bookmarks. The live implementation is
/// ``SystemSecurityScopedBookmarks``.
public protocol SecurityScopedBookmarks: Sendable {
    /// Creates a read-only security-scoped bookmark to a file.
    ///
    /// The app must have access to the file, for example because the user
    /// picked it in an open panel.
    ///
    /// - Parameter url: A file URL.
    /// - Returns: Bookmark data to persist.
    /// - Throws: An error if the system cannot create the bookmark.
    func bookmark(for url: URL) throws -> Data

    /// Resolves bookmark data to the file's current location.
    ///
    /// - Parameter bookmark: Data from ``bookmark(for:)``.
    /// - Returns: The file URL and whether the bookmark is stale.
    /// - Throws: An error if the file cannot be found or the data is not a bookmark.
    func resolve(_ bookmark: Data) throws -> ResolvedBookmark

    /// Starts access to a resolved security-scoped URL.
    ///
    /// - Parameter url: A URL from ``resolve(_:)``.
    /// - Returns: `true` if access started. Only then must
    ///   ``stopAccessing(_:)`` follow.
    func startAccessing(_ url: URL) -> Bool

    /// Ends access started by ``startAccessing(_:)``.
    ///
    /// - Parameter url: The URL whose access started.
    func stopAccessing(_ url: URL)
}

extension SecurityScopedBookmarks {
    /// Resolves a bookmark and runs `body` with access to the file.
    ///
    /// Access is stopped when `body` returns or throws, and only if it
    /// started. If access did not start, `body` still runs: the file may be
    /// readable anyway, and if it is not, reading it fails with a clear error.
    /// If the bookmark is stale, a new one is created while access is held and
    /// passed to `refreshed` before `body` runs; persist it in place of the
    /// old one. A failed refresh is logged, and the old bookmark keeps working
    /// until it no longer resolves.
    ///
    /// - Parameters:
    ///   - bookmark: Data from ``bookmark(for:)``.
    ///   - isolation: The caller's actor. `refreshed` and `body` run on it.
    ///   - refreshed: Receives a replacement for a stale bookmark.
    ///   - body: Work that reads the file at the resolved URL.
    /// - Returns: The result of `body`.
    /// - Throws: The error from resolving the bookmark, or from `body`.
    public func withAccess<Result>(
        to bookmark: Data,
        isolation: isolated (any Actor)? = #isolation,
        refreshed: (Data) -> Void,
        body: (URL) async throws -> Result
    ) async throws -> Result {
        let resolved = try resolve(bookmark)
        let started = startAccessing(resolved.url)
        defer {
            if started {
                stopAccessing(resolved.url)
            }
        }
        if resolved.isStale {
            do {
                refreshed(try self.bookmark(for: resolved.url))
            } catch {
                bookmarkLogger.error("Could not refresh a stale bookmark: \(error)")
            }
        }
        return try await body(resolved.url)
    }
}

/// Security-scoped bookmarks through Foundation's `URL` bookmark API.
///
/// Bookmarks are read-only (`securityScopeAllowOnlyReadAccess`), which is all
/// the `com.apple.security.files.user-selected.read-only` entitlement allows.
/// Resolving never shows UI or mounts a volume: a wallpaper on an unmounted
/// disk fails to resolve. See ADR 0005.
public struct SystemSecurityScopedBookmarks: SecurityScopedBookmarks {
    /// Creates the live implementation.
    public init() {}

    /// Creates a read-only security-scoped bookmark to a file.
    ///
    /// - Parameter url: A file URL the app can access.
    /// - Returns: Bookmark data to persist.
    /// - Throws: The Foundation error if the bookmark cannot be created.
    public func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    /// Resolves bookmark data to the file's current location.
    ///
    /// - Parameter bookmark: Data from ``bookmark(for:)``.
    /// - Returns: The file URL and whether the bookmark is stale.
    /// - Throws: The Foundation error if the bookmark does not resolve.
    public func resolve(_ bookmark: Data) throws -> ResolvedBookmark {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: bookmark,
            options: [.withSecurityScope, .withoutUI, .withoutMounting],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        return ResolvedBookmark(url: url, isStale: isStale)
    }

    /// Starts access to a resolved security-scoped URL.
    ///
    /// - Parameter url: A URL from ``resolve(_:)``.
    /// - Returns: `true` if access started.
    public func startAccessing(_ url: URL) -> Bool {
        url.startAccessingSecurityScopedResource()
    }

    /// Ends access started by ``startAccessing(_:)``.
    ///
    /// - Parameter url: The URL whose access started.
    public func stopAccessing(_ url: URL) {
        url.stopAccessingSecurityScopedResource()
    }
}

private let bookmarkLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "IsletKit", category: "Settings")
