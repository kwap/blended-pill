// swift-tools-version: 6.2
// All app logic lives in this package so it builds and tests with plain
// `swift test`. The module graph is documented in docs/ARCHITECTURE.md and
// docs/adr/0003-package-modules.md; change it only together with that ADR.

import PackageDescription

/// Settings applied to every target: Swift 6 language mode is implied by the
/// tools version; warnings fail the build, as in the app target.
let strictSettings: [SwiftSetting] = [
    .treatAllWarnings(as: .error)
]

/// A library module with its matching test target.
struct Module {
    let name: String
    let dependencies: [Target.Dependency]
    var resources: [Resource] = []
}

let modules: [Module] = [
    Module(name: "DisplayGeometry", dependencies: []),
    Module(name: "Settings", dependencies: []),
    Module(name: "WallpaperProcessing", dependencies: []),
    Module(name: "WallpaperService", dependencies: ["DisplayGeometry"]),
    Module(name: "Overlay", dependencies: ["DisplayGeometry"]),
    Module(
        name: "Coordinator",
        dependencies: [
            "DisplayGeometry",
            "Overlay",
            "Settings",
            "WallpaperProcessing",
            "WallpaperService",
        ],
        // The String Catalog with the status text for the UI.
        resources: [.process("Resources")]
    ),
]

let package = Package(
    name: "IsletKit",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "IsletKit", targets: modules.map(\.name))
    ],
    targets: modules.flatMap { module in
        [
            .target(
                name: module.name,
                dependencies: module.dependencies,
                resources: module.resources,
                swiftSettings: strictSettings
            ),
            .testTarget(
                name: "\(module.name)Tests",
                dependencies: [.target(name: module.name)],
                swiftSettings: strictSettings
            ),
        ]
    }
)
