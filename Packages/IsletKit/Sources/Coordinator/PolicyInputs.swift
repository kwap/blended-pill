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
