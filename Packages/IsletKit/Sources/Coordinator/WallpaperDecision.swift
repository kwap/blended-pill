import AppKit
import WallpaperService

/// What to do with the wallpaper of a display that gets the effect.
///
/// Pure rules over the classified wallpaper (ADR 0001, decisions 1, 4, 5):
///
/// - Bake the user's own image, or the original behind one of the app's
///   baked files, when it is shown with "Fill Screen" and the ledger works.
/// - Everything else gets the overlay only, with the reason.
enum WallpaperDecision: Equatable {
    /// Bake this original for the display and set the result.
    case bake(OriginalWallpaper)
    /// Show the overlay only.
    ///
    /// When the display shows one of the app's baked files, its original
    /// is restored with the placement shown now.
    case overlayOnly(OverlayOnlyReason)

    /// Decides for a display's current wallpaper.
    ///
    /// - Parameters:
    ///   - current: The wallpaper on the display's current Space.
    ///   - ledgerUsable: Whether the ledger can record a replacement in this
    ///     run (it is not ``LedgerProblem/unavailable(reason:)``).
    init(_ current: CurrentWallpaper, ledgerUsable: Bool) {
        let url = current.image.url
        switch current.kind {
        case .placeholder, .systemAsset:
            self = .overlayOnly(.systemWallpaper)
        case .video:
            self = .overlayOnly(.video)
        case .unsupported:
            self = .overlayOnly(url.map(OverlayOnlyReason.unsupportedFile) ?? .systemWallpaper)
        case .unreadable:
            self = .overlayOnly(url.map(OverlayOnlyReason.needsFileAccess) ?? .systemWallpaper)
        case .image:
            self = Self.ownImage(current, ledgerUsable: ledgerUsable)
        case .processed:
            self = Self.bakedFile(current, ledgerUsable: ledgerUsable)
        }
    }

    /// The user's own image: bake it if it is shown with Fill Screen.
    private static func ownImage(_ current: CurrentWallpaper, ledgerUsable: Bool) -> Self {
        guard let original = current.original else {
            return overlayOnly(current.image.url.map(OverlayOnlyReason.needsFileAccess) ?? .systemWallpaper)
        }
        if !isFillScreen(original.options) {
            return overlayOnly(.notFillScreen)
        }
        return ledgerUsable ? .bake(original) : overlayOnly(.ledgerUnavailable)
    }

    /// One of the app's baked files: bake its original again for the
    /// current settings (a cheap check when they did not change).
    private static func bakedFile(_ current: CurrentWallpaper, ledgerUsable: Bool) -> Self {
        guard let original = current.original else {
            return overlayOnly(current.image.url.map(OverlayOnlyReason.unknownOriginal) ?? .systemWallpaper)
        }
        // No reported options say nothing about the placement; read as
        // the defaults they would mean Fit to Screen. The recorded one
        // stands, as in the restore.
        let shown = current.image.options.isEmpty ? original.options : current.image.options
        if !isFillScreen(shown) {
            // The user picked another placement while the baked file
            // showed: the restore keeps it.
            return .overlayOnly(.notFillScreen)
        }
        return ledgerUsable ? .bake(original) : overlayOnly(.ledgerUnavailable)
    }

    /// Whether the options are the "Fill Screen" placement: scaled
    /// proportionally (the default) and clipped to fill the screen.
    ///
    /// The baked strip is placed for this placement only. A missing
    /// `allowClipping` means `false` (Fit to Screen), as the API documents.
    ///
    /// - Parameter options: The wallpaper's options.
    /// - Returns: Whether the strip would sit at the top of the screen.
    static func isFillScreen(_ options: WallpaperOptions) -> Bool {
        let scaling = options.imageScaling ?? NSImageScaling.scaleProportionallyUpOrDown.rawValue
        return scaling == NSImageScaling.scaleProportionallyUpOrDown.rawValue && options.allowClipping == true
    }
}
