import CoreGraphics
import Foundation

/// One display as the live check sees it.
public struct DisplayInfo: Equatable, Sendable {
    /// The `CGDirectDisplayID`, used in evidence file names.
    public var id: UInt32
    /// The display's name.
    public var name: String
    /// The display's bounds in global points, origin at the top left of the
    /// main display, as `CGDisplayBounds` and `screencapture -R` use them.
    public var bounds: CGRect
    /// The menu bar height in points; 0 when the menu bar is hidden.
    public var menuBarHeight: Double
    /// The camera housing's span in points from the display's left edge.
    public var island: ClosedRange<Double>?
    /// Whether the display has a camera housing.
    public var hasCameraHousing: Bool

    /// Creates a display description.
    ///
    /// - Parameters:
    ///   - id: The `CGDirectDisplayID`.
    ///   - name: The display's name.
    ///   - bounds: The bounds in global top-left points.
    ///   - menuBarHeight: The menu bar height in points; 0 when hidden.
    ///   - island: The housing span in points from the left edge, if any.
    ///   - hasCameraHousing: Whether the display has a camera housing.
    public init(
        id: UInt32,
        name: String,
        bounds: CGRect,
        menuBarHeight: Double,
        island: ClosedRange<Double>?,
        hasCameraHousing: Bool
    ) {
        self.id = id
        self.name = name
        self.bounds = bounds
        self.menuBarHeight = menuBarHeight
        self.island = island
        self.hasCameraHousing = hasCameraHousing
    }
}

/// The parts of the system the live check uses, so tests can replace them.
@MainActor
public protocol ScreenSystem {
    /// Whether this process may record the screen (Screen Recording permission).
    func canRecordScreen() -> Bool
    /// Whether the lock screen is showing.
    func isScreenLocked() -> Bool
    /// The attached displays.
    func displays() -> [DisplayInfo]
    /// Captures a rectangle of the screen as a PNG file.
    ///
    /// - Parameters:
    ///   - rect: The rectangle in global top-left points, whole numbers.
    ///   - url: Where to write the PNG.
    /// - Throws: An error describing why the capture failed.
    func capture(_ rect: CGRect, to url: URL) throws
}

/// The exit statuses of `verify-menubar`.
public enum VerifyStatus: Int32, Sendable {
    /// Every check passed.
    case pass = 0
    /// A check failed.
    case fail = 1
    /// Nothing could be checked: locked screen, missing permission, no
    /// display, unreadable image.
    case cannotCheck = 2
    /// The arguments are wrong.
    case usage = 64
}

/// The `verify-menubar` command: parses arguments, captures or reads the
/// images, checks them and reports PASS or FAIL.
@MainActor
public struct VerifyCommand {
    /// The usage text.
    public static let usage = """
        usage: verify-menubar [--all] [--fillet-radius PT] [--menu-bar-height PT] [--out DIR]
               verify-menubar --image PNG --menu-bar-height PT [--scale N] [--island MIN-MAX] [--fillet-radius PT]

        Captures the top of each display with a camera housing (screencapture -x -R) and checks:
          strip    the menu bar is #000000 apart from menu titles, status items and the island
          corners  the inner \(innerCorner) pt of each corner fillet below it, next to the screen corner, is dark;
                   the rest is measured but not checked, as a maximized window's corner may cover it
          text     the menu titles are light, with a contrast of at least 4.5:1
        Prints PASS or FAIL and keeps the captures and the report in DIR/<time>/ (never commit them).

          --all                  check every display, not only those with a camera housing
          --fillet-radius PT     corner fillet radius in points (default 28; 0 skips the corner check)
          --menu-bar-height PT   menu bar height in points (default: measured; required with --image)
          --out DIR              evidence directory (Tools/verify-menubar passes build/verify)
          --image PNG            check an existing capture of the top of one display instead
          --scale N              pixels per point of the image (default 2)
          --island MIN-MAX       camera housing span in points from the left edge, e.g. 838.5-897.5

        Exit status: 0 PASS, 1 FAIL, 2 cannot check (locked screen, no permission, bad image), 64 usage.
        """

    /// ``Limits/innerCornerRadius`` for the usage text.
    private static let innerCorner = number(Limits.innerCornerRadius)

    /// Points captured below the fillets, so the end of the black shows.
    static let captureMargin = 10.0

    private let system: any ScreenSystem
    private let standardOutput: (String) -> Void
    private let standardError: (String) -> Void
    private let now: () -> Date

    /// Creates the command.
    ///
    /// - Parameters:
    ///   - system: The live system, or a fake in tests.
    ///   - standardOutput: Receives report lines.
    ///   - standardError: Receives error and usage messages.
    ///   - now: The clock that names the evidence directory.
    public init(
        system: any ScreenSystem,
        standardOutput: @escaping (String) -> Void,
        standardError: @escaping (String) -> Void,
        now: @escaping () -> Date = Date.init
    ) {
        self.system = system
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.now = now
    }

    /// Runs the command.
    ///
    /// - Parameter arguments: The arguments without the program name.
    /// - Returns: The exit status.
    public func run(_ arguments: [String]) -> VerifyStatus {
        let options: Options
        do {
            options = try Options(arguments)
        } catch {
            standardError("verify-menubar: \(error.message)\n\n\(Self.usage)")
            return .usage
        }
        if options.help {
            standardOutput(Self.usage)
            return .pass
        }
        do {
            let passed = try options.image != nil ? checkImage(options) : checkScreens(options)
            standardOutput(passed ? "PASS" : "FAIL")
            return passed ? .pass : .fail
        } catch {
            standardError("verify-menubar: \(error.message)")
            return .cannotCheck
        }
    }

    // MARK: - Modes

    private func checkImage(_ options: Options) throws(CommandError) -> Bool {
        guard let path = options.image, let menuBarHeight = options.menuBarHeight else {
            throw CommandError("--image needs a path and --menu-bar-height")
        }
        let layout = CaptureLayout(
            scale: options.scale ?? 2,
            menuBarHeight: menuBarHeight,
            island: options.island,
            filletRadius: options.filletRadius
        )
        let url = URL(fileURLWithPath: path)
        let result = try check(readImage(url), title: url.lastPathComponent, layout: layout)
        result.lines.forEach(standardOutput)
        return result.passed
    }

    private func checkScreens(_ options: Options) throws(CommandError) -> Bool {
        guard system.canRecordScreen() else {
            throw CommandError(
                "Screen Recording permission is missing for the app that runs this tool (your terminal). "
                    + "Grant it in System Settings > Privacy & Security > Screen & System Audio Recording, "
                    + "then rerun."
            )
        }
        guard !system.isScreenLocked() else {
            throw Self.lockedError
        }
        let displays = system.displays().filter { options.allDisplays || $0.hasCameraHousing }
        guard !displays.isEmpty else {
            throw CommandError("no display with a camera housing; pass --all to check every display")
        }
        let menuBarHeights = displays.map { options.menuBarHeight ?? $0.menuBarHeight }
        if let hidden = zip(displays, menuBarHeights).first(where: { $0.1 <= 0 })?.0 {
            throw CommandError("the menu bar of \(hidden.name) is hidden; show it or pass --menu-bar-height")
        }
        let directory = try evidenceDirectory(options)
        var report: [String] = []
        var passed = true
        for (display, menuBarHeight) in zip(displays, menuBarHeights) {
            let result = try checkDisplay(
                display,
                menuBarHeight: menuBarHeight,
                filletRadius: options.filletRadius,
                directory: directory
            )
            result.lines.forEach(standardOutput)
            report += result.lines
            passed = passed && result.passed
        }
        report.append(passed ? "PASS" : "FAIL")
        do {
            try (report.joined(separator: "\n") + "\n").write(
                to: directory.appendingPathComponent("report.txt"),
                atomically: true,
                encoding: .utf8
            )
        } catch {
            throw CommandError("cannot write the report in \(directory.path): \(error)")
        }
        standardOutput("evidence: \(directory.path)")
        return passed
    }

    /// Captures the top of one display into `directory` and checks it.
    private func checkDisplay(
        _ display: DisplayInfo,
        menuBarHeight: Double,
        filletRadius: Double,
        directory: URL
    ) throws(CommandError) -> (lines: [String], passed: Bool) {
        let wanted = menuBarHeight + filletRadius + Self.captureMargin
        let rect = CGRect(
            x: display.bounds.minX,
            y: display.bounds.minY,
            width: display.bounds.width,
            height: min(display.bounds.height, wanted.rounded(.up))
        ).integral
        let url = directory.appendingPathComponent("display-\(display.id).png")
        do {
            try system.capture(rect, to: url)
        } catch {
            throw system.isScreenLocked()
                ? Self.lockedError
                : CommandError("capturing \(display.name) failed: \(error)")
        }
        // The capture's own width gives its scale, in case it differs from the backing scale.
        let image = try readImage(url)
        let layout = CaptureLayout(
            scale: Double(image.width) / display.bounds.width,
            menuBarHeight: menuBarHeight,
            island: display.island,
            filletRadius: filletRadius
        )
        let result = try check(image, title: "\(display.name) (display \(display.id))", layout: layout)
        return (result.lines + ["  recheck  \(recheckCommand(url, layout: layout))"], result.passed)
    }

    // MARK: - Helpers

    private static let lockedError = CommandError("the screen is locked; unlock it and rerun")

    /// Checks one image; the lines are a header and one line per check.
    private func check(
        _ image: RGBAImage,
        title: String,
        layout: CaptureLayout
    ) throws(CommandError) -> (lines: [String], passed: Bool) {
        let analysis: MenuBarAnalysis
        do {
            analysis = try MenuBarAnalysis(image: image, layout: layout)
        } catch {
            throw CommandError("\(title): \(error)")
        }
        let island = layout.island.map { ", island \(number($0.lowerBound))-\(number($0.upperBound)) pt" } ?? ""
        let header =
            "\(title): \(image.width) x \(image.height) px at \(number(layout.scale))x, "
            + "menu bar \(number(layout.menuBarHeight)) pt\(island)"
        return ([header] + analysis.reportLines.map { "  " + $0 }, analysis.passed)
    }

    private func readImage(_ url: URL) throws(CommandError) -> RGBAImage {
        do {
            return try RGBAImage(contentsOf: url)
        } catch {
            throw CommandError("\(error)")
        }
    }

    private func evidenceDirectory(_ options: Options) throws(CommandError) -> URL {
        guard let out = options.out else {
            throw CommandError("no evidence directory; pass --out DIR")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let directory = URL(fileURLWithPath: out).appendingPathComponent(formatter.string(from: now()))
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw CommandError("cannot create \(directory.path): \(error)")
        }
        return directory
    }

    private func recheckCommand(_ url: URL, layout: CaptureLayout) -> String {
        var parts = [
            "Tools/verify-menubar --image '\(url.path)'",
            "--menu-bar-height \(number(layout.menuBarHeight))",
            "--scale \(number(layout.scale))",
        ]
        if let island = layout.island {
            parts.append("--island \(number(island.lowerBound))-\(number(island.upperBound))")
        }
        parts.append("--fillet-radius \(number(layout.filletRadius))")
        return parts.joined(separator: " ")
    }
}

/// A message for the command line.
struct CommandError: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
