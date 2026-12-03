import AppKit
import Coordinator
import Observation
import Settings

/// The status item and its menu.
///
/// An AppKit `NSStatusItem` rather than SwiftUI's `MenuBarExtra`, for two
/// reasons:
///
/// - Its button's `effectiveAppearance` is the public signal for the color
///   macOS chose for the menu bar text (ADR 0001). The controller reports
///   every change to the coordinator, which drives the legibility hint and
///   checks the wallpapers again.
/// - The menu's delegate learns when the user opens it, which retries what
///   failed (`BlackoutCoordinator.refresh()`).
///
/// The menu is rebuilt from the status each time it opens, and again while
/// it is open whenever the status or the preferences change.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let preferences: PreferencesModel
    private let coordinator: BlackoutCoordinator
    private let identity: AppIdentity
    private let showSettings: (SettingsPage) -> Void
    private var appearanceObservation: NSKeyValueObservation?
    private var isMenuOpen = false
    private var isTrackingChanges = false

    /// Adds the status item to the menu bar.
    ///
    /// - Parameters:
    ///   - preferences: The preferences the menu shows and changes.
    ///   - coordinator: The coordinator whose status the menu shows.
    ///   - identity: The app's name, for the menu and VoiceOver.
    ///   - showSettings: Opens the Settings window on a page.
    init(
        preferences: PreferencesModel,
        coordinator: BlackoutCoordinator,
        identity: AppIdentity,
        showSettings: @escaping (SettingsPage) -> Void
    ) {
        self.preferences = preferences
        self.coordinator = coordinator
        self.identity = identity
        self.showSettings = showSettings
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        guard let button = statusItem.button else {
            return
        }
        // The description is the item's VoiceOver label.
        let image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: identity.name)
        image?.isTemplate = true
        button.image = image
        // AppKit changes the appearance on the main thread. It may flip a few
        // times while the item is set up; the coordinator merges the passes.
        let options: NSKeyValueObservingOptions = [.initial, .new]
        appearanceObservation = button.observe(\.effectiveAppearance, options: options) { [weak self] button, _ in
            MainActor.assumeIsolated {
                self?.coordinator.menuBarTextDidChange(MenuBarText(statusItemAppearance: button.effectiveAppearance))
            }
        }
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild(menu)
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        rebuildOnChange()
        // Retries failures; the menu updates when the pass changes the status.
        coordinator.refresh()
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
    }

    // MARK: - Menu

    /// Rebuilds the open menu at the next change of the status or the
    /// preferences, and keeps doing so while it stays open.
    private func rebuildOnChange() {
        guard !isTrackingChanges else {
            return
        }
        isTrackingChanges = true
        withObservationTracking {
            _ = coordinator.status
            _ = preferences.preferences
        } onChange: { [weak self] in
            // Runs before the change lands; rebuild once it has.
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                isTrackingChanges = false
                guard isMenuOpen, let menu = statusItem.menu else {
                    return
                }
                rebuild(menu)
                rebuildOnChange()
            }
        }
    }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        let text = StatusText(status: coordinator.status, preferences: preferences.preferences)

        let toggle = item(
            String(localized: "Black Menu Bar", comment: "Status menu item that turns the effect on and off."),
            action: #selector(toggleEffect)
        )
        toggle.state = preferences.preferences.isEnabled ? .on : .off
        menu.addItem(toggle)

        if !text.displays.isEmpty {
            menu.addItem(.separator())
            for display in text.displays {
                // No action: an information line, shown disabled.
                menu.addItem(NSMenuItem(title: String(localized: display.menuTitle), action: nil, keyEquivalent: ""))
            }
        }
        if text.needsAttention {
            let problems = item(
                String(
                    localized: "Review Problems…",
                    comment: "Status menu item, shown when something needs the user. Opens Settings on Displays."
                ),
                action: #selector(showDisplays)
            )
            problems.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            menu.addItem(problems)
        }

        menu.addItem(.separator())
        menu.addItem(
            item(String(localized: "Settings…", comment: "Status menu item."), action: #selector(showGeneral), key: ",")
        )
        menu.addItem(
            item(
                String(localized: "About \(identity.name)", comment: "Status menu item; the argument is the app name."),
                action: #selector(showAbout)
            ))
        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: String(
                localized: "Quit \(identity.name)",
                comment: "Menu item that quits the app; the argument is the app name."),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quit)
    }

    private func item(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    // MARK: - Actions

    @objc private func toggleEffect() {
        preferences.preferences.isEnabled.toggle()
    }

    @objc private func showGeneral() {
        showSettings(.general)
    }

    @objc private func showDisplays() {
        showSettings(.displays)
    }

    @objc private func showAbout() {
        showSettings(.about)
    }
}
