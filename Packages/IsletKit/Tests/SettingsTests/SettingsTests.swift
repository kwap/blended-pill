// Shared test doubles for the Settings module.

import Foundation
import Synchronization

@testable import Settings

/// Stands in for the system bookmark calls and records them in order.
///
/// A fake bookmark is the file's path as UTF-8. Resolving it returns that
/// path, or, if the test moved the file, the new location marked stale, as
/// the system does for a moved file.
final class FakeBookmarks: SecurityScopedBookmarks {
    /// One call into the fake.
    enum Call: Equatable {
        case bookmark(URL)
        case resolve
        case start(URL)
        case stop(URL)
    }

    /// The fake's script and call log.
    struct State {
        var calls: [Call] = []
        /// Old path to new location; resolving a moved file reports it stale.
        var movedFiles: [String: URL] = [:]
        var startSucceeds = true
        var creationFails = false
        var resolutionFails = false
    }

    /// Thrown for every scripted failure.
    struct Failure: Error {}

    private let state = Mutex(State())

    /// The calls so far.
    var calls: [Call] { state.withLock { $0.calls } }

    /// Changes the script.
    func script(_ change: (inout State) -> Void) {
        state.withLock { change(&$0) }
    }

    func bookmark(for url: URL) throws -> Data {
        try state.withLock { state in
            state.calls.append(.bookmark(url))
            if state.creationFails { throw Failure() }
            return Data(url.path.utf8)
        }
    }

    func resolve(_ bookmark: Data) throws -> ResolvedBookmark {
        try state.withLock { state in
            state.calls.append(.resolve)
            guard !state.resolutionFails, let path = String(data: bookmark, encoding: .utf8) else {
                throw Failure()
            }
            if let moved = state.movedFiles[path] {
                return ResolvedBookmark(url: moved, isStale: true)
            }
            return ResolvedBookmark(url: URL(filePath: path), isStale: false)
        }
    }

    func startAccessing(_ url: URL) -> Bool {
        state.withLock { state in
            state.calls.append(.start(url))
            return state.startSucceeds
        }
    }

    func stopAccessing(_ url: URL) {
        state.withLock { $0.calls.append(.stop(url)) }
    }
}

/// Counts observation callbacks, which may arrive on any thread.
final class Counter: Sendable {
    private let count = Mutex(0)
    var value: Int { count.withLock { $0 } }
    func increment() { count.withLock { $0 += 1 } }
}
