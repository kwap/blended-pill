import AppKit

/// The app's main menu, which an agent app never shows.
///
/// It is still needed: AppKit routes keyboard shortcuts such as Command-W
/// and Command-C in the Settings window through it, and
/// `NSMenu.menuBarHeight` reports the menu bar height only for the main
/// menu. The coordinator reads that height while the menu bar is hidden
/// (`SystemDisplays`).
enum MainMenu {
    /// Builds the main menu: Quit, Close, and the editing commands.
    ///
    /// - Parameter appName: The app's name, for the Quit item.
    /// - Returns: A menu for `NSApplication.mainMenu`.
    @MainActor
    static func make(appName: String) -> NSMenu {
        let main = NSMenu()

        let app = NSMenu()
        app.addItem(
            withTitle: String(
                localized: "Quit \(appName)", comment: "Menu item that quits the app; the argument is the app name."),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        main.addItem(submenuItem(app))

        let edit = NSMenu(title: String(localized: "Edit", comment: "Main menu title."))
        edit.addItem(
            withTitle: String(localized: "Copy", comment: "Edit menu item."),
            action: #selector(NSText.copy(_:)),
            keyEquivalent: "c"
        )
        edit.addItem(
            withTitle: String(localized: "Select All", comment: "Edit menu item."),
            action: #selector(NSText.selectAll(_:)),
            keyEquivalent: "a"
        )
        main.addItem(submenuItem(edit))

        let window = NSMenu(title: String(localized: "Window", comment: "Main menu title."))
        window.addItem(
            withTitle: String(localized: "Close", comment: "Window menu item."),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        main.addItem(submenuItem(window))
        return main
    }

    @MainActor
    private static func submenuItem(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}
