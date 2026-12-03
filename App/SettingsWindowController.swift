import AppKit
import Coordinator
import Settings
import SwiftUI
import UniformTypeIdentifiers

/// The Settings window: SwiftUI content in an AppKit window the app owns.
///
/// An agent app is not active when the user picks a menu item, and SwiftUI's
/// `Settings` scene can only be opened from SwiftUI. Owning the window lets
/// ``show(_:)`` activate the app and bring the window to the front from the
/// status menu. The window is made on first use and kept when closed.
@MainActor
final class SettingsWindowController {
    private let preferences: PreferencesModel
    private let loginItem: LoginItemModel
    private let coordinator: BlackoutCoordinator
    private let identity: AppIdentity
    private let navigation = SettingsNavigation()
    private var window: NSWindow?

    /// Creates the controller; the window is made on first use.
    ///
    /// - Parameters:
    ///   - preferences: The preferences the window binds to.
    ///   - loginItem: The "Open at login" switch.
    ///   - coordinator: The coordinator whose status the window shows.
    ///   - identity: The app's name, version and copyright.
    init(
        preferences: PreferencesModel,
        loginItem: LoginItemModel,
        coordinator: BlackoutCoordinator,
        identity: AppIdentity
    ) {
        self.preferences = preferences
        self.loginItem = loginItem
        self.coordinator = coordinator
        self.identity = identity
    }

    /// Shows the window on a page, in front of other apps' windows.
    ///
    /// - Parameter page: The page to show.
    func show(_ page: SettingsPage) {
        navigation.page = page
        // The user may have changed it in System Settings meanwhile.
        loginItem.refresh()
        let window = self.window ?? makeWindow()
        self.window = window
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let view = SettingsView(
            preferences: preferences,
            loginItem: loginItem,
            status: { [coordinator] in coordinator.status },
            navigation: navigation,
            identity: identity,
            actions: SettingsActions(
                chooseWallpaper: { [weak self] display in self?.chooseWallpaper(for: display) },
                reveal: { file in NSWorkspace.shared.activateFileViewerSelecting([file]) }
            )
        )
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable]
        window.title = String(
            localized: "\(identity.name) Settings", comment: "Settings window title; the argument is the app name.")
        window.isReleasedWhenClosed = false
        // Shown on the Space the user is on, rather than switching to the
        // Space where it was last open.
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.center()
        return window
    }

    /// Asks for the wallpaper file of a display and remembers it
    /// ("Allow Access to File…").
    ///
    /// The open panel grants read access to the file; the bookmark keeps it.
    /// The coordinator sees the new choice and checks the wallpapers again.
    /// The wallpaper itself does not change.
    private func chooseWallpaper(for display: DisplayText) {
        guard let window else {
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        // Any image: the file a display asks for may be HEIF or TIFF, which
        // must be choosable even though only JPEG, PNG and HEIC are baked.
        panel.allowedContentTypes = [.image]
        panel.message = String(
            localized: """
                Choose the image file that “\(display.name)” shows as its wallpaper, to allow access to it. \
                This does not change the wallpaper.
                """,
            comment: "Open panel message; the argument is the display name."
        )
        panel.prompt = String(
            localized: "Allow Access", comment: "Open panel button that gives the app access to the chosen file.")
        panel.directoryURL = display.requestedFile?.deletingLastPathComponent()
        Task {
            guard await panel.beginSheetModal(for: window) == .OK, let file = panel.url else {
                return
            }
            do {
                try preferences.setWallpaper(file, forDisplay: display.displayID)
            } catch {
                let alert = NSAlert()
                alert.messageText = String(
                    localized: "The file could not be remembered.",
                    comment: "Alert title when the app cannot keep access to a chosen wallpaper file."
                )
                alert.informativeText = error.localizedDescription
                await alert.beginSheetModal(for: window)
            }
        }
    }
}
