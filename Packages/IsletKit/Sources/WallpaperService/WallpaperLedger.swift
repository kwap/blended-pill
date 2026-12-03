import DisplayGeometry
import Foundation

/// The wallpaper a processed file replaced, with what it takes to set it back.
public struct OriginalWallpaper: Codable, Sendable, Equatable {
    /// The user's wallpaper file.
    public var url: URL
    /// The options it was shown with.
    public var options: WallpaperOptions
    /// A security-scoped bookmark to the file, kept as opaque bytes and
    /// handed back to ``FileAccessProviding`` when the file is set again.
    public var bookmark: Data?

    /// Creates an original wallpaper record.
    ///
    /// - Parameters:
    ///   - url: The user's wallpaper file.
    ///   - options: The options it was shown with.
    ///   - bookmark: A bookmark to the file, if the app has one.
    public init(url: URL, options: WallpaperOptions, bookmark: Data? = nil) {
        self.url = url
        self.options = options
        self.bookmark = bookmark
    }
}

/// One processed file the app set as a wallpaper, and the original it replaced.
public struct LedgerEntry: Codable, Sendable, Equatable {
    /// The processed file.
    public var processedFile: URL
    /// The wallpaper it replaced.
    public var original: OriginalWallpaper
    /// The displays it was set on.
    ///
    /// A Space can show it on another display later, for example after a
    /// display was unplugged, so restoring does not depend on this list.
    public var displays: Set<DisplayID>

    /// Creates a ledger entry.
    ///
    /// - Parameters:
    ///   - processedFile: The processed file.
    ///   - original: The wallpaper it replaced.
    ///   - displays: The displays it was set on.
    public init(processedFile: URL, original: OriginalWallpaper, displays: Set<DisplayID>) {
        self.processedFile = processedFile
        self.original = original
        self.displays = displays
    }
}

/// Why the ledger from an earlier run could not be used.
public enum LedgerProblem: Sendable, Equatable {
    /// The ledger's bytes were read but do not decode as a ledger. They were
    /// moved to `movedTo`, unchanged, and a new ledger started. Processed
    /// files it recorded can no longer be restored automatically.
    case setAside(movedTo: URL, reason: String)
    /// The ledger could not be read (a file system error), was written by a
    /// newer version of the app, or could not be moved aside. It is left in
    /// place and nothing new is applied until a later launch can read it, so
    /// it is never overwritten.
    case unavailable(reason: String)
}

/// Reads and writes the ledger file.
///
/// The file is JSON with a format version. Writes go to a temporary file in
/// the same folder, which is flushed to permanent storage (`F_FULLFSYNC`),
/// renamed over the ledger, and then the folder is flushed too. A crash
/// leaves either the old or the new ledger, never a partial one.
struct LedgerStore {
    /// The ledger file.
    let url: URL

    /// The version written into every ledger.
    ///
    /// Bump it with any change to what is encoded (``LedgerEntry``,
    /// ``OriginalWallpaper``, `WallpaperOptions`, `RGBColor`, `DisplayID`),
    /// so an older app leaves a newer ledger alone instead of misreading it.
    private static let formatVersion = 1

    private struct Contents: Codable {
        var version: Int
        var entries: [LedgerEntry]
    }

    private struct Header: Decodable {
        var version: Int
    }

    /// Reads the ledger; a missing file is an empty ledger.
    ///
    /// The file is never overwritten or deleted here:
    ///
    /// - When it cannot be read, or its version is not this app's, it stays
    ///   where it is and the result is ``LedgerProblem/unavailable(reason:)``.
    ///   A later launch, or a newer app, may still read it.
    /// - Only bytes that were read and do not decode as a ledger are moved
    ///   aside, so a new ledger can start: ``LedgerProblem/setAside(movedTo:reason:)``.
    ///
    /// - Returns: The entries, and the problem if the file was unusable.
    func load() -> (entries: [LedgerEntry], problem: LedgerProblem?) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return ([], nil)
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            return ([], .unavailable(reason: "not readable: \(error)"))
        }
        let decoder = JSONDecoder()
        if let header = try? decoder.decode(Header.self, from: data), header.version != Self.formatVersion {
            return ([], .unavailable(reason: "ledger version \(header.version), this app reads \(Self.formatVersion)"))
        }
        do {
            return (try decoder.decode(Contents.self, from: data).entries, nil)
        } catch {
            return setAside(reason: "not a ledger: \(error)")
        }
    }

    /// Whether an earlier ledger may have recorded files this one does not
    /// know: ``load()`` set one aside, or ``markLost()`` was called, now or
    /// in an earlier run.
    func mayHaveLostEntries() -> Bool {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)) ?? []
        return names.contains { $0.hasPrefix(setAsidePrefix) || $0 == lostMarkerName }
    }

    /// Leaves a lasting note that the ledger went missing while processed
    /// files existed.
    ///
    /// - Throws: The file system error.
    func markLost() throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: lostMarkerName))
    }

    /// The name of the note left by ``markLost()``.
    private var lostMarkerName: String {
        "\(url.deletingPathExtension().lastPathComponent)-lost"
    }

    /// The start of the name of a set-aside ledger.
    private var setAsidePrefix: String {
        "\(url.deletingPathExtension().lastPathComponent)-unreadable-"
    }

    /// Moves an undecodable ledger to a unique name next to it.
    private func setAside(reason: String) -> (entries: [LedgerEntry], problem: LedgerProblem?) {
        let aside = url.deletingLastPathComponent()
            .appending(path: "\(setAsidePrefix)\(UUID().uuidString).json")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            return ([], .setAside(movedTo: aside, reason: reason))
        } catch {
            return ([], .unavailable(reason: "\(reason); not moved aside: \(error)"))
        }
    }

    /// Replaces the ledger with these entries, durably.
    ///
    /// - Parameter entries: The complete ledger.
    /// - Throws: The file system error. When it comes before the rename, the
    ///   old ledger is unchanged.
    func save(_ entries: [LedgerEntry]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(Contents(version: Self.formatVersion, entries: entries))
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let temporary = folder.appending(path: ".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        guard FileManager.default.createFile(atPath: temporary.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: temporary.path])
        }
        do {
            let handle = try FileHandle(forWritingTo: temporary)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
            // Data.write(options: .atomic) renames but does not flush; the
            // ledger must be on disk before the wallpaper changes.
            try Self.flush(handle.fileDescriptor)
            guard rename(temporary.path, url.path) == 0 else {
                throw Self.posixError()
            }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        try Self.flushFolder(folder)
    }

    /// Flushes a file to permanent storage.
    ///
    /// `fsync` only reaches the drive's cache on macOS; `F_FULLFSYNC` asks
    /// the drive to write it out. Where a file system does not support
    /// `F_FULLFSYNC`, `fsync` is the fallback.
    private static func flush(_ descriptor: Int32) throws {
        if fcntl(descriptor, F_FULLFSYNC) == 0 {
            return
        }
        guard fsync(descriptor) == 0 else {
            throw posixError()
        }
    }

    /// Flushes a folder, so a rename inside it survives a power loss.
    private static func flushFolder(_ folder: URL) throws {
        let descriptor = open(folder.path, O_RDONLY)
        guard descriptor >= 0 else {
            throw posixError()
        }
        defer { close(descriptor) }
        try flush(descriptor)
    }

    private static func posixError() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
