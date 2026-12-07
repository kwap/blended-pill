import Foundation
import UniformTypeIdentifiers

/// What a display's wallpaper is, and so whether the app may replace it.
///
/// Only ``image`` is replaced: a plain image file the app can read, which the
/// public API can set back exactly. Every other kind gets the overlay only.
/// See ADR 0001, decision 5.
public enum WallpaperKind: String, Sendable, Equatable, CaseIterable {
    /// A plain image file the app can read. The only kind that is replaced.
    case image
    /// One of the app's own processed files: a replacement it set earlier.
    case processed
    /// Not the real choice: no URL, a URL that is not a file, or the system's
    /// placeholder (`DefaultDesktop.heic`), which it reports for solid colors
    /// and other choices that are not files.
    case placeholder
    /// An Apple wallpaper, for example a dynamic one downloaded to
    /// `com.apple.mobileAssetDesktop` or any file under `/System`. The URL
    /// does not carry the chosen style (Light, Dark, Dynamic), and the
    /// sandbox cannot read the downloads.
    case systemAsset
    /// A movie file.
    case video
    /// A file that is neither an image nor a movie, or a folder.
    case unsupported
    /// A file the app cannot read: missing, or outside the sandbox without
    /// access.
    case unreadable

    /// Classifies a file by its path alone, without touching it.
    ///
    /// - Parameter url: A file URL.
    /// - Returns: The kind, or `nil` for an image file outside the system's
    ///   folders, whose kind depends on whether the app can read it.
    static func byPath(of url: URL) -> WallpaperKind? {
        let paths = [url.standardizedFileURL.path, url.standardizedFileURL.resolvingSymlinksInPath().path]
        if paths.contains(where: isPlaceholder) {
            return .placeholder
        }
        let type = UTType(filenameExtension: url.pathExtension)
        if type?.conforms(to: .movie) == true {
            return .video
        }
        if paths.contains(where: isSystemAsset) || url.pathExtension.lowercased() == "madesktop" {
            return .systemAsset
        }
        if type?.conforms(to: .image) != true {
            return .unsupported
        }
        return nil
    }

    /// Whether a path is the placeholder the system reports for a choice
    /// that is not a file.
    ///
    /// `DefaultDesktop.heic` is a symlink into `Wallpapers/.default`
    /// (measured on macOS 27.2.1).
    private static func isPlaceholder(_ path: String) -> Bool {
        path.hasPrefix("/System/Library/Wallpapers/.default/")
            || (path.hasPrefix("/System/") && (path as NSString).lastPathComponent.hasPrefix("DefaultDesktop"))
    }

    /// Whether a path belongs to Apple's own wallpapers.
    ///
    /// Everything under `/System` counts (except the data volume mount
    /// point), as do the folders where the system downloads wallpapers and
    /// aerials.
    private static func isSystemAsset(_ path: String) -> Bool {
        let assetFolders = ["/com.apple.mobileAssetDesktop/", "/com_apple_MobileAsset_", "/com.apple.idleassetsd/"]
        return (path.hasPrefix("/System/") && !path.hasPrefix("/System/Volumes/"))
            || assetFolders.contains { path.contains($0) }
    }
}

/// A file URL's path, standardized and with symlinks resolved, worked out
/// once.
///
/// Resolving symlinks reads the file system. Keep one of these for a path
/// that is compared often, such as a ledger entry's processed file.
struct FilePaths {
    /// The standardized path.
    let standardized: String
    /// The standardized path with symlinks resolved.
    let resolved: String

    /// Works out both paths of a file URL.
    ///
    /// - Parameter url: A file URL.
    init(_ url: URL) {
        let standardizedURL = url.standardizedFileURL
        standardized = standardizedURL.path
        resolved = standardizedURL.resolvingSymlinksInPath().path
    }

    /// Whether both name the same file, as `URL.isSameFile(as:)` decides.
    func isSameFile(as other: FilePaths) -> Bool {
        standardized == other.standardized || resolved == other.resolved
    }
}

extension URL {
    /// Whether two file URLs name the same file, comparing standardized
    /// paths and paths with symlinks resolved.
    func isSameFile(as other: URL) -> Bool {
        standardizedFileURL.path == other.standardizedFileURL.path
            || standardizedFileURL.resolvingSymlinksInPath().path
                == other.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Whether this file URL lies inside a folder, at any depth.
    func isInside(_ folder: URL) -> Bool {
        let files = [standardizedFileURL, standardizedFileURL.resolvingSymlinksInPath()].map(\.pathComponents)
        let folders = [folder.standardizedFileURL, folder.standardizedFileURL.resolvingSymlinksInPath()]
            .map(\.pathComponents)
        return files.contains { file in
            folders.contains { file.count > $0.count && file.starts(with: $0) }
        }
    }

    /// Whether this is a regular file the process can read now.
    var isReadableRegularFile: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && !isDirectory.boolValue
            && FileManager.default.isReadableFile(atPath: path)
    }
}
