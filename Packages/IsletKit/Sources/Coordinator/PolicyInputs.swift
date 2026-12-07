import DisplayGeometry
import Foundation
import Settings
import WallpaperService

/// The preferences a pass depends on.
///
/// A change to anything else, such as the first-run flag, does not trigger
/// a pass.
struct PolicyInputs: Equatable {
    var isEnabled: Bool
    var displayScope: DisplayScope
    var cornerRadius: Double
    var safetyMargin: Int
    var bookmarks: [String: Data]

    init(_ preferences: Preferences) {
        isEnabled = preferences.isEnabled
        displayScope = preferences.displayScope
        cornerRadius = preferences.cornerRadius
        safetyMargin = preferences.safetyMargin
        bookmarks = preferences.wallpaperBookmarks
    }

    /// Whether these inputs differ from `other` in the shape only: the
    /// corner radius or the safety margin.
    ///
    /// The user steps through these, and each value means a new bake.
    func differsInShapeOnly(from other: Self) -> Bool {
        var same = self
        same.cornerRadius = other.cornerRadius
        same.safetyMargin = other.safetyMargin
        return self != other && same == other
    }

    /// The preferences a pass plans with: the current ones, with the shape
    /// these inputs hold.
    ///
    /// A shape change waits until the user stops stepping, so a pass in
    /// the meantime keeps the shape in use.
    ///
    /// - Parameter preferences: The current preferences.
    /// - Returns: The preferences with this corner radius and safety margin.
    func shape(appliedTo preferences: Preferences) -> Preferences {
        var planned = preferences
        planned.cornerRadius = cornerRadius
        planned.safetyMargin = safetyMargin
        return planned
    }
}

extension LedgerIssue {
    /// The issue for a ledger problem, or `nil` for none.
    init?(_ problem: LedgerProblem?) {
        switch problem {
        case .setAside(let movedTo, _)?:
            self = .setAside(movedTo: movedTo)
        case .unavailable(let reason)?:
            self = .unavailable(reason: reason)
        case nil:
            return nil
        }
    }
}
