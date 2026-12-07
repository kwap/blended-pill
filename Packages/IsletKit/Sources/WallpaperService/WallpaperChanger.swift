import DisplayGeometry
import Foundation
import os

/// A display's current wallpaper, classified.
public struct CurrentWallpaper: Sendable, Equatable {
    /// The wallpaper as the system reports it.
    public var image: DesktopImage
    /// What it is.
    public var kind: WallpaperKind
    /// The user's own wallpaper behind it, the one to process: the current
    /// wallpaper when it is an ``WallpaperKind/image``, or the original a
    /// ``WallpaperKind/processed`` file replaced. `nil` when the app may not
    /// replace the wallpaper, or the ledger does not know the original.
    public var original: OriginalWallpaper?

    /// Creates a classified wallpaper.
    ///
    /// - Parameters:
    ///   - image: The wallpaper as the system reports it.
    ///   - kind: What it is.
    ///   - original: The user's wallpaper behind it, if known and replaceable.
    public init(image: DesktopImage, kind: WallpaperKind, original: OriginalWallpaper?) {
        self.image = image
        self.kind = kind
        self.original = original
    }
}

/// What ``WallpaperChanger/restore(_:)`` did on a display.
public enum RestoreOutcome: Sendable, Equatable {
    /// The display showed a processed file; its original is set again.
    case restored(OriginalWallpaper)
    /// The display shows a wallpaper the app did not set, such as one the
    /// user chose meanwhile. It is left alone.
    case notOurs
}

/// Sets processed wallpapers and restores the user's originals.
///
/// Safety rules:
///
/// - Only a plain image file the app can read is replaced
///   (``WallpaperKind/image``), or one of its own processed files whose
///   original is recorded.
/// - Before a wallpaper is set, the ledger file records the processed file
///   and the original it replaces, and is flushed to disk. After a crash the
///   next launch can restore it; if the crash came before the wallpaper was
///   set, the entry is harmless.
/// - The app's own output is never recorded as an original: re-applying over
///   a processed file keeps the first original.
/// - Restoring acts only when the display shows a processed file. A
///   wallpaper the user chose meanwhile is left alone.
/// - Ledger entries are kept after restoring. The public API acts on the
///   current Space only, so another Space may still show the processed file;
///   restore again whenever such a Space becomes visible.
/// - Failures are thrown or returned, and keep the entry.
@MainActor
public final class WallpaperChanger {
    /// Every processed file the app has set, and what it replaced.
    ///
    /// Never delete a processed file listed here, for example when trimming
    /// a cache: a Space that is not visible may still show it, and it is
    /// restored only when that Space becomes visible.
    public private(set) var entries: [LedgerEntry] {
        didSet { entryPaths = entries.map { FilePaths($0.processedFile) } }
    }
    /// Why the ledger from the last run could not be used, if it could not.
    public let ledgerProblem: LedgerProblem?

    /// Whether an earlier ledger may have recorded processed files that
    /// ``entries`` does not list, in this run or an earlier one.
    ///
    /// That is the case when a damaged ledger was moved aside, or when the
    /// ledger was missing while the processed directory held files. Such
    /// files may still show on Spaces nobody visited, so do not delete
    /// unrecorded processed files while this is true.
    public var mayHaveLostEntries: Bool {
        ledgerWentMissing || store.mayHaveLostEntries()
    }

    private let desktop: any DesktopImageProviding
    private let fileAccess: any FileAccessProviding
    private let store: LedgerStore
    private let processedDirectory: URL
    private let ledgerWentMissing: Bool
    /// The paths of the entries' processed files, in their order.
    ///
    /// Resolved once, because every pass compares each display's
    /// wallpaper with all entries on the main actor, and the list only
    /// grows.
    private var entryPaths: [FilePaths] = []

    /// Creates the changer and reads the ledger from the last run.
    ///
    /// A ledger is never overwritten. One whose bytes were read but do not
    /// decode is moved aside, a new one starts, and ``ledgerProblem`` says
    /// where it went. One the file system cannot read, or one from a newer
    /// version of the app, stays where it is; ``ledgerProblem`` reports it
    /// as unavailable and ``apply(_:to:options:originalBookmark:)`` refuses
    /// to replace anything in this run.
    ///
    /// Without a ledger file, an empty one is written at once, so a ledger
    /// missing in a later run means it was lost. When processed files exist
    /// but the ledger does not, that is recorded for good
    /// (``mayHaveLostEntries``).
    ///
    /// - Parameters:
    ///   - desktop: The desktop image API, ``SystemDesktopImages`` in the app.
    ///   - ledgerURL: The ledger file, in the app's Application Support folder.
    ///   - processedDirectory: The folder that holds the processed files. Any
    ///     file inside it counts as the app's own output, with or without a
    ///     ledger entry.
    ///   - fileAccess: Access to the user's wallpaper files.
    public init(
        desktop: any DesktopImageProviding,
        ledgerURL: URL,
        processedDirectory: URL,
        fileAccess: any FileAccessProviding = DirectFileAccess()
    ) {
        self.desktop = desktop
        self.fileAccess = fileAccess
        self.processedDirectory = processedDirectory
        store = LedgerStore(url: ledgerURL)
        let ledgerExisted = FileManager.default.fileExists(atPath: ledgerURL.path)
        (entries, ledgerProblem) = store.load()
        entryPaths = entries.map { FilePaths($0.processedFile) }
        ledgerWentMissing = !ledgerExisted && Self.holdsFiles(processedDirectory)
        if ledgerWentMissing {
            logger.error("Wallpaper ledger missing while processed files exist; they are all kept")
            do {
                try store.markLost()
            } catch {
                logger.error("Could not note the missing wallpaper ledger: \(error, privacy: .private)")
            }
        } else if !ledgerExisted {
            do {
                try store.save([])
            } catch {
                logger.error("Could not start the wallpaper ledger: \(error, privacy: .private)")
            }
        }
        if let ledgerProblem {
            // The problem includes file paths, which hold the user name.
            logger.error("Wallpaper ledger unusable: \(String(describing: ledgerProblem), privacy: .private)")
        }
    }

    /// Reads and classifies the wallpaper on a display's current Space.
    ///
    /// - Parameters:
    ///   - display: An attached display.
    ///   - bookmark: A bookmark to the wallpaper file, if the app has one,
    ///     passed to the file access provider for the readability check.
    /// - Returns: The wallpaper, its kind, and the user's original behind it.
    /// - Throws: ``WallpaperServiceError/displayNotConnected(_:)``.
    public func currentWallpaper(on display: DisplayID, bookmark: Data? = nil) throws -> CurrentWallpaper {
        let image = try desktop.desktopImage(for: display)
        guard let url = image.url, url.isFileURL else {
            return CurrentWallpaper(image: image, kind: .placeholder, original: nil)
        }
        let entry = entry(for: url)
        if entry != nil || url.isInside(processedDirectory) {
            return CurrentWallpaper(image: image, kind: .processed, original: entry?.original)
        }
        if let kind = WallpaperKind.byPath(of: url) {
            return CurrentWallpaper(image: image, kind: kind, original: nil)
        }
        let readable = (try? fileAccess.withAccess(to: url, bookmark: bookmark) { url.isReadableRegularFile }) ?? false
        guard readable else {
            return CurrentWallpaper(image: image, kind: .unreadable, original: nil)
        }
        let original = OriginalWallpaper(url: url, options: image.options, bookmark: bookmark)
        return CurrentWallpaper(image: image, kind: .image, original: original)
    }

    /// Sets a processed file as the wallpaper of a display's current Space.
    ///
    /// The current wallpaper must be a readable image file, or a processed
    /// file with a recorded original; that original is kept. The ledger is
    /// written and flushed before the wallpaper changes. Nothing happens when
    /// the display already shows `processedFile`.
    ///
    /// A processed file has exactly one original. Give each original file and
    /// options pair its own processed file name (for example, include the
    /// options in the cache key). Otherwise the same image with other options
    /// on another Space fails with
    /// ``WallpaperServiceError/conflictingOriginal(processedFile:recorded:)``.
    ///
    /// - Parameters:
    ///   - processedFile: A file inside the processed directory.
    ///   - display: An attached display.
    ///   - options: The options to set it with. `nil` uses the original's.
    ///   - originalBookmark: A bookmark to the current wallpaper file, if the
    ///     app has one. It is recorded so the original can be read and set
    ///     again from the sandbox. It is used only while the display shows
    ///     the user's own image: when it shows a processed file, the
    ///     original and its bookmark come from the ledger. When the
    ///     processed file is already recorded for this original, a different
    ///     non-nil bookmark replaces the recorded one, for example after a
    ///     stale bookmark was refreshed.
    /// - Throws: A ``WallpaperServiceError`` when the wallpaper may not be
    ///   replaced or setting it fails, or the file system error when the
    ///   ledger cannot be written (then nothing is set).
    public func apply(
        _ processedFile: URL,
        to display: DisplayID,
        options: WallpaperOptions? = nil,
        originalBookmark: Data? = nil
    ) throws {
        if case .unavailable(let reason) = ledgerProblem {
            throw WallpaperServiceError.ledgerUnavailable(reason: reason)
        }
        guard processedFile.isFileURL, processedFile.isInside(processedDirectory),
            processedFile.isReadableRegularFile
        else {
            throw WallpaperServiceError.notAProcessedFile(processedFile)
        }
        let current = try currentWallpaper(on: display, bookmark: originalBookmark)
        guard let original = current.original else {
            if current.kind == .processed, let url = current.image.url {
                throw WallpaperServiceError.unknownOriginal(processedFile: url)
            }
            throw WallpaperServiceError.notReplaceable(current.kind)
        }
        if let url = current.image.url, url.isSameFile(as: processedFile) {
            return
        }
        // Over a processed file, the original's bookmark is another entry's
        // copy, possibly older than the one recorded here: keep ours.
        try record(processedFile, replacing: original, on: display, updatingBookmark: current.kind == .image)
        try set(processedFile, options: options ?? original.options, on: display)
    }

    /// Sets the original back if a display's current Space shows a processed file.
    ///
    /// The entry stays in the ledger, because other Spaces may still show
    /// the processed file. The original is checked and set while the file
    /// access provider grants access to it.
    ///
    /// The recorded ``OriginalWallpaper/url`` is set, not the location its
    /// bookmark resolves to now: the bookmark only grants access. An original
    /// that was moved or deleted is reported as
    /// ``WallpaperServiceError/originalUnavailable(_:)``.
    ///
    /// The original is set with the options the display shows now, not the
    /// recorded ones. They are the same unless the user changed them while
    /// the processed file showed, for example to another placement; that
    /// choice is kept. When the system reports no options at all
    /// (``WallpaperOptions/isEmpty``), the recorded ones are set: setting
    /// none would show the original with the system's defaults, which turn
    /// Fill Screen into Fit to Screen.
    ///
    /// - Parameter display: An attached display.
    /// - Returns: ``RestoreOutcome/restored(_:)`` with the original as
    ///   recorded, or ``RestoreOutcome/notOurs`` when the display shows a
    ///   wallpaper the app did not set.
    /// - Throws: ``WallpaperServiceError/displayNotConnected(_:)``,
    ///   ``WallpaperServiceError/unknownOriginal(processedFile:)``,
    ///   ``WallpaperServiceError/originalUnavailable(_:)``,
    ///   ``WallpaperServiceError/setFailed(_:reason:)``, or the file access
    ///   provider's error. The processed file then stays.
    public func restore(_ display: DisplayID) throws -> RestoreOutcome {
        let current = try desktop.desktopImage(for: display)
        guard let url = current.url, url.isFileURL else {
            return .notOurs
        }
        let entry = entry(for: url)
        guard entry != nil || url.isInside(processedDirectory) else {
            return .notOurs
        }
        guard let original = entry?.original else {
            throw WallpaperServiceError.unknownOriginal(processedFile: url)
        }
        let options = current.options.isEmpty ? original.options : current.options
        try fileAccess.withAccess(to: original.url, bookmark: original.bookmark) {
            guard original.url.isReadableRegularFile else {
                throw WallpaperServiceError.originalUnavailable(original.url)
            }
            try set(original.url, options: options, on: display)
        }
        return .restored(original)
    }

    /// Restores every attached display's current Space.
    ///
    /// Call it when the effect is turned off or the app quits. Displays that
    /// are not attached keep their entries; restore them when they return.
    ///
    /// - Returns: The outcome or error for each attached display.
    public func restoreAll() -> [DisplayID: Result<RestoreOutcome, any Error>] {
        var results: [DisplayID: Result<RestoreOutcome, any Error>] = [:]
        for display in desktop.connectedDisplays {
            results[display] = Result { try restore(display) }
        }
        return results
    }

    /// Whether a folder holds a regular file, hidden files aside.
    private static func holdsFiles(_ directory: URL) -> Bool {
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )) ?? []
        return files.contains { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
    }

    private func entry(for processedFile: URL) -> LedgerEntry? {
        entryIndex(of: processedFile).map { entries[$0] }
    }

    /// The index of the processed file's entry: one path resolution for
    /// the file, none for the entries (``entryPaths``).
    private func entryIndex(of processedFile: URL) -> Int? {
        let file = FilePaths(processedFile)
        return entryPaths.firstIndex { $0.isSameFile(as: file) }
    }

    /// Adds the processed file to the ledger and saves it, unless it is
    /// already recorded for this original, bookmark and display.
    ///
    /// - Parameters:
    ///   - processedFile: The file about to be set.
    ///   - original: The user's wallpaper it replaces.
    ///   - display: The display it is set on.
    ///   - updatingBookmark: Whether a non-nil bookmark of `original`
    ///     replaces the one recorded for the processed file.
    /// - Throws: ``WallpaperServiceError/conflictingOriginal(processedFile:recorded:)``,
    ///   or the file system error from saving the ledger.
    private func record(
        _ processedFile: URL,
        replacing original: OriginalWallpaper,
        on display: DisplayID,
        updatingBookmark: Bool
    ) throws {
        var updated = entries
        if let index = entryIndex(of: processedFile) {
            let recorded = updated[index].original
            guard recorded.url.isSameFile(as: original.url), recorded.options == original.options else {
                throw WallpaperServiceError.conflictingOriginal(processedFile: processedFile, recorded: recorded.url)
            }
            if updatingBookmark, let bookmark = original.bookmark {
                updated[index].original.bookmark = bookmark
            }
            updated[index].displays.insert(display)
        } else {
            updated.append(LedgerEntry(processedFile: processedFile, original: original, displays: [display]))
        }
        guard updated != entries else {
            return
        }
        try store.save(updated)
        entries = updated
    }

    private func set(_ url: URL, options: WallpaperOptions, on display: DisplayID) throws {
        do {
            try desktop.setDesktopImage(url, options: options, for: display)
        } catch let error as WallpaperServiceError {
            throw error
        } catch {
            throw WallpaperServiceError.setFailed(display, reason: String(describing: error))
        }
    }
}

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "IsletKit", category: "WallpaperService")
