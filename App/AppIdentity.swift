import Foundation

/// The app's identity as built into its Info.plist.
///
/// The values come from `Config/Identity.xcconfig` at build time, so code
/// never repeats the app name, bundle ID or version.
struct AppIdentity {
    /// User-visible app name.
    let name: String
    /// Marketing version, for example "0.1.0".
    let version: String
    /// Build number.
    let build: String
    /// Copyright line.
    let copyright: String

    /// Reads the identity from a bundle's Info.plist.
    init(bundle: Bundle) {
        func value(_ key: String) -> String {
            bundle.object(forInfoDictionaryKey: key) as? String ?? ""
        }
        let displayName = value("CFBundleDisplayName")
        name = displayName.isEmpty ? value("CFBundleName") : displayName
        version = value("CFBundleShortVersionString")
        build = value("CFBundleVersion")
        copyright = value("NSHumanReadableCopyright")
    }

    /// The identity of the running app.
    static let main = AppIdentity(bundle: .main)
}
