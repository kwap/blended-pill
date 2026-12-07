import Coordinator
import Settings
import SwiftUI

/// The pages of the Settings window.
enum SettingsPage: Hashable {
    /// The effect, the displays it applies to, and its shape.
    case general
    /// What happens on each display, problems, and the wallpaper files.
    case displays
    /// Version and license.
    case about
}

/// The page the Settings window shows.
///
/// The status menu sets it.
@MainActor
@Observable
final class SettingsNavigation {
    /// The page shown.
    var page: SettingsPage = .general
}

/// What the Settings window asks AppKit to do.
struct SettingsActions {
    /// Asks for the wallpaper file of a display and remembers it.
    var chooseWallpaper: @MainActor (DisplayText) -> Void
    /// Shows a file in Finder.
    var reveal: @MainActor (URL) -> Void
}

/// The Settings window's content.
///
/// It reads the coordinator's status through a closure, so it can be shown
/// with any status. The text comes from `StatusText`, which the package
/// tests; this view only lays it out.
struct SettingsView: View {
    /// The preferences the controls bind to.
    let preferences: PreferencesModel
    /// The "Open at login" switch.
    let loginItem: LoginItemModel
    /// Reads the coordinator's status.
    ///
    /// Called during `body`, so the view follows an observable source.
    let status: @MainActor () -> CoordinatorStatus
    /// The page shown.
    @Bindable var navigation: SettingsNavigation
    /// The app's name, version and copyright.
    let identity: AppIdentity
    /// The AppKit actions.
    let actions: SettingsActions

    var body: some View {
        TabView(selection: $navigation.page) {
            Tab("General", systemImage: "gearshape", value: SettingsPage.general) {
                GeneralPane(preferences: preferences, loginItem: loginItem)
            }
            Tab("Displays", systemImage: "display", value: SettingsPage.displays) {
                DisplaysPane(preferences: preferences, status: status, actions: actions)
            }
            Tab("About", systemImage: "info.circle", value: SettingsPage.about) {
                AboutPane(identity: identity)
            }
        }
        .frame(width: 560, height: 620)
    }
}

// MARK: - General

/// The effect, opening at login, which displays get it, and its shape.
struct GeneralPane: View {
    @Bindable var preferences: PreferencesModel
    let loginItem: LoginItemModel

    var body: some View {
        Form {
            Section {
                Toggle("Black menu bar", isOn: $preferences.preferences.isEnabled)
            } footer: {
                Text("Makes the menu bar solid black, so the camera housing blends into it.")
                    .foregroundStyle(.secondary)
            }
            Section {
                LoginItemControls(loginItem: loginItem)
            }
            // The pickers' ForEach IDs tag the options. An explicit `.tag(_:)`
            // links a run-time availability check that calls dlsym, which
            // the private API scan rejects.
            Section {
                Picker("Apply to", selection: $preferences.preferences.displayScope) {
                    ForEach(DisplayScope.allCases, id: \.self) { scope in
                        switch scope {
                        case .cameraHousingOnly:
                            Text("Displays with a camera housing")
                        case .allDisplays:
                            Text("All displays")
                        }
                    }
                }
                .pickerStyle(.radioGroup)
            }
            Section {
                cornerRadius
                Picker("Safety margin", selection: $preferences.preferences.safetyMargin) {
                    ForEach(Array(Preferences.safetyMarginRange), id: \.self) { margin in
                        if margin == 0 {
                            Text("None")
                        } else {
                            Text("\(margin) px")
                        }
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Shape")
            } footer: {
                Text(
                    """
                    The corners are black curves below the menu bar at both screen edges. They hide the \
                    wallpaper beside the rounded top corners of windows that fill the screen; 0 pt turns them \
                    off. The safety margin adds rows of black pixels below the menu bar, in case a thin line \
                    of wallpaper shows there.
                    """
                )
                .foregroundStyle(.secondary)
            }
            // macOS lets the app set the wallpaper of the Space a display
            // shows only, so other Spaces are restored when they are shown.
            Section {
                Group {
                    Text(
                        """
                        Turning the black menu bar off or quitting puts your original wallpaper back on the Space \
                        each display shows. Other Spaces get theirs back when you next visit them while the app \
                        runs with the black menu bar off.
                        """
                    )
                    Text(
                        """
                        Before you remove the app, turn the black menu bar off and visit every Space on every \
                        display, so all your original wallpapers are back. Removing the app can also remove its \
                        baked wallpapers, and a Space that still shows one then loses its wallpaper.
                        """
                    )
                }
                .foregroundStyle(.secondary)
            } header: {
                Text("Your original wallpapers")
            }
        }
        .formStyle(.grouped)
    }

    private var cornerRadius: some View {
        let radius = preferences.preferences.cornerRadius
        return LabeledContent("Corner radius") {
            HStack {
                Text("\(radius, format: .number.precision(.fractionLength(0...1))) pt")
                    .monospacedDigit()
                    .accessibilityHidden(true)
                Stepper(
                    "Corner radius",
                    value: $preferences.preferences.cornerRadius,
                    in: Preferences.cornerRadiusRange,
                    step: 2
                )
                .labelsHidden()
                .accessibilityValue(Text("\(radius, format: .number.precision(.fractionLength(0...1))) points"))
                Button("Default") {
                    preferences.preferences.cornerRadius = Preferences.defaultCornerRadius
                }
                .disabled(radius == Preferences.defaultCornerRadius)
                .accessibilityLabel(Text("Use the default corner radius"))
            }
        }
    }
}

// MARK: - Displays

/// What happens on each display, problems, and the chosen wallpaper files.
struct DisplaysPane: View {
    let preferences: PreferencesModel
    let status: @MainActor () -> CoordinatorStatus
    let actions: SettingsActions

    var body: some View {
        let text = StatusText(status: status(), preferences: preferences.preferences) { id in
            preferences.chosenWallpaper(forDisplay: id)
        }
        Form {
            if let problem = text.ledgerProblem {
                Section {
                    ProblemView(problem: problem, actions: actions)
                }
            }
            if let hint = text.legibilityHint {
                Section {
                    Label {
                        Text(hint)
                    } icon: {
                        Image(systemName: "textformat").accessibilityHidden(true)
                    }
                }
            }
            if let hint = text.accessibilityHint {
                Section {
                    Label {
                        Text(hint)
                    } icon: {
                        Image(systemName: "accessibility").accessibilityHidden(true)
                    }
                }
            }
            ForEach(text.displays) { display in
                Section {
                    DisplayRow(display: display, preferences: preferences, actions: actions)
                } header: {
                    Text(verbatim: display.name)
                }
            }
            if text.displays.isEmpty {
                Text("No displays found.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Text(
                    """
                    The black bar is baked into a copy of the wallpaper file a display shows, and the copy is \
                    shown in its place. When that file may not be read, use Allow Access to File… and choose \
                    the same file. Only the file the display shows, with Fill Screen, gets the black bar. \
                    Allowing access does not change your wallpaper; pick wallpapers in System Settings › \
                    Wallpaper.
                    """
                )
                .foregroundStyle(.secondary)
                // macOS does not tell apps whether a picture is part of a
                // rotation, so the app cannot avoid it; it can only warn.
                Text(
                    """
                    If System Settings changes a display’s picture from a folder or album (Change picture), \
                    baking the current picture ends that rotation, and turning the black menu bar off brings \
                    back only that picture. Choose the folder or album again in System Settings › Wallpaper to \
                    rotate again.
                    """
                )
                .foregroundStyle(.secondary)
            } header: {
                Text("Wallpaper files")
            }
        }
        .formStyle(.grouped)
    }
}

/// One display: its state, problems, and its chosen file.
struct DisplayRow: View {
    let display: DisplayText
    let preferences: PreferencesModel
    let actions: SettingsActions

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(display.summary).font(.headline)
            } icon: {
                LevelIcon(level: display.level)
            }
            Text(display.explanation)
                .foregroundStyle(.secondary)
            if let failure = display.failure {
                Text(verbatim: failure)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .combine)
        if let problem = display.restoreProblem {
            ProblemView(problem: problem, actions: actions)
        }
        HStack {
            if let chosen = display.chosenFile {
                Text(chosen)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if display.hasChosenFile {
                Button("Forget Choice") {
                    preferences.preferences.wallpaperBookmarks[display.displayID] = nil
                }
                .accessibilityLabel(Text("Forget the wallpaper chosen for \(display.name)"))
            }
            chooseButton
        }
    }

    @ViewBuilder private var chooseButton: some View {
        // Named for what it does: choosing a file gives access to it, and
        // never changes the wallpaper.
        let button = Button("Allow Access to File…") {
            actions.chooseWallpaper(display)
        }
        .accessibilityLabel(Text("Allow access to the wallpaper file of \(display.name)"))
        if display.requestedFile != nil {
            button.buttonStyle(.borderedProminent)
        } else {
            button
        }
    }
}

/// A problem, the system's words for it, and a Finder button for a file.
struct ProblemView: View {
    let problem: StatusProblem
    let actions: SettingsActions

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text(problem.message)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
            }
            if let detail = problem.detail {
                Text(verbatim: detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if let file = problem.file {
                Button("Show in Finder") {
                    actions.reveal(file)
                }
            }
        }
    }
}

/// The icon for a display's level.
///
/// The summary next to it says the same in words, so VoiceOver skips it.
struct LevelIcon: View {
    let level: DisplayText.Level

    var body: some View {
        Group {
            switch level {
            case .full:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .working:
                Image(systemName: "hourglass").foregroundStyle(.secondary)
            case .partial:
                Image(systemName: "circle.lefthalf.filled").foregroundStyle(.yellow)
            case .off:
                Image(systemName: "circle.slash").foregroundStyle(.secondary)
            case .problem:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
        .accessibilityHidden(true)
    }
}
