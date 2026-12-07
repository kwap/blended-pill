import DisplayGeometry
import Foundation

/// Reads and sets the wallpaper of one display, as `NSWorkspace` does.
///
/// Like `NSWorkspace`, both calls act on the display's current Space only.
/// The live implementation is ``SystemDesktopImages``; tests use a fake, so
/// they never change the real wallpaper.
@MainActor
public protocol DesktopImageProviding {
    /// The displays attached now.
    var connectedDisplays: [DisplayID] { get }

    /// Returns the wallpaper on the display's current Space.
    ///
    /// - Parameter display: An attached display.
    /// - Returns: The wallpaper URL, if any, and its options.
    /// - Throws: ``WallpaperServiceError/displayNotConnected(_:)`` when the
    ///   display is not attached.
    func desktopImage(for display: DisplayID) throws -> DesktopImage

    /// Sets the wallpaper on the display's current Space.
    ///
    /// - Parameters:
    ///   - url: A file URL.
    ///   - options: How the image is scaled and what fills the space around it.
    ///   - display: An attached display.
    /// - Throws: ``WallpaperServiceError/displayNotConnected(_:)`` when the
    ///   display is not attached, or the system's error.
    func setDesktopImage(_ url: URL, options: WallpaperOptions, for display: DisplayID) throws
}

/// A display's wallpaper as the system reports it.
public struct DesktopImage: Sendable, Equatable {
    /// The wallpaper file, or `nil` when the system reports none.
    ///
    /// For a choice that is not a file (a solid color, likely Apple's video
    /// wallpapers) the system reports a placeholder file instead.
    public var url: URL?
    /// How the image is scaled.
    public var options: WallpaperOptions

    /// Creates a wallpaper description.
    ///
    /// - Parameters:
    ///   - url: The wallpaper file, if any.
    ///   - options: How the image is scaled.
    public init(url: URL?, options: WallpaperOptions = WallpaperOptions()) {
        self.url = url
        self.options = options
    }
}

// The three fields mirror the presence of the three option keys, so a
// missing key stays missing when the options are set back. That is why
// allowClipping is an optional Bool: nil means "key absent".
// swiftlint:disable discouraged_optional_boolean

/// The `NSWorkspace` desktop image options, as plain values.
///
/// Each field is `nil` when the system reported no value for its key. These
/// are the only keys the public API documents.
public struct WallpaperOptions: Codable, Sendable, Equatable {
    /// The `NSImageScaling` raw value; the system default is proportionally up or down.
    public var imageScaling: UInt?
    /// Whether proportional scaling may clip the image; the system default is `false`.
    public var allowClipping: Bool?
    /// The color around an image that does not fill the screen.
    public var fillColor: RGBColor?

    /// Creates options; every value defaults to absent.
    ///
    /// - Parameters:
    ///   - imageScaling: The `NSImageScaling` raw value.
    ///   - allowClipping: Whether proportional scaling may clip.
    ///   - fillColor: The color around the image.
    public init(imageScaling: UInt? = nil, allowClipping: Bool? = nil, fillColor: RGBColor? = nil) {
        self.imageScaling = imageScaling
        self.allowClipping = allowClipping
        self.fillColor = fillColor
    }

    /// Whether the system reported none of the keys.
    ///
    /// `desktopImageOptions(for:)` may return `nil` or an empty dictionary.
    /// That says nothing about the placement, so do not read it as the
    /// defaults, which mean Fit to Screen: use recorded options instead
    /// when there are any.
    public var isEmpty: Bool {
        imageScaling == nil && allowClipping == nil && fillColor == nil
    }
}

// swiftlint:enable discouraged_optional_boolean

/// A color as calibrated (generic) RGB components from 0 to 1.
///
/// The desktop image API supports only colors that convert to calibrated
/// RGB and ignores alpha, so these components carry all of it.
public struct RGBColor: Codable, Sendable, Equatable {
    /// The red component.
    public var red: Double
    /// The green component.
    public var green: Double
    /// The blue component.
    public var blue: Double

    /// Creates a color from calibrated RGB components.
    ///
    /// - Parameters:
    ///   - red: The red component.
    ///   - green: The green component.
    ///   - blue: The blue component.
    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}
