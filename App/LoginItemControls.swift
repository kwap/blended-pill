import Settings
import SwiftUI

/// The "Open at login" switch, the approval hint and a failed change.
///
/// Shown in Settings › General and in the first-run window. Flipping the
/// switch is the only way the app registers or unregisters its login item
/// (`LoginItemModel.setOn(_:)`). The views are siblings, so a `Form`
/// section shows them as rows and a stack shows them one below the other.
struct LoginItemControls: View {
    let loginItem: LoginItemModel

    var body: some View {
        Toggle(
            "Open at login",
            isOn: Binding(get: { loginItem.isOn }, set: { loginItem.setOn($0) })
        )
        if loginItem.needsApproval {
            VStack(alignment: .leading, spacing: 6) {
                Text(
                    """
                    macOS waits for your approval before it opens the app at login. Allow the app in the \
                    Login Items settings.
                    """
                )
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Button("Open Login Items Settings…") {
                    loginItem.openSystemSettings()
                }
            }
        }
        if let failure = loginItem.failure {
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text("Open at login could not be changed.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                }
                Text(verbatim: failure)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }
}
