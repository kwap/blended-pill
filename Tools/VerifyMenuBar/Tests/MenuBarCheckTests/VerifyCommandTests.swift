import CoreGraphics
import Foundation
import MenuBarCheck
import Testing

/// A system with one display with a camera housing (the synthetic one) and
/// an external display without; captures come from ``screen``.
@MainActor
final class FakeSystem: ScreenSystem {
    struct Failure: Error {}

    var recordingAllowed = true
    var locked = false
    var lockedAfterFailedCapture = false
    var captureFails = false
    var screen = SyntheticCapture.blackBar
    var builtIn = DisplayInfo(
        id: 1,
        name: "Built-in",
        bounds: SyntheticCapture.bounds,
        menuBarHeight: 45,
        island: 190...210,
        hasCameraHousing: true
    )
    var external = DisplayInfo(
        id: 7,
        name: "External",
        bounds: CGRect(x: 400, y: 0, width: 400, height: 260),
        menuBarHeight: 45,
        island: nil,
        hasCameraHousing: false
    )
    private(set) var captured: [CGRect] = []

    func canRecordScreen() -> Bool {
        recordingAllowed
    }

    func isScreenLocked() -> Bool {
        locked
    }

    func displays() -> [DisplayInfo] {
        [builtIn, external]
    }

    func capture(_ rect: CGRect, to url: URL) throws {
        captured.append(rect)
        if captureFails {
            locked = lockedAfterFailedCapture
            throw Failure()
        }
        try screen.write(in: url.deletingLastPathComponent(), name: url.lastPathComponent)
    }
}

/// Runs the command and keeps what it printed.
@MainActor
private final class Run {
    var output: [String] = []
    var errors: [String] = []
    let status: VerifyStatus

    init(_ arguments: [String], system: FakeSystem = FakeSystem()) {
        var output: [String] = []
        var errors: [String] = []
        let command = VerifyCommand(
            system: system,
            standardOutput: { output.append($0) },
            standardError: { errors.append($0) },
            now: { Date(timeIntervalSince1970: 0) }
        )
        status = command.run(arguments)
        self.output = output
        self.errors = errors
    }

    var text: String {
        (output + errors).joined(separator: "\n")
    }
}

@Suite("verify-menubar command")
@MainActor
struct VerifyCommandTests {
    // MARK: - Existing image

    @Test func imagePassPrintsEachCheckAndPass() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let url = try SyntheticCapture.blackBar.write(in: directory.url)

        let run = Run(["--image", url.path, "--menu-bar-height", "45", "--island", "190-210"])

        #expect(run.status == .pass)
        #expect(run.output.first == "capture.png: 800 x 166 px at 2x, menu bar 45 pt, island 190-210 pt")
        #expect(run.output.filter { $0.contains(" PASS ") }.count == 3)
        #expect(run.output.last == "PASS")
    }

    @Test func imageFailExitsWithOne() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        var capture = SyntheticCapture.blackBar
        capture.fill(columns: 0..<SyntheticCapture.width, rows: 80..<90, SyntheticCapture.wallpaper)
        let url = try capture.write(in: directory.url)

        let run = Run(["--image", url.path, "--menu-bar-height", "45", "--island", "190-210"])

        #expect(run.status == .fail)
        #expect(run.output.contains { $0.hasPrefix("  strip    FAIL") })
        #expect(run.output.last == "FAIL")
    }

    @Test func imageTooShortForCornersCannotBeChecked() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        var capture = SyntheticCapture.blackBar
        capture.image = RGBAImage(width: SyntheticCapture.width, height: 100, color: .black)
        let url = try capture.write(in: directory.url)

        let shortRun = Run(["--image", url.path, "--menu-bar-height", "45"])
        let skipRun = Run(["--image", url.path, "--menu-bar-height", "45", "--fillet-radius", "0"])

        #expect(shortRun.status == .cannotCheck)
        #expect(shortRun.text.contains("--fillet-radius 0"))
        #expect(skipRun.status == .fail)  // all black: no menu text
        #expect(skipRun.output.contains { $0.hasPrefix("  corners  SKIP") })
    }

    @Test func missingImageCannotBeChecked() {
        let run = Run(["--image", "/nonexistent/capture.png", "--menu-bar-height", "45"])

        #expect(run.status == .cannotCheck)
        #expect(run.errors == ["verify-menubar: cannot read an image from /nonexistent/capture.png"])
    }

    @Test(arguments: [
        ["--image", "shot.png"],
        ["--scale", "2"],
        ["--island", "190-210"],
        ["--image", "shot.png", "--menu-bar-height", "45", "--island", "110-90"],
        ["--image", "shot.png", "--menu-bar-height", "-1"],
        ["--image", "shot.png", "--menu-bar-height", "45", "--all"],
        ["--fillet-radius"],
        ["--bogus"],
    ])
    func badArgumentsAreUsageErrors(arguments: [String]) {
        let run = Run(arguments)

        #expect(run.status == .usage)
        #expect(run.text.contains("usage: verify-menubar"))
    }

    // MARK: - Live capture

    @Test func capturesDisplaysWithHousingAndKeepsEvidence() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let system = FakeSystem()

        let run = Run(["--out", directory.url.path], system: system)

        #expect(run.status == .pass)
        // Menu bar 45 + fillets 28 + margin 10 pt; the external display is skipped.
        #expect(system.captured == [CGRect(x: 0, y: 0, width: 400, height: 83)])
        let evidence = directory.url.appendingPathComponent(Self.runName)
        let files = try FileManager.default.contentsOfDirectory(atPath: evidence.path).sorted()
        #expect(files == ["display-1.png", "report.txt"])
        let report = try String(contentsOf: evidence.appendingPathComponent("report.txt"), encoding: .utf8)
        #expect(report.hasPrefix("Built-in (display 1): 800 x 166 px at 2x, menu bar 45 pt, island 190-210 pt\n"))
        #expect(report.contains("recheck  Tools/verify-menubar --image '\(evidence.path)/display-1.png'"))
        #expect(report.hasSuffix("\nPASS\n"))
        #expect(run.output.suffix(2) == ["evidence: \(evidence.path)", "PASS"])
    }

    @Test func failingCaptureIsReportedAsFail() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let system = FakeSystem()
        system.screen.paintFillets(SyntheticCapture.wallpaper)

        let run = Run(["--out", directory.url.path], system: system)

        #expect(run.status == .fail)
        let report = try String(
            contentsOf: directory.url.appendingPathComponent(Self.runName).appendingPathComponent("report.txt"),
            encoding: .utf8
        )
        #expect(report.contains("corners  FAIL"))
        #expect(report.hasSuffix("\nFAIL\n"))
    }

    @Test func allChecksEveryDisplay() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let system = FakeSystem()

        _ = Run(["--all", "--out", directory.url.path], system: system)

        #expect(system.captured.map(\.minX) == [0, 400])
    }

    @Test func missingPermissionStopsBeforeCapturing() {
        let system = FakeSystem()
        system.recordingAllowed = false

        let run = Run(["--out", "/nonexistent"], system: system)

        #expect(run.status == .cannotCheck)
        #expect(run.text.contains("Screen Recording permission is missing"))
        #expect(system.captured.isEmpty)
    }

    @Test func lockedScreenStopsBeforeCapturing() {
        let system = FakeSystem()
        system.locked = true

        let run = Run(["--out", "/nonexistent"], system: system)

        #expect(run.status == .cannotCheck)
        #expect(run.errors == ["verify-menubar: the screen is locked; unlock it and rerun"])
        #expect(system.captured.isEmpty)
    }

    @Test func captureFailureNamesTheLockWhenItAppears() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let system = FakeSystem()
        system.captureFails = true
        system.lockedAfterFailedCapture = true

        let run = Run(["--out", directory.url.path], system: system)

        #expect(run.status == .cannotCheck)
        #expect(run.errors == ["verify-menubar: the screen is locked; unlock it and rerun"])
    }

    @Test func captureFailureIsReported() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let system = FakeSystem()
        system.captureFails = true

        let run = Run(["--out", directory.url.path], system: system)

        #expect(run.status == .cannotCheck)
        #expect(run.text.contains("capturing Built-in failed"))
    }

    @Test func noDisplayWithHousingCannotBeChecked() {
        let system = FakeSystem()
        system.builtIn.hasCameraHousing = false

        let run = Run(["--out", "/nonexistent"], system: system)

        #expect(run.status == .cannotCheck)
        #expect(run.text.contains("pass --all"))
    }

    @Test func hiddenMenuBarNeedsItsHeight() throws {
        let directory = try TemporaryDirectory()
        defer { directory.remove() }
        let system = FakeSystem()
        system.builtIn.menuBarHeight = 0

        let hidden = Run(["--out", directory.url.path], system: system)
        let given = Run(["--out", directory.url.path, "--menu-bar-height", "45"], system: system)

        #expect(hidden.status == .cannotCheck)
        #expect(hidden.text.contains("pass --menu-bar-height"))
        #expect(given.status == .pass)
    }

    /// The evidence directory for the fixed clock, in local time.
    private static var runName: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date(timeIntervalSince1970: 0))
    }
}
