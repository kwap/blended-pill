// The AppKit edge of WallpaperService: the only file that touches
// NSWorkspace and NSScreen. Tests never create SystemDesktopImages, so they
// never change the real wallpaper; the option conversion below is tested on
// its own.

import AppKit
import DisplayGeometry

/// The wallpaper of each attached display, through `NSWorkspace`.
///
/// Every call acts on the display's current Space only, which is all the
/// public API offers.
@MainActor
public struct SystemDesktopImages: DesktopImageProviding {
    /// Creates the live implementation.
    public init() {}

    /// The displays in `NSScreen.screens` that have a display ID.
    public var connectedDisplays: [DisplayID] {
        NSScreen.screens.compactMap(\.displayIdentifier)
    }

    /// Returns `desktopImageURL(for:)` and `desktopImageOptions(for:)` of the display's screen.
    ///
    /// - Parameter display: An attached display.
    /// - Returns: The wallpaper URL, if any, and its options.
    /// - Throws: ``WallpaperServiceError/displayNotConnected(_:)`` when no
    ///   screen has this display ID.
    public func desktopImage(for display: DisplayID) throws -> DesktopImage {
        let screen = try screen(for: display)
        let workspace = NSWorkspace.shared
        return DesktopImage(
            url: workspace.desktopImageURL(for: screen),
            options: WallpaperOptions(workspace.desktopImageOptions(for: screen) ?? [:])
        )
    }

    /// Calls `setDesktopImageURL(_:for:options:)` for the display's screen.
    ///
    /// - Parameters:
    ///   - url: A file URL.
    ///   - options: The options to pass.
    ///   - display: An attached display.
    /// - Throws: ``WallpaperServiceError/displayNotConnected(_:)``, or the
    ///   error `NSWorkspace` reports.
    public func setDesktopImage(_ url: URL, options: WallpaperOptions, for display: DisplayID) throws {
        try NSWorkspace.shared.setDesktopImageURL(url, for: try screen(for: display), options: options.dictionary)
    }

    private func screen(for display: DisplayID) throws -> NSScreen {
        guard let screen = NSScreen.screens.first(where: { $0.displayIdentifier == display }) else {
            throw WallpaperServiceError.displayNotConnected(display)
        }
        return screen
    }
}

extension NSScreen {
    /// The stable ID of the screen's display, or `nil` when it has no display ID.
    fileprivate var displayIdentifier: DisplayID? {
        cgDirectDisplayID.map { DisplayID(displayID: $0) }
    }
}

extension WallpaperOptions {
    /// Copies the documented keys from an `NSWorkspace` options dictionary.
    ///
    /// Other keys are dropped: the setter documents only these three. A fill
    /// color that does not convert to calibrated RGB is dropped too, because
    /// the system does not support it either.
    ///
    /// - Parameter dictionary: The result of `desktopImageOptions(for:)`.
    init(_ dictionary: [NSWorkspace.DesktopImageOptionKey: Any]) {
        self.init(
            imageScaling: (dictionary[.imageScaling] as? NSNumber)?.uintValue,
            allowClipping: (dictionary[.allowClipping] as? NSNumber)?.boolValue,
            fillColor: (dictionary[.fillColor] as? NSColor).flatMap(RGBColor.init)
        )
    }

    /// The options as an `NSWorkspace` options dictionary, with only the keys that have a value.
    var dictionary: [NSWorkspace.DesktopImageOptionKey: Any] {
        var dictionary: [NSWorkspace.DesktopImageOptionKey: Any] = [:]
        if let imageScaling {
            dictionary[.imageScaling] = NSNumber(value: imageScaling)
        }
        if let allowClipping {
            dictionary[.allowClipping] = NSNumber(value: allowClipping)
        }
        if let fillColor {
            dictionary[.fillColor] = fillColor.color
        }
        return dictionary
    }
}

extension RGBColor {
    /// Converts a color to calibrated RGB, or fails when it does not convert.
    ///
    /// - Parameter color: Any color, for example a fill color from the system.
    init?(_ color: NSColor) {
        guard let rgb = color.usingColorSpace(.genericRGB) else {
            return nil
        }
        self.init(red: Double(rgb.redComponent), green: Double(rgb.greenComponent), blue: Double(rgb.blueComponent))
    }

    /// The color as an opaque calibrated RGB `NSColor`.
    var color: NSColor {
        NSColor(calibratedRed: red, green: green, blue: blue, alpha: 1)
    }
}
