// WallpaperProcessing: ImageIO and CoreGraphics only. Reads static and
// dynamic wallpapers (JPEG, PNG, HEIC), paints the black strip and the
// concave corner fillets into every frame in the frame's own color space and
// bit depth, and writes the result with the frame count, primary index and
// metadata (including the apple_desktop XMP) unchanged. Output is cached by
// source content hash, parameters and an optional caller variant in a
// directory the caller chooses.
// No AppKit and no file-system policy: callers pass URLs and pixel sizes.
//
// Entry point: `WallpaperBaker`. See docs/ARCHITECTURE.md and ADR 0001.

/// Fixed choices of the baking process.
///
/// Changing any of them changes the output, so it also bumps
/// ``formatVersion`` to invalidate cached files.
enum BakeConstants {
    /// Lossy compression quality for HEIC and JPEG output (ADR 0001).
    static let compressionQuality = 0.9

    /// The version in every cache file name.
    ///
    /// Bump it when the output for the same input and parameters changes.
    /// Version 2 aligns the black per format (``WallpaperFormat/codingBlockSize``).
    static let formatVersion = 2
}
