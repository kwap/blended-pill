// WallpaperProcessing: ImageIO and CoreGraphics only. Reads static and
// dynamic HEIC wallpapers, paints the black strip (and corner fills) into
// every frame in the frame's own color space and bit depth, and writes the
// result with the primary index and apple_desktop XMP metadata unchanged.
// No AppKit and no file-system policy: callers pass URLs and pixel sizes.
//
// Empty until the heic-processing backlog item. See docs/ARCHITECTURE.md.
