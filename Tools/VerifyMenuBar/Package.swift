// swift-tools-version: 6.2
// The screenshot check behind `Tools/verify-menubar` and `make verify`.
// A developer tool, separate from IsletKit so it never ships in the app.
// The pixel checks live in MenuBarCheck, where tests reach them with
// generated PNGs; the executable only adds the live system adapter.

import PackageDescription

/// Warnings fail the build, as in IsletKit.
let strictSettings: [SwiftSetting] = [
    .treatAllWarnings(as: .error)
]

let package = Package(
    name: "VerifyMenuBar",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "verify-menubar", targets: ["verify-menubar"])
    ],
    targets: [
        .target(name: "MenuBarCheck", swiftSettings: strictSettings),
        .executableTarget(
            name: "verify-menubar",
            dependencies: ["MenuBarCheck"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "MenuBarCheckTests",
            dependencies: ["MenuBarCheck"],
            swiftSettings: strictSettings
        ),
    ]
)
