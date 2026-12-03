import AppKit
import Settings
import SwiftUI

/// The first-run window's content: what the app does and changes, the
/// "Open at login" switch, and the button that turns the effect on.
///
/// The effect is off on a new install, so nothing on screen changes until
/// the user clicks the turn-on button here or uses the menu (ADR 0009).
struct WelcomeView: View {
    /// The preferences, to show whether the effect is on already.
    let preferences: PreferencesModel
    /// The "Open at login" switch, off on a new install.
    let loginItem: LoginItemModel
    /// The app's name.
    let identity: AppIdentity
    /// Ends the first run and closes the window; `true` turns the effect on.
    let finish: @MainActor (_ turnOn: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            WelcomeItem(
                symbol: "photo.on.rectangle",
                title: "A copy of your wallpaper gets the black bar",
                text: """
                    When a display shows your own picture with Fill Screen, the app bakes the black bar into a \
                    copy of the picture and shows the copy as the wallpaper. Your picture itself is not changed, \
                    and dynamic wallpapers keep changing through the day.
                    """
            )
            WelcomeItem(
                symbol: "arrow.uturn.backward.circle",
                title: "Your original wallpaper comes back",
                text: """
                    Turning the black menu bar off or quitting puts your original wallpaper back on the Space \
                    each display shows. macOS lets apps change the wallpaper of that Space only, so other Spaces \
                    get theirs back when you next visit them while the app runs with the black menu bar off.
                    """
            )
            WelcomeItem(
                symbol: "menubar.rectangle",
                title: "Some wallpapers stay as they are",
                text: """
                    Apple's wallpapers, videos, and pictures shown other than with Fill Screen are not replaced. \
                    A black bar drawn over them covers the menu bar area instead. Over a bright wallpaper, the \
                    menu bar text may then turn dark.
                    """
            )
            WelcomeItem(
                symbol: "lock.open",
                title: "Access to your wallpaper file",
                text: """
                    The App Sandbox keeps the app from reading most of your files. When a display needs its \
                    wallpaper file, Settings › Displays says so: click Allow Access to File… and choose that same \
                    file. This does not change your wallpaper.
                    """
            )
            Divider()
            LoginItemControls(loginItem: loginItem)
            Divider()
            footer
        }
        .padding(24)
        .frame(width: 560)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Welcome to \(identity.name)")
                    .font(.title.bold())
                Text("A solid black menu bar, so the camera housing blends into it.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        if preferences.preferences.isEnabled {
            // Turned on from the menu while this window was open.
            HStack {
                Text("The black menu bar is on. You can turn it off at any time from the menu bar.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Done") {
                    finish(false)
                }
                .keyboardShortcut(.defaultAction)
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text(
                    """
                    Nothing changes on your screen until you turn the black menu bar on. You can turn it off at \
                    any time from the menu bar.
                    """
                )
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Not Now") {
                        finish(false)
                    }
                    .keyboardShortcut(.cancelAction)
                    Button("Turn On Black Menu Bar") {
                        finish(true)
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }
}

/// One point of the introduction: a symbol, a title and a paragraph.
private struct WelcomeItem: View {
    let symbol: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(text)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
