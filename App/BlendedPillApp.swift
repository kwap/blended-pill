import AppKit
import Coordinator
import Settings

/// The app's entry point.
///
/// The app is an agent (`LSUIElement`): no Dock icon and no visible main
/// menu, only a status item. It uses the AppKit life cycle rather than a
/// SwiftUI `App`, because the status item must be an `NSStatusItem` (its
/// button reports the menu bar text color) and the Settings window must be
/// one the app can bring to the front. See docs/adr/0008-menu-and-settings-ui.md.
@main
enum BlendedPillMain {
    /// Starts the application with ``AppDelegate``.
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // The application holds its delegate weakly.
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}

/// Builds the live services and the UI, and owns them for the app's life.
///
/// The coordinator starts when launching finishes, which also restores any
/// wallpaper a crashed run left baked, and stops before the app quits or
/// the user logs out, which restores the originals. On a first run the
/// effect is off, so that start changes nothing on screen, and the welcome
/// window asks the user to turn it on (ADR 0009). A second copy quits at
/// once. All logic lives in the IsletKit package; this target only wires it
/// to AppKit and SwiftUI. See docs/ARCHITECTURE.md.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The persisted preferences, shared with the menu and the windows.
    let preferences = PreferencesModel(store: UserDefaults.standard)
    /// The "Open at login" switch.
    ///
    /// Creating it only reads the status.
    let loginItem = LoginItemModel(service: SystemLoginItem())

    private var coordinator: BlackoutCoordinator?
    private var statusItem: StatusItemController?
    private var settingsWindow: SettingsWindowController?
    private var welcomeWindow: WelcomeWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Logout and shutdown must reach applicationShouldTerminate(_:), so
        // the system may not end the app without asking.
        ProcessInfo.processInfo.disableSuddenTermination()
        ProcessInfo.processInfo.disableAutomaticTermination("Restores the original wallpapers on quit")
        // Before the first pass: the main menu reports the menu bar height
        // while the menu bar is hidden, and gives the Settings window its
        // keyboard shortcuts.
        NSApplication.shared.mainMenu = MainMenu.make(appName: AppIdentity.main.name)
        guard let coordinator = BlackoutCoordinator.live(preferences: preferences) else {
            // Another copy runs and owns the wallpapers.
            NSApplication.shared.terminate(nil)
            return
        }
        self.coordinator = coordinator
        let settingsWindow = SettingsWindowController(
            preferences: preferences,
            loginItem: loginItem,
            coordinator: coordinator,
            identity: .main
        )
        self.settingsWindow = settingsWindow
        statusItem = StatusItemController(
            preferences: preferences,
            coordinator: coordinator,
            identity: .main,
            showSettings: { settingsWindow.show($0) }
        )
        // Always started: its first pass is the crash recovery. On a first
        // run the effect is off by default, so this pass changes nothing on
        // screen; the welcome window turns it on only when the user asks.
        coordinator.start()
        if preferences.isFirstRun {
            let welcomeWindow = WelcomeWindowController(preferences: preferences, loginItem: loginItem, identity: .main)
            self.welcomeWindow = welcomeWindow
            welcomeWindow.show()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Opening the app again, for example from Finder or Spotlight, shows
        // the welcome window while it is open, otherwise Settings: a crowded
        // menu bar can hide the status item behind the camera housing.
        if let welcomeWindow, welcomeWindow.isShown {
            welcomeWindow.show()
        } else {
            settingsWindow?.show(.general)
        }
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // The user may come back from the Login Items settings, which send
        // no notification when they change.
        loginItem.refresh()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Synchronous: the originals are back before the app quits. Failures
        // are logged by the coordinator, and the next launch tries again.
        coordinator?.stop()
        return .terminateNow
    }
}
