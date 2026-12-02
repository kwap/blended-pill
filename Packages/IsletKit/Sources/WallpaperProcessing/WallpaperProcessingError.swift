import Foundation

/// Why a wallpaper could not be baked.
public enum WallpaperProcessingError: Error, Equatable, Sendable {
    /// A ``BakeParameters`` value is out of range. The text names it.
    case invalidParameters(String)

    /// No file exists at the source URL.
    case sourceNotFound(URL)

    /// The source exists but cannot be read, for example because the App
    /// Sandbox grants no access to it.
    case sourceNotReadable(URL)

    /// The source is not an image that ImageIO can read: empty, damaged, a
    /// folder, or another kind of file.
    case notAnImage(URL)

    /// The image format is not supported. The text names the format. Only
    /// JPEG, PNG and HEIC are, and JPEG and PNG with one frame only.
    case unsupportedFormat(String)

    /// The frame at this index could not be decoded or composited.
    case frameNotDecodable(index: Int)

    /// Writing the output failed. The text says what failed.
    case writeFailed(String)
}

extension WallpaperProcessingError: LocalizedError {
    /// A sentence that describes the error, for logs and alerts.
    public var errorDescription: String? {
        switch self {
        case .invalidParameters(let reason):
            "Invalid wallpaper parameters: \(reason)."
        case .sourceNotFound(let url):
            "The wallpaper file does not exist: \(url.path)."
        case .sourceNotReadable(let url):
            "The wallpaper file cannot be read: \(url.path)."
        case .notAnImage(let url):
            "The wallpaper file is not a readable image: \(url.path)."
        case .unsupportedFormat(let format):
            "The wallpaper format is not supported: \(format). Use JPEG, PNG or HEIC."
        case .frameNotDecodable(let index):
            "Frame \(index) of the wallpaper could not be decoded."
        case .writeFailed(let reason):
            "The processed wallpaper could not be written: \(reason)."
        }
    }
}
