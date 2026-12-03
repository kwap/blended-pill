import Foundation

/// Bakes a black menu bar strip and concave corner fillets into wallpapers,
/// and caches the results.
///
/// The baker reads JPEG, PNG and HEIC files, static or dynamic. Every frame
/// gets the black shapes; everything else is kept: the format, the frame
/// count, the primary frame, each frame's color space, bit depth,
/// orientation and metadata, including the `apple_desktop` XMP (`solar`,
/// `h24`, `apr`) that makes a HEIC dynamic. Lossy formats are re-encoded at
/// quality 0.9; PNG stays lossless.
///
/// Results are cached in ``cacheDirectory`` under a name made of the
/// source's SHA-256, the parameters and an optional variant, so a repeated
/// bake returns the cached file without decoding anything. The variant
/// keeps apart outputs that must not share a file even though their
/// content is the same, for example the same picture saved under two
/// names. Files appear in the cache atomically: a reader never sees a
/// partial file. The baker never deletes cache entries; pruning is the
/// caller's job.
///
/// Baking runs off the main actor. Its memory use stays at a few decoded
/// frames however many frames the file has (measured: 324 MB peak for 16
/// frames of 6016 x 3384 px).
///
/// Disk: every composited frame is spooled to a raw file, and all of them
/// stay until the output is encoded. A frame takes 4 bytes per pixel at
/// 8 bits per channel and 8 bytes when deeper (gray: 1 or 2), so 16 frames
/// of 6016 x 3384 px at 8 bits need 1.3 GB, plus the output file. The spool
/// files sit in a scratch folder on the cache directory's volume, from
/// `FileManager`'s `itemReplacementDirectory`. On the startup volume that
/// is the process's temporary folder, `$TMPDIR/TemporaryItems`, which in
/// the App Sandbox lies inside the app's container. `bake` removes the
/// folder before it returns or throws. If the process dies first, the
/// folder stays; whether the system removes it later is not verified.
///
/// Cancellation is checked before hashing, before each frame and before
/// the final encode. ImageIO encodes all frames when it finalizes the
/// file, and that step cannot be interrupted, so a bake cancelled during it
/// finishes the encode (0.9 s of 1.9 s for 16 frames of 6016 x 3384 px on
/// an M5 Pro), caches the result and returns it.
///
/// In the App Sandbox the caller must hold access to the source (for
/// example a started security-scoped bookmark) for the duration of the
/// call.
public struct WallpaperBaker: Sendable {
    /// The folder that holds baked wallpapers, created when needed.
    public let cacheDirectory: URL

    /// Creates a baker that caches its output in `cacheDirectory`.
    ///
    /// - Parameter cacheDirectory: A folder the process can write, for
    ///   example inside the app container's Application Support folder.
    public init(cacheDirectory: URL) {
        self.cacheDirectory = cacheDirectory
    }

    /// Returns a copy of the wallpaper at `source` with the black strip and
    /// fillets of `parameters`, from the cache when it is already there.
    ///
    /// - Parameters:
    ///   - source: A local JPEG, PNG or HEIC file.
    ///   - parameters: The target screen and the shapes to paint, in screen
    ///     pixels.
    ///   - variant: Extra text for the cache file name, or `nil` for none:
    ///     1 to 64 ASCII letters, digits and hyphens. Bakes of the same
    ///     content and parameters with different variants get different
    ///     files.
    /// - Returns: The baked file in the cache directory.
    /// - Throws: ``WallpaperProcessingError`` for bad parameters or variant,
    ///   a missing or unreadable source, unsupported or damaged data, or a
    ///   failed write; `CancellationError` when the task is cancelled before
    ///   the final encode starts. Nothing is left in the cache after an
    ///   error.
    @concurrent
    public func bake(
        _ source: URL,
        with parameters: BakeParameters,
        variant: String? = nil
    ) async throws -> BakedWallpaper {
        try parameters.validate()
        try Self.validate(variant: variant)
        try Self.checkReadable(source)
        let wallpaper = try SourceWallpaper(url: source)
        try Task.checkCancellation()
        let digest = try ContentDigest.sha256(of: source)
        let output = cacheDirectory.appendingPathComponent(
            Self.cacheFileName(digest: digest, parameters: parameters, variant: variant, format: wallpaper.format)
        )
        if FileManager.default.fileExists(atPath: output.path(percentEncoded: false)) {
            return BakedWallpaper(url: output, wasCached: true)
        }

        let work = try makeWorkDirectory()
        defer { try? FileManager.default.removeItem(at: work) }
        let partial = work.appendingPathComponent("output.\(wallpaper.format.fileExtension)")
        try WallpaperRewriter.write(wallpaper, parameters: parameters, to: partial, spoolDirectory: work)
        try Self.move(partial, to: output)
        return BakedWallpaper(url: output, wasCached: false)
    }

    /// The cache file name for a source digest, parameters, variant and format.
    static func cacheFileName(
        digest: String,
        parameters: BakeParameters,
        variant: String? = nil,
        format: WallpaperFormat
    ) -> String {
        let screen = "\(parameters.screenWidth)x\(parameters.screenHeight)"
        let shape = "s\(parameters.stripHeight)-r\(parameters.filletRadius)-m\(parameters.safetyMargin)"
        let suffix = variant.map { "-\($0)" } ?? ""
        return "\(digest)-\(screen)-\(shape)-v\(BakeConstants.formatVersion)\(suffix).\(format.fileExtension)"
    }

    /// Throws ``WallpaperProcessingError/invalidParameters(_:)`` unless the
    /// variant is `nil` or safe in a file name.
    private static func validate(variant: String?) throws(WallpaperProcessingError) {
        guard let variant else {
            return
        }
        let allowed = variant.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || scalar == "-")
        }
        guard allowed, (1...64).contains(variant.count) else {
            throw .invalidParameters("variant must be 1 to 64 ASCII letters, digits or hyphens, got \"\(variant)\"")
        }
    }

    private static func checkReadable(_ url: URL) throws(WallpaperProcessingError) {
        let path = url.path(percentEncoded: false)
        var isDirectory: ObjCBool = false
        guard url.isFileURL, FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            throw .sourceNotFound(url)
        }
        guard !isDirectory.boolValue else {
            throw .notAnImage(url)
        }
        guard FileManager.default.isReadableFile(atPath: path) else {
            throw .sourceNotReadable(url)
        }
    }

    /// Creates the cache directory if needed, and a scratch folder on the
    /// same volume.
    ///
    /// The finished file can then be moved into the cache atomically.
    /// `bake` removes the scratch folder when it ends; this module does not
    /// rely on the system to remove one left by a crash.
    private func makeWorkDirectory() throws(WallpaperProcessingError) -> URL {
        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            return try FileManager.default.url(
                for: .itemReplacementDirectory,
                in: .userDomainMask,
                appropriateFor: cacheDirectory,
                create: true
            )
        } catch {
            throw .writeFailed("cannot prepare the cache folder \(cacheDirectory.path): \(error.localizedDescription)")
        }
    }

    /// Moves a finished file into the cache.
    ///
    /// `rename(2)` replaces any file of the same name atomically. Two bakes
    /// of the same input race harmlessly: both write the same content.
    private static func move(_ file: URL, to destination: URL) throws(WallpaperProcessingError) {
        guard rename(file.path(percentEncoded: false), destination.path(percentEncoded: false)) == 0 else {
            throw .writeFailed("cannot move the result into the cache: \(String(cString: strerror(errno)))")
        }
    }
}

/// A baked wallpaper in the cache.
public struct BakedWallpaper: Sendable, Hashable {
    /// The baked file in the cache directory, in the source's format.
    public let url: URL

    /// Whether the file was already in the cache, so nothing was processed.
    public let wasCached: Bool

    /// Creates a result, for example for a test double of the baker.
    ///
    /// - Parameters:
    ///   - url: The baked file.
    ///   - wasCached: Whether it came from the cache.
    public init(url: URL, wasCached: Bool) {
        self.url = url
        self.wasCached = wasCached
    }
}
