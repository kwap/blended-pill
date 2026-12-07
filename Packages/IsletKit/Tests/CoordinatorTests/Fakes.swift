import CoreGraphics
import DisplayGeometry
import Foundation
import Overlay
import Settings
import Synchronization
import WallpaperProcessing
import WallpaperService

@testable import Coordinator

let builtIn = DisplayID(rawValue: "built-in")
let external = DisplayID(rawValue: "external")

/// The target Mac's built-in display: 1736 x 1133 pt at 2x, a 40 pt camera
/// housing and a 45 pt menu bar.
let builtInScreen = ScreenMetrics(
    id: builtIn,
    frame: CGRect(x: 0, y: 0, width: 1736, height: 1133),
    visibleFrame: CGRect(x: 0, y: 0, width: 1736, height: 1088),
    backingScaleFactor: 2,
    safeAreaTop: 40,
    auxiliaryTopLeftArea: CGRect(x: 0, y: 1093, width: 838.5, height: 40),
    auxiliaryTopRightArea: CGRect(x: 897.5, y: 1093, width: 838.5, height: 40)
)

/// The built-in display at the "Larger Text" resolution: 1496 x 967 pt at 2x.
let builtInLargerText = ScreenMetrics(
    id: builtIn,
    frame: CGRect(x: 0, y: 0, width: 1496, height: 967),
    visibleFrame: CGRect(x: 0, y: 0, width: 1496, height: 922),
    backingScaleFactor: 2,
    safeAreaTop: 40,
    auxiliaryTopLeftArea: CGRect(x: 0, y: 927, width: 718.5, height: 40),
    auxiliaryTopRightArea: CGRect(x: 777.5, y: 927, width: 718.5, height: 40)
)

/// An external 1920 x 1080 pt display at 1x with a 24 pt menu bar and no housing.
let externalScreen = ScreenMetrics(
    id: external,
    frame: CGRect(x: 1736, y: 0, width: 1920, height: 1080),
    visibleFrame: CGRect(x: 1736, y: 0, width: 1920, height: 1056),
    backingScaleFactor: 1
)

/// Fill Screen: scaled proportionally, clipped to fill the screen.
let fill = WallpaperOptions(imageScaling: 3, allowClipping: true)
/// Fit to Screen, with a dark blue fill color around the image.
let fit = WallpaperOptions(imageScaling: 3, allowClipping: false, fillColor: RGBColor(red: 0, green: 0, blue: 0.4))

/// Screens whose snapshot the test sets.
@MainActor
final class FakeDisplays: DisplayProviding {
    var current: DisplaySnapshot
    private(set) var reads = 0

    init(_ screens: [ScreenMetrics]) {
        current = DisplaySnapshot(screens: screens)
    }

    func snapshot() -> DisplaySnapshot {
        reads += 1
        return current
    }
}

/// A desktop with Spaces, standing in for `NSWorkspace`.
///
/// Nothing here touches the real wallpaper. Each display has a list of
/// Spaces and one current Space; reads and sets act on the current Space
/// only, like the real API.
@MainActor
final class FakeDesktop: DesktopImageProviding {
    struct Refusal: Error {}

    struct SetCall {
        var url: URL
        var options: WallpaperOptions
        var display: DisplayID
    }

    private var spaces: [DisplayID: [DesktopImage]] = [:]
    private var currentSpace: [DisplayID: Int] = [:]
    private var attached: [DisplayID] = []
    /// Every successful set, in order.
    private(set) var sets: [SetCall] = []
    /// Makes the next sets fail as the system would.
    var refusesSets = false

    func attach(_ display: DisplayID, spaces images: [DesktopImage]) {
        attached.append(display)
        spaces[display] = images
        currentSpace[display] = 0
    }

    func attach(_ display: DisplayID, showing url: URL?, options: WallpaperOptions = fill) {
        attach(display, spaces: [DesktopImage(url: url, options: options)])
    }

    /// The display is unplugged.
    ///
    /// Attaching it again starts it afresh.
    func detach(_ display: DisplayID) {
        attached.removeAll { $0 == display }
    }

    func switchSpace(of display: DisplayID, to index: Int) {
        currentSpace[display] = index
    }

    /// The user picks a wallpaper in System Settings for the current Space.
    func userChooses(_ url: URL, options: WallpaperOptions = fill, on display: DisplayID) {
        replaceCurrent(DesktopImage(url: url, options: options), on: display)
    }

    func shown(on display: DisplayID) -> DesktopImage? {
        currentSpace[display].flatMap { spaces[display]?[$0] }
    }

    func shown(on display: DisplayID, space: Int) -> DesktopImage? {
        spaces[display]?[space]
    }

    var connectedDisplays: [DisplayID] { attached }

    func desktopImage(for display: DisplayID) throws -> DesktopImage {
        guard attached.contains(display), let image = shown(on: display) else {
            throw WallpaperServiceError.displayNotConnected(display)
        }
        return image
    }

    func setDesktopImage(_ url: URL, options: WallpaperOptions, for display: DisplayID) throws {
        guard attached.contains(display) else {
            throw WallpaperServiceError.displayNotConnected(display)
        }
        if refusesSets {
            throw Refusal()
        }
        sets.append(SetCall(url: url, options: options, display: display))
        replaceCurrent(DesktopImage(url: url, options: options), on: display)
    }

    private func replaceCurrent(_ image: DesktopImage, on display: DisplayID) {
        guard let space = currentSpace[display] else {
            return
        }
        spaces[display]?[space] = image
    }
}

/// Overlay windows that record what they show.
@MainActor
final class FakeOverlayWindows: OverlayWindowFactory {
    final class Window: OverlayWindow {
        private(set) var shape: BlackoutShape?
        private(set) var isClosed = false

        func show(_ shape: BlackoutShape) {
            self.shape = shape
        }

        func close() {
            isClosed = true
        }
    }

    private(set) var made: [Window] = []

    func makeWindow() -> any OverlayWindow {
        let window = Window()
        made.append(window)
        return window
    }

    /// The shapes of the windows on screen now.
    var shown: [BlackoutShape] {
        made.filter { !$0.isClosed }.compactMap(\.shape)
    }
}

/// Events the test sends by hand.
@MainActor
final class FakeEvents: SystemEventSource {
    private var handler: (@MainActor @Sendable (SystemEvent) -> Void)?
    private(set) var isStarted = false
    /// What the coordinator reads; send `.accessibilityDisplayOptionsChanged`
    /// after changing it, as the system would.
    var accessibilityDisplayOptions = AccessibilityDisplayOptions()

    func start(_ handler: @escaping @MainActor @Sendable (SystemEvent) -> Void) {
        self.handler = handler
        isStarted = true
    }

    func stop() {
        handler = nil
        isStarted = false
    }

    func send(_ event: SystemEvent) {
        handler?(event)
    }
}

/// Security-scoped bookmarks that grant access by file permissions.
///
/// A "protected" picture has no permissions, like a file outside the
/// sandbox. Starting access to it makes it readable until the last access
/// stops. Bookmark data is `bookmark|<generation>|<path>`; marking a file
/// stale makes older generations resolve as stale.
final class FakeBookmarks: SecurityScopedBookmarks {
    private struct State {
        var generation = 0
        var freshFrom: [String: Int] = [:]
        var access: [String: Int] = [:]
        var protected: Set<String> = []
        var resolves = 0
    }

    private let state = Mutex(State())

    /// How many times a bookmark was resolved.
    var resolveCount: Int {
        state.withLock(\.resolves)
    }

    func protect(_ url: URL) throws {
        state.withLock { _ = $0.protected.insert(url.path) }
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
    }

    func markStale(_ url: URL) {
        state.withLock { $0.freshFrom[url.path] = $0.generation + 1 }
    }

    func bookmark(for url: URL) throws -> Data {
        let generation = state.withLock { state in
            state.generation += 1
            return state.generation
        }
        return Data("bookmark|\(generation)|\(url.path)".utf8)
    }

    func resolve(_ bookmark: Data) throws -> ResolvedBookmark {
        let parts = (String(bytes: bookmark, encoding: .utf8) ?? "").split(separator: "|", maxSplits: 2).map(
            String.init)
        guard parts.count == 3, parts[0] == "bookmark", let generation = Int(parts[1]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let path = parts[2]
        let stale = state.withLock { state in
            state.resolves += 1
            return generation < (state.freshFrom[path] ?? 0)
        }
        return ResolvedBookmark(url: URL(filePath: path), isStale: stale)
    }

    func startAccessing(_ url: URL) -> Bool {
        let protected = state.withLock { state in
            state.access[url.path, default: 0] += 1
            return state.protected.contains(url.path)
        }
        if protected {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        }
        return true
    }

    func stopAccessing(_ url: URL) {
        let lock = state.withLock { state in
            state.access[url.path, default: 0] -= 1
            return state.protected.contains(url.path) && state.access[url.path] == 0
        }
        if lock {
            try? FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        }
    }
}

/// A baker that writes a small placeholder file per bake, and can hold
/// bakes at a gate until the test releases them.
actor FakeBaker: WallpaperBaking {
    struct Call: Equatable {
        var source: URL
        var parameters: BakeParameters
        var variant: String?
        /// Whether the source was readable when the bake started, which
        /// shows that file access was held.
        var sourceWasReadable: Bool
    }

    nonisolated let cacheDirectory: URL
    private(set) var calls: [Call] = []
    private(set) var maxRunning = 0
    private(set) var cancelled = 0
    private var running = 0
    private var failure: WallpaperProcessingError?
    private var isGated = false
    private var finishesWhenCancelled = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var watchers: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    init(cacheDirectory: URL) {
        self.cacheDirectory = cacheDirectory
    }

    func fail(with error: WallpaperProcessingError?) {
        failure = error
    }

    func setGated(_ gated: Bool) {
        isGated = gated
    }

    /// Makes a cancelled bake still return its file, like an encode that
    /// cannot be stopped.
    func setFinishesWhenCancelled(_ finishes: Bool) {
        finishesWhenCancelled = finishes
    }

    /// Lets every bake waiting at the gate go on.
    func release() {
        for continuation in waiting {
            continuation.resume()
        }
        waiting.removeAll()
    }

    /// Returns once `count` bakes wait at the gate.
    func waitForGate(count: Int = 1) async {
        guard waiting.count < count else {
            return
        }
        await withCheckedContinuation { watchers.append((count, $0)) }
    }

    func bake(_ source: URL, with parameters: BakeParameters, variant: String?) async throws -> BakedWallpaper {
        calls.append(
            Call(
                source: source,
                parameters: parameters,
                variant: variant,
                sourceWasReadable: FileManager.default.isReadableFile(atPath: source.path)
            )
        )
        running += 1
        maxRunning = max(maxRunning, running)
        defer { running -= 1 }
        if isGated {
            await withCheckedContinuation { continuation in
                waiting.append(continuation)
                let ready = watchers.filter { $0.count <= waiting.count }
                watchers.removeAll { $0.count <= waiting.count }
                ready.forEach { $0.continuation.resume() }
            }
        }
        if Task.isCancelled {
            cancelled += 1
            if !finishesWhenCancelled {
                throw CancellationError()
            }
        }
        if let failure {
            throw failure
        }
        let name = [
            source.deletingPathExtension().lastPathComponent,
            "\(parameters.screenWidth)x\(parameters.screenHeight)",
            "s\(parameters.stripHeight)-r\(parameters.filletRadius)-m\(parameters.safetyMargin)",
            variant ?? "none",
        ]
        .joined(separator: "-")
        let output = cacheDirectory.appending(path: "\(name).\(source.pathExtension)")
        let existed = FileManager.default.fileExists(atPath: output.path)
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try Data("baked \(source.lastPathComponent)".utf8).write(to: output)
        return BakedWallpaper(url: output, wasCached: existed)
    }
}
