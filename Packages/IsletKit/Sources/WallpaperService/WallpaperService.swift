// WallpaperService: sets processed wallpapers and restores the user's
// originals, through the public NSWorkspace desktop image API.
//
// - DesktopImageProviding / SystemDesktopImages: the NSWorkspace edge, per
//   display. SystemDesktopImages is the only code that calls the setter.
// - WallpaperKind: which wallpapers may be replaced. Only a plain image file
//   the app can read is replaced, because only that can be set back exactly.
// - WallpaperChanger: apply, restore, restoreAll and launch recovery, with a
//   ledger file written before every change.
//
// See docs/ARCHITECTURE.md ("Wallpaper ledger") for the Spaces rules.

import DisplayGeometry
import Foundation

/// Why applying or restoring a wallpaper did not happen.
///
/// Every case leaves the display's wallpaper as it was, except
/// ``setFailed(_:reason:)``, where the system reported an error while
/// setting it.
public enum WallpaperServiceError: Error, Equatable, Sendable {
    /// The display is not attached now.
    case displayNotConnected(DisplayID)
    /// The display shows a wallpaper the app may not replace, because it
    /// could not set it back exactly.
    case notReplaceable(WallpaperKind)
    /// The file to apply is missing or not inside the processed directory.
    case notAProcessedFile(URL)
    /// The display shows one of the app's processed files, but the ledger
    /// does not say what it replaced, for example after the ledger was lost.
    case unknownOriginal(processedFile: URL)
    /// The processed file is already recorded for another original or other
    /// options, for example the same image with other scaling on another
    /// Space. Restoring could then pick the wrong one.
    case conflictingOriginal(processedFile: URL, recorded: URL)
    /// The original file is missing or cannot be read, so it is not set.
    case originalUnavailable(URL)
    /// The system refused to set the wallpaper.
    case setFailed(DisplayID, reason: String)
    /// The ledger from an earlier run could not be read, is from a newer
    /// version, or could not be set aside, so nothing new is applied. See
    /// ``LedgerProblem/unavailable(reason:)``.
    case ledgerUnavailable(reason: String)
}
