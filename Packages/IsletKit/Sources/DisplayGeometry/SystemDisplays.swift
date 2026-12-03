// The AppKit edge of DisplayGeometry: the only file that touches NSScreen,
// NSApplication and the display services. Everything here copies system
// values into plain types; the rules live in DisplaySnapshot and
// BlackoutShape, where tests reach them without a window server.

import AppKit

/// Reads the live screens from AppKit.
@MainActor
public struct SystemDisplays: DisplayProviding {
    /// Creates the live display reader.
    public init() {}

    /// Returns the current screens, their Spaces mode and the app's menu bar height.
    ///
    /// Call it again after `NSApplication.didChangeScreenParametersNotification`,
    /// and only once `NSApplication` exists. Before that, AppKit reports
    /// `screensHaveSeparateSpaces` as false and there is no main menu
    /// (seen on macOS 27.2.1). Screens without a display ID are left out.
    public func snapshot() -> DisplaySnapshot {
        DisplaySnapshot(
            screens: NSScreen.screens.compactMap { ScreenMetrics(screen: $0) },
            screensHaveSeparateSpaces: NSScreen.screensHaveSeparateSpaces,
            reportedMenuBarHeight: NSApp?.mainMenu.map { Double($0.menuBarHeight) }
        )
    }
}

extension ScreenMetrics {
    /// Copies what `NSScreen` reports for one screen.
    ///
    /// Fails when the screen has no display ID: an ID lookup with
    /// `kCGNullDirectDisplay` would return the main display's UUID.
    ///
    /// - Parameter screen: A screen from `NSScreen.screens`.
    @MainActor
    init?(screen: NSScreen) {
        guard let displayID = screen.cgDirectDisplayID else {
            return nil
        }
        self.init(
            id: DisplayID(displayID: displayID),
            frame: screen.frame,
            visibleFrame: screen.visibleFrame,
            backingScaleFactor: Double(screen.backingScaleFactor),
            safeAreaTop: Double(screen.safeAreaInsets.top),
            auxiliaryTopLeftArea: screen.auxiliaryTopLeftArea,
            auxiliaryTopRightArea: screen.auxiliaryTopRightArea,
            name: screen.localizedName
        )
    }
}

extension DisplayID {
    /// The stable identifier of an attached display.
    ///
    /// Uses the display's ColorSync UUID (`CGDisplayCreateUUIDFromDisplayID`).
    /// If the system returns none, falls back to the display's vendor, model
    /// and serial numbers. The fallback can collide: two identical displays
    /// without serial numbers get the same ID.
    ///
    /// - Parameter displayID: The display's current `CGDirectDisplayID`.
    public init(displayID: CGDirectDisplayID) {
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
            let text = CFUUIDCreateString(nil, uuid) as String?
        {
            self.init(rawValue: text)
        } else {
            let vendor = CGDisplayVendorNumber(displayID)
            let model = CGDisplayModelNumber(displayID)
            let serial = CGDisplaySerialNumber(displayID)
            self.init(rawValue: "display-\(vendor)-\(model)-\(serial)")
        }
    }
}
