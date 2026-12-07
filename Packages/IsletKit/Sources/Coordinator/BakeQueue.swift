import DisplayGeometry
import Foundation
import WallpaperProcessing
import WallpaperService

/// The coordinator's bakes: one runs at a time, off the main actor, and
/// each result or failure is remembered for the rest of the run.
///
/// A pass asks ``outcome(for:on:)`` for each display's bake and hands the
/// bakes it still needs to ``run(_:)``. Remembered results keep a repeated
/// pass from hashing or baking an original again; remembered failures
/// keep it from retrying something that failed until the caller forgets
/// them, or, for a failure that comes from the file itself, until the
/// file changes.
@MainActor
final class BakeQueue {
    /// What became of a bake.
    enum Outcome: Equatable {
        /// The baked file, ready to set.
        case baked(URL)
        /// Why it failed.
        case failed(OverlayOnlyReason)
    }

    /// The bake that runs now.
    private struct Running {
        let key: BakeKey
        let task: Task<Void, Never>
    }

    /// A bake that failed because of the file itself.
    ///
    /// For example its format, or a frame that does not decode. It fails
    /// the same way until the file changes.
    private struct FileFailure {
        let reason: OverlayOnlyReason
        let original: OriginalWallpaper
        /// The file's version when the bake started, if it could be read.
        let version: FileVersion?
    }

    /// Called when a bake ends, unless the queue was stopped.
    ///
    /// The caller runs another pass, which sets the result or starts the
    /// next bake.
    var didFinish: (() -> Void)?

    private let baker: any WallpaperBaking
    private let fileAccess: BookmarkFileAccess
    private var running: Running?
    private var finished: [BakeKey: URL] = [:]
    private var failures: [BakeKey: OverlayOnlyReason] = [:]
    /// By ``BakeKey/variant`` (the original and its options): the file
    /// fails with any parameters.
    private var fileFailures: [String: FileFailure] = [:]
    private var applyFailures: [ApplyKey: OverlayOnlyReason] = [:]
    private var isStopped = false

    /// Creates an empty queue.
    ///
    /// - Parameters:
    ///   - baker: Bakes the files.
    ///   - fileAccess: Grants read access to the originals while they bake.
    init(baker: any WallpaperBaking, fileAccess: BookmarkFileAccess) {
        self.baker = baker
        self.fileAccess = fileAccess
    }

    /// Whether no bake runs.
    var isIdle: Bool { running == nil }

    /// The files of finished bakes, which a pass may still set.
    var finishedFiles: [URL] { Array(finished.values) }

    /// The remembered result of a bake for a display, or `nil` when it has
    /// to run.
    ///
    /// A failure to set the bake on this display counts as its result. A
    /// finished file that has gone missing is forgotten.
    ///
    /// - Parameters:
    ///   - key: The bake.
    ///   - display: The display it is for.
    /// - Returns: Its result, if known.
    func outcome(for key: BakeKey, on display: DisplayID) -> Outcome? {
        if let failure = failures[key] ?? fileFailures[key.variant]?.reason
            ?? applyFailures[ApplyKey(display: display, key: key)]
        {
            return .failed(failure)
        }
        guard let file = finished[key] else {
            return nil
        }
        guard FileManager.default.fileExists(atPath: file.path) else {
            finished[key] = nil
            return nil
        }
        return .baked(file)
    }

    /// Starts the first job when no bake runs, and cancels a running bake
    /// that is not among the jobs any more.
    ///
    /// A cancelled bake still ends before the next one starts: ImageIO's
    /// final encode cannot be stopped.
    ///
    /// - Parameter jobs: The bakes the latest pass wants, in display order.
    func run(_ jobs: [BakeJob]) {
        if let running, !jobs.contains(where: { $0.key == running.key }) {
            running.task.cancel()
        }
        guard running == nil, !isStopped, let job = jobs.first else {
            return
        }
        guard !job.original.url.isInside(baker.cacheDirectory) else {
            // The ledger never records the app's output as an original; this
            // guards against baking a baked file all the same.
            failures[job.key] = .failed("The wallpaper is one of the app's own baked files.")
            didFinish?()
            return
        }
        let baker = self.baker
        let fileAccess = self.fileAccess
        let task = Task { [weak self] in
            let result: Result<BakedWallpaper, any Error>
            var version: FileVersion?
            do {
                let original = job.original
                let baked = try await fileAccess.withReadAccess(to: original.url, bookmark: original.bookmark) {
                    version = FileVersion(of: $0)
                    return try await baker.bake($0, with: job.key.parameters, variant: job.key.variant)
                }
                result = .success(baked)
            } catch {
                result = .failure(error)
            }
            self?.finish(job, result, version: version)
        }
        running = Running(key: job.key, task: task)
    }

    /// Remembers that setting a finished bake failed on a display, so later
    /// passes do not try again.
    ///
    /// - Parameters:
    ///   - reason: Why it failed.
    ///   - key: The bake.
    ///   - display: The display.
    func rememberApplyFailure(_ reason: OverlayOnlyReason, for key: BakeKey, on display: DisplayID) {
        applyFailures[ApplyKey(display: display, key: key)] = reason
    }

    /// Forgets failures, so the next pass tries again.
    ///
    /// A failure that comes from the file itself (its format, or a frame
    /// that does not decode) stays until the file's size or modification
    /// date changes: another try would fail the same way, and a bake can
    /// take seconds. The file is looked at with the access its bookmark
    /// grants.
    func forgetFailures() {
        failures.removeAll()
        applyFailures.removeAll()
        fileFailures = fileFailures.filter { _, failure in
            let original = failure.original
            let now = try? fileAccess.withAccess(to: original.url, bookmark: original.bookmark) {
                FileVersion(of: original.url)
            }
            return failure.version != nil && now == failure.version
        }
    }

    /// Cancels the running bake and ignores all later results.
    func stop() {
        isStopped = true
        running?.task.cancel()
    }

    /// Waits until the running bake, if any, has ended, for tests.
    func waitForRunningBake() async {
        await running?.task.value
    }

    private func finish(_ job: BakeJob, _ result: Result<BakedWallpaper, any Error>, version: FileVersion?) {
        running = nil
        guard !isStopped else {
            return
        }
        switch result {
        case .success(let baked):
            finished[job.key] = baked.url
        case .failure(let error) where error is CancellationError:
            break
        case .failure(let error):
            logger.error("Could not bake a wallpaper: \(error, privacy: .private)")
            let reason = OverlayOnlyReason(error, original: job.original.url)
            if (error as? WallpaperProcessingError)?.comesFromTheFile == true {
                fileFailures[job.key.variant] = FileFailure(reason: reason, original: job.original, version: version)
            } else {
                failures[job.key] = reason
            }
        }
        didFinish?()
    }
}

/// What tells one version of a file from the next: its size and
/// modification date.
struct FileVersion: Equatable {
    let size: UInt64?
    let modified: Date?

    /// Reads the version of a file, or fails when it cannot be read.
    ///
    /// `FileManager` rather than `URL.resourceValues`, which caches values
    /// on the URL and would miss a change. Reading the date is a
    /// required-reason API, declared in `Config/PrivacyInfo.xcprivacy`
    /// (`3B52.1`, files the user gave access to).
    ///
    /// - Parameter url: A file URL the app may read.
    init?(of url: URL) {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            return nil
        }
        size = (attributes[.size] as? NSNumber)?.uint64Value
        modified = attributes[.modificationDate] as? Date
    }
}

extension WallpaperProcessingError {
    /// Whether the error comes from the file itself, so another try fails
    /// the same way until the file changes: a format the baker does not
    /// support, data that is not an image, or a frame that does not
    /// decode.
    fileprivate var comesFromTheFile: Bool {
        switch self {
        case .unsupportedFormat, .notAnImage, .frameNotDecodable:
            true
        case .invalidParameters, .sourceNotFound, .sourceNotReadable, .writeFailed:
            false
        }
    }
}

/// A failed set of one bake on one display.
private struct ApplyKey: Hashable {
    let display: DisplayID
    let key: BakeKey
}

extension OverlayOnlyReason {
    /// The reason for a failed bake or set.
    ///
    /// - Parameters:
    ///   - error: The error.
    ///   - original: The user's wallpaper file.
    init(_ error: any Error, original: URL) {
        switch error as? WallpaperProcessingError {
        case .unsupportedFormat?, .notAnImage?, .frameNotDecodable?:
            self = .unsupportedFile(original)
        case .sourceNotReadable?:
            self = .needsFileAccess(original)
        default:
            self = .failed(describe(error))
        }
    }
}

/// A sentence for an error, for the status and the logs.
func describe(_ error: any Error) -> String {
    (error as? any LocalizedError)?.errorDescription ?? String(describing: error)
}
