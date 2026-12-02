import AppKit
import SwiftUI

/// The app's entry point and composition root.
///
/// The app is an agent (`LSUIElement`): no Dock icon, only a menu bar extra.
/// All logic lives in the IsletKit package; this target only wires it to
/// SwiftUI scenes. See docs/ARCHITECTURE.md.
@main
struct BlendedPillApp: App {
    var body: some Scene {
        MenuBarExtra(AppIdentity.main.name, systemImage: "capsule.fill") {
            StatusMenu()
        }
        Settings {
            AboutView(identity: .main)
        }
    }
}

/// The menu shown by the status item.
struct StatusMenu: View {
    var body: some View {
        SettingsLink {
            Text("Settings…")
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quit \(AppIdentity.main.name)") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

/// Name, version and copyright, until the settings UI exists.
struct AboutView: View {
    let identity: AppIdentity

    var body: some View {
        VStack(spacing: 8) {
            Text(identity.name)
                .font(.title2)
            Text("Version \(identity.version) (\(identity.build))")
                .foregroundStyle(.secondary)
            Text(identity.copyright)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(minWidth: 320)
    }
}
