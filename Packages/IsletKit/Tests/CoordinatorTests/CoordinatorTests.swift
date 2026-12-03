import AppKit
import DisplayGeometry
import Foundation
import Settings
import Testing
import WallpaperProcessing
import WallpaperService

@testable import Coordinator

/// Which displays get the overlay, which get a baked wallpaper too, and why
/// the others get the overlay only.
@MainActor
@Suite("Per-display policy")
struct CoordinatorTests {
    @Test("A readable Fill Screen image on the built-in display is baked and set, with the overlay")
    func bakesBuiltIn() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)

        let coordinator = await rig.started()

        let calls = await rig.baker.calls
        #expect(calls.count == 1)
        #expect(
            calls.first?.parameters
                == BakeParameters(screenWidth: 3472, screenHeight: 2266, stripHeight: 90, filletRadius: 56)
        )
        let baked = try #require(rig.desktop.shown(on: builtIn)?.url)
        #expect(baked.deletingLastPathComponent().standardizedFileURL == rig.folder.baked.standardizedFileURL)
        #expect(rig.desktop.shown(on: builtIn)?.options == fill)
        #expect(rig.ledgerEntries.map(\.original.url) == [dunes])
        #expect(rig.windows.shown.map(\.frame) == [CGRect(x: 0, y: 1060, width: 1736, height: 73)])
        #expect(coordinator.state(of: builtIn) == .baked)
    }

    @Test("By default an external display without a camera housing gets nothing; with all displays it does")
    func displayScope() async throws {
        let rig = try Rig(screens: [builtInScreen, externalScreen])
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        rig.desktop.attach(external, showing: try rig.folder.picture("Beach.jpg"))

        let coordinator = await rig.started()

        #expect(coordinator.state(of: external) == .inactive(.notSelected))
        #expect(rig.windows.shown.count == 1)
        #expect(rig.desktop.shown(on: external)?.url?.lastPathComponent == "Beach.jpg")

        rig.preferences.preferences.displayScope = .allDisplays
        await coordinator.settle()

        #expect(coordinator.state(of: external) == .baked)
        #expect(rig.windows.shown.count == 2)
        let externalBake = await rig.baker.calls.last?.parameters
        #expect(
            externalBake == BakeParameters(screenWidth: 1920, screenHeight: 1080, stripHeight: 24, filletRadius: 28))
    }

    @Test("The corner radius and safety margin reach both the overlay and the bake")
    func radiusAndMargin() async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        rig.preferences.preferences.cornerRadius = 12
        rig.preferences.preferences.safetyMargin = 2

        let coordinator = await rig.started()

        #expect(coordinator.state(of: builtIn) == .baked)
        let shape = try #require(rig.windows.shown.first)
        #expect(shape.stripHeight == 46)
        #expect(shape.filletRadius == 12)
        let parameters = await rig.baker.calls.first?.parameters
        #expect(
            parameters
                == BakeParameters(
                    screenWidth: 3472, screenHeight: 2266, stripHeight: 90, filletRadius: 24, safetyMargin: 2)
        )
    }

    @Test(
        "Wallpapers the app cannot bake get the overlay only, with the reason",
        arguments: [
            ("/System/Library/CoreServices/DefaultDesktop.heic", OverlayOnlyReason.systemWallpaper),
            ("/Users/someone/Library/Application Support/com.apple.mobileAssetDesktop/Catalina.heic", .systemWallpaper),
            ("/Users/someone/Movies/Beach.mov", .video),
            (
                "/Users/someone/Pictures/Elsewhere.jpg",
                .needsFileAccess(URL(filePath: "/Users/someone/Pictures/Elsewhere.jpg"))
            ),
        ])
    func overlayOnly(path: String, reason: OverlayOnlyReason) async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: URL(filePath: path))

        let coordinator = await rig.started()

        #expect(coordinator.state(of: builtIn) == .overlayOnly(reason))
        #expect(rig.windows.shown.count == 1)
        #expect(await rig.baker.calls.isEmpty)
        #expect(rig.desktop.sets.isEmpty)
    }

    @Test(
        "Only Fill Screen is baked: other placements get the overlay only",
        arguments: [
            fit,
            WallpaperOptions(imageScaling: 1),
            WallpaperOptions(imageScaling: 2, allowClipping: true),
            WallpaperOptions(),
        ])
    func placement(options: WallpaperOptions) async throws {
        let rig = try Rig()
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"), options: options)

        let coordinator = await rig.started()

        #expect(coordinator.state(of: builtIn) == .overlayOnly(.notFillScreen))
        #expect(await rig.baker.calls.isEmpty)
        #expect(rig.desktop.sets.isEmpty)
    }

    @Test("A wallpaper outside the sandbox is baked once the user chooses it, with access held")
    func chosenFile() async throws {
        let rig = try Rig()
        let beach = try rig.folder.picture("Beach.jpg")
        try rig.bookmarks.protect(beach)
        rig.desktop.attach(builtIn, showing: beach)
        let coordinator = await rig.started()
        #expect(coordinator.state(of: builtIn) == .overlayOnly(.needsFileAccess(beach)))

        try rig.choose(beach, for: builtIn)
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(await rig.baker.calls.map(\.sourceWasReadable) == [true])
        let recorded = try #require(rig.ledgerEntries.first?.original)
        #expect(recorded.url == beach)
        #expect(recorded.bookmark == rig.preferences.preferences.wallpaperBookmarks[builtIn.rawValue])
        // Access ends with the work.
        #expect(!FileManager.default.isReadableFile(atPath: beach.path))
    }

    @Test("A file the baker cannot read as an image is reported, not retried, and retried on refresh")
    func unsupported() async throws {
        let rig = try Rig()
        let scan = try rig.folder.picture("Scan.tiff")
        rig.desktop.attach(builtIn, showing: scan)
        await rig.baker.fail(with: .unsupportedFormat("TIFF"))

        let coordinator = await rig.started()
        rig.events.send(.activeSpaceChanged)
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .overlayOnly(.unsupportedFile(scan)))
        #expect(await rig.baker.calls.count == 1)

        await rig.baker.fail(with: nil)
        coordinator.refresh()
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(await rig.baker.calls.count == 2)
    }

    @Test(
        "A failure is retried after waking, a returning session or a screen change",
        arguments: [SystemEvent.systemDidWake, .screensDidWake, .sessionDidBecomeActive, .screenParametersChanged])
    func retryOnEvent(event: SystemEvent) async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        await rig.baker.fail(with: .sourceNotReadable(dunes))
        let coordinator = await rig.started()
        #expect(coordinator.state(of: builtIn) == .overlayOnly(.needsFileAccess(dunes)))

        await rig.baker.fail(with: nil)
        rig.events.send(event)
        await coordinator.settle()

        #expect(coordinator.state(of: builtIn) == .baked)
        #expect(await rig.baker.calls.count == 2)
    }

    @Test("A failed set is reported and the original stays")
    func setFails() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        rig.desktop.attach(builtIn, showing: dunes)
        rig.desktop.refusesSets = true

        let coordinator = await rig.started()

        guard case .overlayOnly(.failed) = coordinator.state(of: builtIn) else {
            Issue.record("Expected a failure, got \(String(describing: coordinator.state(of: builtIn)))")
            return
        }
        #expect(rig.desktop.shown(on: builtIn)?.url == dunes)
    }

    @Test("Copies of one picture, and one picture with two fill colors, get files of their own")
    func distinctFiles() async throws {
        let rig = try Rig()
        let dunes = try rig.folder.picture("Dunes.heic")
        let copy = try rig.folder.picture("Dunes copy.heic")
        let black = WallpaperOptions(
            imageScaling: 3, allowClipping: true, fillColor: RGBColor(red: 0, green: 0, blue: 0))
        rig.desktop.attach(
            builtIn,
            spaces: [
                DesktopImage(url: dunes, options: fill),
                DesktopImage(url: dunes, options: black),
                DesktopImage(url: copy, options: fill),
            ]
        )

        let coordinator = await rig.started()
        for space in 1...2 {
            rig.desktop.switchSpace(of: builtIn, to: space)
            rig.events.send(.activeSpaceChanged)
            await coordinator.settle()
            #expect(coordinator.state(of: builtIn) == .baked)
        }

        // The fake baker names files by source name, so the copy's name
        // differs anyway; the variants show the real names would too.
        #expect(Set(await rig.baker.calls.compactMap(\.variant)).count == 3)
        #expect(Set(rig.ledgerEntries.map(\.processedFile)).count == 3)
        #expect(rig.ledgerEntries.map(\.original.url) == [dunes, dunes, copy])
    }

    @Test("Two screens with the same display ID: the second is left alone")
    func duplicateIDs() async throws {
        var twin = externalScreen
        twin.id = builtIn
        let rig = try Rig(screens: [builtInScreen, twin])
        rig.preferences.preferences.displayScope = .allDisplays
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))

        let coordinator = await rig.started()

        #expect(coordinator.status.displays.map(\.state) == [.baked, .inactive(.duplicateDisplayID)])
        #expect(rig.windows.shown.count == 1)
    }

    @Test("Each display's status carries the name the system gives it, for the UI")
    func displayNames() async throws {
        var named = builtInScreen
        named.name = "Built-in Display"
        let rig = try Rig(screens: [named, externalScreen])
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))

        let coordinator = await rig.started()

        #expect(coordinator.status.displays.map(\.name) == ["Built-in Display", ""])
    }

    @Test("A display without a menu bar gets no shape")
    func noMenuBar() async throws {
        let rig = try Rig(screens: [externalScreen, builtInScreen])
        rig.displays.current.screensHaveSeparateSpaces = false
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))

        let coordinator = await rig.started()

        #expect(coordinator.state(of: builtIn) == .inactive(.noMenuBar))
        #expect(rig.windows.shown.isEmpty)
        #expect(await rig.baker.calls.isEmpty)
    }

    @Test("Dark menu bar text over an overlay-only display shows the legibility hint")
    func legibilityHint() async throws {
        let rig = try Rig(screens: [builtInScreen, externalScreen])
        rig.preferences.preferences.displayScope = .allDisplays
        rig.desktop.attach(builtIn, showing: try rig.folder.picture("Dunes.heic"))
        rig.desktop.attach(external, showing: URL(filePath: "/Users/someone/Movies/Beach.mov"))
        let coordinator = await rig.started()

        coordinator.menuBarTextDidChange(.light)
        #expect(!coordinator.status.showsLegibilityHint)
        coordinator.menuBarTextDidChange(.dark)
        #expect(coordinator.status.showsLegibilityHint)

        rig.desktop.userChooses(try rig.folder.picture("Night.heic"), on: external)
        coordinator.refresh()
        await coordinator.settle()
        #expect(!coordinator.status.showsLegibilityHint)
    }

    @Test("The status item appearance maps to the menu bar text color")
    func menuBarText() throws {
        #expect(MenuBarText(statusItemAppearance: try #require(NSAppearance(named: .vibrantDark))) == .light)
        #expect(MenuBarText(statusItemAppearance: try #require(NSAppearance(named: .vibrantLight))) == .dark)
    }
}
