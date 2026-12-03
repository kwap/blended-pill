import SwiftUI

/// Name, version, copyright and the license.
struct AboutPane: View {
    let identity: AppIdentity
    @State private var showsLicense = false

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "capsule.fill")
                .font(.system(size: 44))
                .accessibilityHidden(true)
            Text(verbatim: identity.name)
                .font(.title.bold())
            Text("Version \(identity.version) (\(identity.build))")
                .foregroundStyle(.secondary)
            Text(verbatim: identity.copyright)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text(
                """
                \(identity.name) is free software: you can redistribute it and/or modify it under the terms of \
                the GNU General Public License, version 3, as published by the Free Software Foundation. It is \
                distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the \
                implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General \
                Public License for more details.
                """
            )
            .font(.callout)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 440)
            Button("View License…") {
                showsLicense = true
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showsLicense) {
            LicenseView()
        }
    }
}

/// The full GPL-3.0 text, from the `LICENSE` file in the app bundle.
struct LicenseView: View {
    @Environment(\.dismiss) private var dismiss
    private let license = Bundle.main.url(forResource: "LICENSE", withExtension: nil)
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GNU General Public License, version 3")
                .font(.headline)
            ScrollView {
                Group {
                    if let license {
                        Text(verbatim: license)
                            .font(.system(.callout, design: .monospaced))
                    } else {
                        Text(
                            "The license text is missing from this copy. Read it at https://www.gnu.org/licenses/gpl-3.0.html."
                        )
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 620, height: 520)
    }
}
