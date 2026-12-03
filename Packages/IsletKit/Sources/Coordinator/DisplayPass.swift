import DisplayGeometry
import Foundation
import WallpaperProcessing
import WallpaperService

/// The wallpaper half of one pass: for each planned screen, reads the
/// wallpaper, sets a finished bake or asks for one, and restores the
/// original where no bake belongs.
///
/// It runs synchronously on the main actor. A finished bake is set in the
/// same turn that reads the wallpaper, so it never lands on a wallpaper the
/// user chose while it baked.
@MainActor
struct DisplayPass {
    /// The bakes this pass wants, in display order, without repeats.
    private(set) var jobs: [BakeJob] = []

    private let changer: WallpaperChanger
    private let bakes: BakeQueue
    private let fileAccess: BookmarkFileAccess

    /// Creates a pass.
    ///
    /// - Parameters:
    ///   - changer: Reads, sets and restores wallpapers.
    ///   - bakes: The coordinator's bakes and remembered failures.
    ///   - fileAccess: Finds the user's bookmark for an original.
    init(changer: WallpaperChanger, bakes: BakeQueue, fileAccess: BookmarkFileAccess) {
        self.changer = changer
        self.bakes = bakes
        self.fileAccess = fileAccess
    }

    /// Brings one screen's wallpaper in line with its plan.
    ///
    /// - Parameter target: The screen and its plan.
    /// - Returns: The screen's status.
    mutating func evaluate(_ target: DisplayPlan.Target) -> DisplayStatus {
        let id = target.screen.id
        var result = DisplayStatus(
            displayID: id.rawValue,
            name: target.screen.name,
            hasCameraHousing: target.screen.hasCameraHousing,
            state: .baking
        )
        switch target.assignment {
        case .inactive(let reason):
            result.state = .inactive(reason)
            // A repeated ID would act on the first screen with it.
            if reason != .duplicateDisplayID {
                result.restoreError = restore(id)
            }
        case .active(_, let parameters):
            result.state = wallpaperState(on: id, parameters: parameters, restoreError: &result.restoreError)
        }
        return result
    }

    private mutating func wallpaperState(
        on id: DisplayID,
        parameters: BakeParameters,
        restoreError: inout String?
    ) -> DisplayState {
        let current: CurrentWallpaper
        do {
            current = try changer.currentWallpaper(on: id)
        } catch {
            return .overlayOnly(.failed(describe(error)))
        }
        var ledgerUsable = true
        if case .unavailable = changer.ledgerProblem {
            ledgerUsable = false
        }
        switch WallpaperDecision(current, ledgerUsable: ledgerUsable) {
        case .overlayOnly(let reason):
            if case .unknownOriginal = reason {
                // Restoring would fail the same way; the reason says it.
            } else {
                restoreError = restore(id)
            }
            return .overlayOnly(reason)
        case .bake(let original):
            let key = BakeKey(original: original, parameters: parameters)
            switch bakes.outcome(for: key, on: id) {
            case .baked(let file)?:
                return apply(file, key: key, on: id, current: current, restoreError: &restoreError)
            case .failed(let reason)?:
                // Show the original rather than a bake made for other settings.
                restoreError = restore(id)
                return .overlayOnly(reason)
            case nil:
                if !jobs.contains(where: { $0.key == key }) {
                    jobs.append(BakeJob(key: key, original: original))
                }
                return .baking
            }
        }
    }

    /// Sets a finished bake, unless the display already shows it.
    private func apply(
        _ file: URL,
        key: BakeKey,
        on id: DisplayID,
        current: CurrentWallpaper,
        restoreError: inout String?
    ) -> DisplayState {
        if let shown = current.image.url, shown.isSameFile(as: file) {
            return .baked
        }
        do {
            // Only the user's own image brings a bookmark; over a baked
            // file the ledger already has the original's.
            let bookmark = current.kind == .image ? current.image.url.flatMap(fileAccess.bookmark(for:)) : nil
            try changer.apply(file, to: id, originalBookmark: bookmark)
            return .baked
        } catch {
            logger.error("Could not set a baked wallpaper: \(error, privacy: .private)")
            let reason = OverlayOnlyReason(error, original: current.original?.url ?? file)
            bakes.rememberApplyFailure(reason, for: key, on: id)
            restoreError = restore(id)
            return .overlayOnly(reason)
        }
    }

    /// Puts the original back if the display shows a baked file, with the
    /// placement shown now.
    ///
    /// - Returns: Why it failed, or `nil`.
    private func restore(_ id: DisplayID) -> String? {
        restoreError(Result { try changer.restore(id) })
    }
}

/// Why a restore failed, logged; `nil` when it did not.
///
/// - Parameter result: The restore's result.
/// - Returns: A sentence for the status.
func restoreError(_ result: Result<RestoreOutcome, any Error>) -> String? {
    guard case .failure(let error) = result else {
        return nil
    }
    logger.error("Could not restore a wallpaper: \(error, privacy: .private)")
    return describe(error)
}
