import CryptoKit
import Foundation
import WallpaperProcessing
import WallpaperService

/// Bakes the black bar into a wallpaper, as ``WallpaperBaker`` does.
///
/// The live implementation is ``WallpaperBaker``; tests use a fake that
/// writes placeholder files.
public protocol WallpaperBaking: Sendable {
    /// The folder the baked files go to.
    ///
    /// The coordinator treats every file in it as the app's own output: it
    /// is the processed directory of the wallpaper ledger.
    var cacheDirectory: URL { get }

    /// Returns the wallpaper at `source` with the black bar baked in.
    ///
    /// - Parameters:
    ///   - source: The original file. The caller holds access to it.
    ///   - parameters: The target screen and shapes, in screen pixels.
    ///   - variant: Text that keeps the output file apart from other
    ///     originals' outputs.
    /// - Returns: The baked file in ``cacheDirectory``.
    /// - Throws: The baker's error, or `CancellationError`.
    func bake(_ source: URL, with parameters: BakeParameters, variant: String?) async throws -> BakedWallpaper
}

extension WallpaperBaker: WallpaperBaking {}

/// Identifies one bake: an original file, its options, and the parameters.
///
/// The ledger maps each baked file to exactly one original and options
/// (ARCHITECTURE, "Wallpaper ledger"). The baker names files by content and
/// parameters, so two copies of a picture, or one picture with two fill
/// colors, would share a file and the second apply would be refused. The
/// ``variant`` adds the original's path and options to the file name.
struct BakeKey: Hashable, Sendable {
    /// 16 hex digits of the SHA-256 of the original's path and options.
    let variant: String
    /// The screen and shapes.
    let parameters: BakeParameters

    /// The key for baking an original with parameters.
    ///
    /// - Parameters:
    ///   - original: The user's wallpaper.
    ///   - parameters: The screen and shapes.
    init(original: OriginalWallpaper, parameters: BakeParameters) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var identity = Data(original.url.standardizedFileURL.path.utf8)
        identity.append(0)
        identity.append((try? encoder.encode(original.options)) ?? Data())
        variant = SHA256.hash(data: identity).prefix(8).map { String(format: "%02x", $0) }.joined()
        self.parameters = parameters
    }
}

/// A bake one pass wants: the key, and the original to read.
struct BakeJob: Equatable {
    /// The bake's identity.
    let key: BakeKey
    /// The original to bake.
    let original: OriginalWallpaper
}
