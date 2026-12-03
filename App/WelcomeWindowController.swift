import AppKit
import Settings
import SwiftUI

/// The first-run window: SwiftUI content in an AppKit window the app owns,
/// like the Settings window.
///
/// The app shows it at launch while `PreferencesModel.isFirstRun` is true.
/// "Turn On Black Menu Bar" ends the first run with the effect on; "Not
/// Now", "Done" and closing the window end it and leave the effect as it
/// is, which on a new install is off. See ADR 0009.
@MainActor
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private let preferences: PreferencesModel
    private let loginItem: LoginItemModel
    private let identity: AppIdentity
    private var window: NSWindow?

    /// Creates the controller; the window is made by ``show()``.
    ///
    /// - Parameters:
    ///   - preferences: The preferences the first run ends in.
    ///   - loginItem: The "Open at login" switch.
    ///   - identity: The app's name.
    init(preferences: PreferencesModel, loginItem: LoginItemModel, identity: AppIdentity) {
        self.preferences = preferences
        self.loginItem = loginItem
        self.identity = identity
    }

    /// Whether the window is open.
    var isShown: Bool {
        window != nil
    }

    /// Shows the window in front of other apps' windows.
    func show() {
        loginItem.refresh()
        let window = self.window ?? makeWindow()
        self.window = window
        NSApplication.shared.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let view = WelcomeView(
            preferences: preferences,
            loginItem: loginItem,
            identity: identity,
            finish: { [weak self] turnOn in self?.finish(turningOn: turnOn) }
        )
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable]
        window.title = identity.name
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.delegate = self
        window.center()
        return window
    }

    private func finish(turningOn turnOn: Bool) {
        preferences.finishFirstRun(turningOn: turnOn)
        window?.close()
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        // Closing counts as "Not Now": the first run ends and the effect
        // stays as it is. After a button this changes nothing.
        preferences.finishFirstRun(turningOn: false)
        window = nil
    }
}
