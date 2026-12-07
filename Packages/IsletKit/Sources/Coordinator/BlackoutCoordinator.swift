import DisplayGeometry
import Foundation
import Observation
import Overlay
import Settings
import WallpaperService

/// Keeps the menu bar black on every display that should be, and puts the
/// user's wallpapers back when it should not be.
///
/// Create it once with ``live(preferences:)``, call ``start()`` when the app
/// has finished launching and ``stop()`` from
/// `applicationShouldTerminate(_:)`. Bind the UI to ``status``.
///
/// Each pass over the displays (see ADR 0007):
///
/// 1. Plans every screen from the preferences: the effect is on, the screen
///    qualifies (camera housing, or all displays), and it shows a menu bar.
/// 2. Shows the overlay, with the user's corner radius and safety margin,
///    on every planned screen and removes it elsewhere.
/// 3. For each planned screen, bakes and sets the wallpaper when it is the
///    user's own image (readable, or chosen in the app), shown with "Fill
///    Screen". Otherwise it keeps the overlay only and says why.
/// 4. Puts the original back on every other screen that shows a baked file.
///
/// A pass runs at launch, then after each ``SystemEvent``, preference
/// change, ``refresh()`` or reported menu bar text color. A burst of these
/// runs one pass. A change of only the corner radius or the safety margin
/// waits until the user stops stepping (about a second), so the steps
/// share one bake.
/// Bakes run one at a time, off the main actor; one that no display wants
/// any more is cancelled. A pass over displays that already show the right
/// baked file reads the wallpapers and changes nothing.
@MainActor
@Observable
public final class BlackoutCoordinator {
    /// What the app does on each display, for the UI.
    public private(set) var status: CoordinatorStatus

    /// The number of passes run so far, for tests.
    @ObservationIgnored private(set) var passCount = 0

    @ObservationIgnored private let preferences: PreferencesModel
    @ObservationIgnored private let displays: any DisplayProviding
    @ObservationIgnored private let desktop: any DesktopImageProviding
    @ObservationIgnored private let changer: WallpaperChanger
    @ObservationIgnored private let overlays: OverlayController
    /// The bakes; internal for the test helpers (`+Testing`).
    @ObservationIgnored let bakes: BakeQueue
    @ObservationIgnored private let processedDirectory: URL
    @ObservationIgnored private let fileAccess: BookmarkFileAccess
    @ObservationIgnored private let events: any SystemEventSource
    /// Merges a burst of requests into one pass; internal for the tests.
    @ObservationIgnored let scheduler: PassScheduler
    /// Waits until the user stops stepping the corner radius or safety
    /// margin, so the steps share one bake; internal for the test helpers.
    @ObservationIgnored let shapeScheduler: PassScheduler

    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var isStopped = false
    @ObservationIgnored private var isSessionActive = true
    @ObservationIgnored private var passRequested = false
    @ObservationIgnored private var preferencesChanged = false
    @ObservationIgnored private var inputs: PolicyInputs
    @ObservationIgnored private var needsPrune = true
    /// The screens of the last pass, to tell a real display change.
    @ObservationIgnored private var lastSnapshot: DisplaySnapshot?
    @ObservationIgnored private var retryIfDisplaysChange = false
    /// The lock that keeps a second copy of the app away from these files.
    ///
    /// Set by ``live(preferences:)`` and held for the coordinator's life.
    @ObservationIgnored var instanceLock: InstanceLock?

    /// Creates a coordinator from its parts.
    ///
    /// It does nothing until ``start()``. The ledger is read here. The app uses ``live(preferences:)``; tests
    /// pass fakes.
    ///
    /// - Parameters:
    ///   - preferences: The user's preferences and wallpaper bookmarks.
    ///   - ledgerURL: The wallpaper ledger file, in Application Support.
    ///   - displays: Reads the screens.
    ///   - desktop: Reads and sets the wallpaper of each display.
    ///   - overlayWindows: Makes the overlay windows.
    ///   - baker: Bakes wallpapers into its cache directory, which is also
    ///     the ledger's processed directory: everything in it is the app's.
    ///   - bookmarks: Resolves the security-scoped bookmarks.
    ///   - events: Delivers the system events.
    ///   - coalescingDelay: How long a pass waits for more events after
    ///     one arrives. Zero runs it on the next turn of the main actor.
    ///   - shapeSettleDelay: How long a change of only the corner radius
    ///     or the safety margin waits for the next one, so stepping
    ///     through values bakes once, after the last step. The pass runs
    ///     after one such delay without a change (at most five delays),
    ///     so 1 second means 1 to 2 seconds after the last step. Until
    ///     then the overlay and the bakes keep the shape in use.
    public init(
        preferences: PreferencesModel,
        ledgerURL: URL,
        displays: any DisplayProviding,
        desktop: any DesktopImageProviding,
        overlayWindows: any OverlayWindowFactory,
        baker: any WallpaperBaking,
        bookmarks: any SecurityScopedBookmarks,
        events: any SystemEventSource,
        coalescingDelay: Duration = .milliseconds(150),
        shapeSettleDelay: Duration = .seconds(1)
    ) {
        let fileAccess = BookmarkFileAccess(preferences: preferences, bookmarks: bookmarks)
        let changer = WallpaperChanger(
            desktop: desktop,
            ledgerURL: ledgerURL,
            processedDirectory: baker.cacheDirectory,
            fileAccess: fileAccess
        )
        self.preferences = preferences
        self.displays = displays
        self.desktop = desktop
        self.changer = changer
        self.fileAccess = fileAccess
        bakes = BakeQueue(baker: baker, fileAccess: fileAccess)
        processedDirectory = baker.cacheDirectory
        self.events = events
        scheduler = PassScheduler(delay: coalescingDelay)
        shapeScheduler = PassScheduler(delay: shapeSettleDelay)
        overlays = OverlayController(factory: overlayWindows)
        inputs = PolicyInputs(preferences.preferences)
        status = CoordinatorStatus(ledgerIssue: LedgerIssue(changer.ledgerProblem))
        fileAccess.didRefresh = { [weak self] key, bookmark in
            self?.inputs.bookmarks[key] = bookmark
        }
        bakes.didFinish = { [weak self] in
            self?.needsPrune = true
            self?.requestPass()
        }
        scheduler.perform = { [weak self] in
            self?.scheduledPass()
        }
        shapeScheduler.perform = { [weak self] in
            self?.shapeSettled()
        }
    }

    /// Starts observing and runs the first pass at once.
    ///
    /// The first pass is the launch recovery. With the effect off, it puts
    /// back every original that a crashed run left on the visible Spaces.
    /// With it on, it keeps baked files that are still right, re-bakes
    /// those made with other settings, and restores the rest. Other Spaces
    /// are handled when they become visible. Calling it again does nothing.
    public func start() {
        guard !isStarted, !isStopped else {
            return
        }
        isStarted = true
        events.start { [weak self] event in
            self?.handle(event)
        }
        observePreferences()
        inputs = PolicyInputs(preferences.preferences)
        status.accessibilityDisplayOptions = events.accessibilityDisplayOptions
        runPass()
    }

    /// Stops for good: removes the overlays and restores the originals on
    /// every display's visible Space.
    ///
    /// Call it from `applicationShouldTerminate(_:)`, before the app quits
    /// or the user logs out. It runs synchronously. A bake still running is
    /// cancelled and its result ignored. Failures show in ``status`` as
    /// ``DisplayStatus/restoreError``; their ledger entries stay, so the
    /// next launch tries again.
    public func stop() {
        guard !isStopped else {
            return
        }
        isStopped = true
        events.stop()
        scheduler.stop()
        shapeScheduler.stop()
        bakes.stop()
        overlays.removeAll()
        // Every failure is logged, also for displays no pass has listed.
        let errors = changer.restoreAll().compactMapValues { restoreError($0) }
        var new = status
        new.displays = status.displays.map { display in
            var display = display
            display.state = .inactive(.effectDisabled)
            display.restoreError = errors[DisplayID(rawValue: display.displayID)]
            return display
        }
        publish(new)
    }

    /// Retries what failed and checks every display again.
    ///
    /// Call it on a user action, for example when the menu opens or the
    /// user asks to try again. When nothing failed it is cheap: one read
    /// of each display's wallpaper, and no bake. Waking, a returning
    /// session and a change of the displays retry failures the same way.
    /// A failure that comes from the file itself, such as an unsupported
    /// format, is tried again only once the file's size or modification
    /// date changed.
    public func refresh() {
        needsPrune = true
        retryFailures()
    }

    /// Reports the menu bar text color the system chose.
    ///
    /// The app reads it from its status item, for example by observing
    /// `NSStatusItem.button?.effectiveAppearance` and passing
    /// ``MenuBarText/init(statusItemAppearance:)``. It drives
    /// ``CoordinatorStatus/showsLegibilityHint``. A change also triggers a
    /// pass, because a new wallpaper often changes the text color and
    /// macOS has no public wallpaper change notification.
    ///
    /// - Parameter text: The text color, or `nil` when unknown.
    public func menuBarTextDidChange(_ text: MenuBarText?) {
        guard text != status.menuBarText else {
            return
        }
        status.menuBarText = text
        requestPass()
    }

    // MARK: - Triggers

    private func handle(_ event: SystemEvent) {
        switch event {
        case .sessionDidResignActive:
            // Another user has the screen. Changes wait until this session
            // is back; the ledger keeps the originals meanwhile.
            isSessionActive = false
        case .sessionDidBecomeActive:
            isSessionActive = true
            retryFailures()
        case .systemDidWake, .screensDidWake:
            // A volume, a display or access may be back.
            retryFailures()
        case .screenParametersChanged:
            // Also posted when nothing changed: retry only if the displays did.
            retryIfDisplaysChange = true
            requestPass()
        case .activeSpaceChanged, .appearanceChanged:
            // Frequent: a failure stays until one of the events above.
            requestPass()
        case .accessibilityDisplayOptionsChanged:
            // Only the status changes; the black is the same either way.
            var new = status
            new.accessibilityDisplayOptions = events.accessibilityDisplayOptions
            publish(new)
        }
    }

    /// Forgets failed bakes and sets, and schedules a pass.
    private func retryFailures() {
        bakes.forgetFailures()
        requestPass()
    }

    /// Watches the preferences for the next change.
    ///
    /// `onChange` runs during the change, on the main actor, because the
    /// model is main-actor isolated. The new values are read when the
    /// scheduled pass runs.
    private func observePreferences() {
        withObservationTracking {
            _ = preferences.preferences
        } onChange: { [weak self] in
            MainActor.assumeIsolated {
                self?.preferencesWillChange()
            }
        }
    }

    private func preferencesWillChange() {
        preferencesChanged = true
        scheduleWork()
    }

    /// Schedules a pass for this request and any that follow it soon.
    private func requestPass() {
        passRequested = true
        scheduleWork()
    }

    private func scheduleWork() {
        guard isStarted, !isStopped else {
            return
        }
        scheduler.request()
    }

    /// Runs the pass the scheduler asked for, if it is still needed.
    ///
    /// A preference change runs a pass only when a preference the policy
    /// uses changed, so the coordinator's own refresh of a stale bookmark
    /// causes none.
    private func scheduledPass() {
        var shouldRun = passRequested
        passRequested = false
        if preferencesChanged {
            preferencesChanged = false
            observePreferences()
            shouldRun = adopt(PolicyInputs(preferences.preferences), shapeSettled: false) || shouldRun
        }
        if shouldRun {
            runPass()
        }
    }

    /// Runs a pass for a shape change once the user stopped stepping.
    private func shapeSettled() {
        if adopt(PolicyInputs(preferences.preferences), shapeSettled: true) {
            runPass()
        }
    }

    /// Takes new preferences into the passes.
    ///
    /// A change of only the corner radius or the safety margin waits for
    /// ``shapeScheduler`` instead, unless it has settled: every value
    /// means a new bake, and each bake the ledger records stays on disk.
    /// Any other change is taken at once, with the shape as it is now.
    ///
    /// - Parameters:
    ///   - new: The preferences now.
    ///   - shapeSettled: Whether the wait for more shape changes is over.
    /// - Returns: Whether a pass should run now.
    private func adopt(_ new: PolicyInputs, shapeSettled: Bool) -> Bool {
        guard new != inputs else {
            return false
        }
        if !shapeSettled, new.differsInShapeOnly(from: inputs) {
            shapeScheduler.request()
            return false
        }
        inputs = new
        bakes.forgetFailures()
        needsPrune = true
        return true
    }

    // MARK: - Pass

    private func runPass() {
        guard isStarted, !isStopped, isSessionActive else {
            return
        }
        passCount += 1
        let snapshot = displays.snapshot()
        if retryIfDisplaysChange, snapshot != lastSnapshot {
            bakes.forgetFailures()
        }
        retryIfDisplaysChange = false
        lastSnapshot = snapshot
        // The adopted shape: a newer one waits until the user stops stepping.
        let planned = inputs.shape(appliedTo: preferences.preferences)
        let plan = DisplayPlan(snapshot: snapshot, preferences: planned)
        overlays.update(plan.overlayShapes)
        let statuses = fileAccess.duringPass {
            var pass = DisplayPass(changer: changer, bakes: bakes, fileAccess: fileAccess)
            let statuses = plan.targets.map { pass.evaluate($0) }
            bakes.run(pass.jobs)
            return statuses
        }
        pruneIfNeeded(plan)
        var new = status
        new.displays = statuses
        publish(new)
    }

    private func publish(_ new: CoordinatorStatus) {
        if new != status {
            status = new
        }
    }

    // MARK: - Housekeeping

    /// Deletes baked files that nothing records, shows or reuses.
    ///
    /// Never while a bake runs or the ledger has a problem, and never once
    /// a ledger was set aside or went missing while baked files existed:
    /// the lost ledger may have recorded files that Spaces not visited
    /// since still show.
    private func pruneIfNeeded(_ plan: DisplayPlan) {
        guard needsPrune, bakes.isIdle, changer.ledgerProblem == nil, !changer.mayHaveLostEntries else {
            return
        }
        needsPrune = false
        let shown = plan.targets.compactMap { try? desktop.desktopImage(for: $0.screen.id).url }
        let keep = changer.entries.map(\.processedFile) + bakes.finishedFiles + shown
        let removed = ProcessedFiles.pruneUnrecorded(in: processedDirectory, keeping: keep)
        if !removed.isEmpty {
            logger.info("Removed \(removed.count) unused baked wallpapers")
        }
    }
}
