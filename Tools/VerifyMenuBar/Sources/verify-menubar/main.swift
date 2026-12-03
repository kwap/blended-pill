// The live edge of verify-menubar: the only file that touches NSScreen,
// the window list and screencapture. The checks live in MenuBarCheck.

import AppKit
import MenuBarCheck

/// Reads the displays from AppKit and captures with `screencapture`.
@MainActor
struct LiveScreenSystem: ScreenSystem {
    func canRecordScreen() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Whether `loginwindow` owns on-screen windows above the screen saver level.
    ///
    /// It does while the lock screen shows (layers 2001 and 2004 on macOS
    /// 27.2.1). Owner names and layers need no Screen Recording permission.
    /// A heuristic: the window list is public, but which process draws the
    /// lock screen is not documented.
    func isScreenLocked() -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let screenSaverLevel = Int(CGWindowLevelForKey(.screenSaverWindow))
        return windows.contains { window in
            window[kCGWindowOwnerName as String] as? String == "loginwindow"
                && (window[kCGWindowLayer as String] as? Int ?? 0) > screenSaverLevel
        }
    }

    func displays() -> [DisplayInfo] {
        NSScreen.screens.compactMap { screen in
            guard let id = screen.cgDirectDisplayID else {
                return nil
            }
            let left = screen.auxiliaryTopLeftArea
            let right = screen.auxiliaryTopRightArea
            var island: ClosedRange<Double>?
            if let left, let right, !left.isEmpty, !right.isEmpty, left.maxX < right.minX {
                // The left area starts at the screen's left edge, whatever the coordinate space.
                island = Double(left.maxX - left.minX)...Double(right.minX - left.minX)
            }
            return DisplayInfo(
                id: id,
                name: screen.localizedName,
                bounds: CGDisplayBounds(id),
                menuBarHeight: Double(screen.frame.maxY - screen.visibleFrame.maxY),
                island: island,
                hasCameraHousing: screen.safeAreaInsets.top > 0 || island != nil
            )
        }
    }

    func capture(_ rect: CGRect, to url: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        let region = [rect.minX, rect.minY, rect.width, rect.height].map { String(Int($0)) }.joined(separator: ",")
        process.arguments = ["-x", "-R", region, url.path]
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        // Read before waiting, so a full pipe cannot block the process.
        let message = String(bytes: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: url.path) else {
            throw CaptureError(
                message: "screencapture exited with \(process.terminationStatus): "
                    + message.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
    }
}

/// A failed `screencapture` run.
struct CaptureError: Error, CustomStringConvertible {
    let message: String

    var description: String {
        message
    }
}

let command = VerifyCommand(
    system: LiveScreenSystem(),
    standardOutput: { print($0) },
    standardError: { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }
)
exit(command.run(Array(CommandLine.arguments.dropFirst())).rawValue)
