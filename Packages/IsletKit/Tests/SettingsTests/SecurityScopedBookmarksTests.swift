import Foundation
import Testing

@testable import Settings

/// The access rules around security-scoped bookmarks: access is started
/// once, always stopped, and a stale bookmark is replaced while access is
/// held.
@Suite("Security-scoped bookmark access")
struct SecurityScopedBookmarksTests {
    let file = URL(filePath: "/Users/someone/Pictures/Dunes.heic")

    @Test("Access is started before the body and stopped after it")
    func balancedAccess() async throws {
        let bookmarks = FakeBookmarks()
        let bookmark = try bookmarks.bookmark(for: file)

        let seen = try await bookmarks.withAccess(
            to: bookmark,
            refreshed: { _ in },
            body: { url in
                #expect(bookmarks.calls.last == .start(file))
                return url
            })

        #expect(seen == file)
        #expect(bookmarks.calls == [.bookmark(file), .resolve, .start(file), .stop(file)])
    }

    @Test("Access is stopped when the body throws")
    func stopsOnError() async throws {
        let bookmarks = FakeBookmarks()
        let bookmark = try bookmarks.bookmark(for: file)

        await #expect(throws: FakeBookmarks.Failure.self) {
            try await bookmarks.withAccess(
                to: bookmark, refreshed: { _ in }, body: { _ in throw FakeBookmarks.Failure() })
        }

        #expect(bookmarks.calls.suffix(2) == [.start(file), .stop(file)])
    }

    @Test("Access that did not start is not stopped, and the body still runs")
    func noStopWithoutStart() async throws {
        let bookmarks = FakeBookmarks()
        bookmarks.script { $0.startSucceeds = false }
        let bookmark = try bookmarks.bookmark(for: file)

        let ran = try await bookmarks.withAccess(to: bookmark, refreshed: { _ in }, body: { _ in true })

        #expect(ran)
        #expect(!bookmarks.calls.contains(.stop(file)))
    }

    @Test("A stale bookmark is recreated while access is held")
    func refreshesStaleBookmark() async throws {
        let bookmarks = FakeBookmarks()
        let bookmark = try bookmarks.bookmark(for: file)
        let moved = URL(filePath: "/Users/someone/Wallpapers/Dunes.heic")
        bookmarks.script { $0.movedFiles[file.path] = moved }
        var refreshed: [Data] = []

        let seen = try await bookmarks.withAccess(to: bookmark, refreshed: { refreshed.append($0) }, body: { $0 })

        #expect(seen == moved)
        #expect(refreshed == [try FakeBookmarks().bookmark(for: moved)])
        #expect(bookmarks.calls.dropFirst() == [.resolve, .start(moved), .bookmark(moved), .stop(moved)])
    }

    @Test("A failed refresh keeps the old bookmark and still gives access")
    func failedRefresh() async throws {
        let bookmarks = FakeBookmarks()
        let bookmark = try bookmarks.bookmark(for: file)
        let moved = URL(filePath: "/Volumes/Photos/Dunes.heic")
        bookmarks.script {
            $0.movedFiles[file.path] = moved
            $0.creationFails = true
        }
        var refreshed: [Data] = []

        let seen = try await bookmarks.withAccess(to: bookmark, refreshed: { refreshed.append($0) }, body: { $0 })

        #expect(seen == moved)
        #expect(refreshed.isEmpty)
        #expect(bookmarks.calls.last == .stop(moved))
    }

    @Test("A bookmark that does not resolve throws without starting access")
    func unresolvable() async throws {
        let bookmarks = FakeBookmarks()
        let bookmark = try bookmarks.bookmark(for: file)
        bookmarks.script { $0.resolutionFails = true }
        var bodyRan = false

        await #expect(throws: FakeBookmarks.Failure.self) {
            try await bookmarks.withAccess(to: bookmark, refreshed: { _ in }, body: { _ in bodyRan = true })
        }

        #expect(!bodyRan)
        #expect(bookmarks.calls == [.bookmark(file), .resolve])
    }
}

/// The live implementation against the real system, with a temporary file.
/// `swift test` is not sandboxed, but ScopedBookmarksAgent still creates and
/// checks the security scope.
@Suite("System security-scoped bookmarks")
struct SystemSecurityScopedBookmarksTests {
    @Test("A bookmark resolves to its file and grants read access")
    func roundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "SettingsTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "wallpaper.heic")
        try Data("pixels".utf8).write(to: file)
        let bookmarks = SystemSecurityScopedBookmarks()

        let bookmark = try bookmarks.bookmark(for: file)
        let resolved = try bookmarks.resolve(bookmark)
        let contents = try await bookmarks.withAccess(
            to: bookmark, refreshed: { _ in }, body: { try Data(contentsOf: $0) })

        #expect(resolved.url.resolvingSymlinksInPath() == file.resolvingSymlinksInPath())
        #expect(!resolved.isStale)
        #expect(contents == Data("pixels".utf8))
    }

    @Test("Bookmark data that is not a bookmark throws")
    func garbage() {
        #expect(throws: (any Error).self) {
            try SystemSecurityScopedBookmarks().resolve(Data("not a bookmark".utf8))
        }
    }
}
