import DisplayGeometry
import Foundation
import Overlay
import Settings
import WallpaperProcessing
import WallpaperService

extension BlackoutCoordinator {
    /// The coordinator with the live system services, or `nil` when another
    /// copy of the app already runs.
    ///
    /// Its files live in the app's Application Support folder (inside the
    /// container in the App Sandbox), never in Caches, which the system may
    /// empty while a Space still shows a baked file:
    ///
    /// - `wallpaper-ledger.json`: the originals of the baked wallpapers.
    /// - `Baked Wallpapers/`: the baked files.
    /// - `instance.lock`: held by the running copy (``InstanceLock``). It is
    ///   taken before the ledger is read, and kept for the coordinator's life.
    ///
    /// Create it on the main actor once `NSApplication` exists, then call
    /// ``start()``. Nothing changes on screen before that. When it returns
    /// `nil`, quit: the other copy owns the wallpapers.
    ///
    /// - Parameter preferences: The app's preferences model.
    /// - Returns: A coordinator that is not started yet, or `nil`.
    public static func live(preferences: PreferencesModel) -> BlackoutCoordinator? {
        let folder = URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "IsletKit", directoryHint: .isDirectory)
        guard let lock = InstanceLock(file: folder.appending(path: "instance.lock")) else {
            logger.error("Another copy of the app is running; this one leaves the wallpapers alone")
            return nil
        }
        let coordinator = BlackoutCoordinator(
            preferences: preferences,
            ledgerURL: folder.appending(path: "wallpaper-ledger.json"),
            displays: SystemDisplays(),
            desktop: SystemDesktopImages(),
            overlayWindows: SystemOverlayWindowFactory(),
            baker: WallpaperBaker(
                cacheDirectory: folder.appending(path: "Baked Wallpapers", directoryHint: .isDirectory)),
            bookmarks: SystemSecurityScopedBookmarks(),
            events: SystemEventObserver()
        )
        coordinator.instanceLock = lock
        return coordinator
    }
}
