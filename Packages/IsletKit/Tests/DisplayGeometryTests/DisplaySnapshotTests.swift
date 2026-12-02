import CoreGraphics
import DisplayGeometry
import Foundation
import Testing

@Suite("Camera housing")
struct CameraHousingTests {
    @Test("The built-in display has a camera housing, the external one does not")
    func builtInAndExternal() {
        #expect(ScreenMetrics.builtIn().hasCameraHousing)
        #expect(!ScreenMetrics.external().hasCameraHousing)
    }

    @Test("An auxiliary top area alone marks a housing")
    func auxiliaryAreaOnly() {
        var screen = ScreenMetrics.builtIn()
        screen.safeAreaTop = 0
        screen.auxiliaryTopRightArea = nil
        #expect(screen.hasCameraHousing)
    }
}

@Suite("Menu bar height")
struct MenuBarHeightTests {
    @Test("A shown menu bar is measured from the visible frame, not the 40 pt housing")
    func shownMenuBarOnTargetMac() {
        let screen = ScreenMetrics.builtIn()
        let snapshot = DisplaySnapshot(screens: [screen], reportedMenuBarHeight: 45)
        #expect(snapshot.menuBarHeight(of: screen) == 45)
    }

    @Test(
        "A hidden menu bar uses the reported height, whether AppKit reserves nothing or the housing",
        arguments: [0.0, 40.0])
    func hiddenMenuBar(reservedTop: Double) {
        let screen = ScreenMetrics.builtIn(reservedTop: reservedTop)
        let snapshot = DisplaySnapshot(screens: [screen], reportedMenuBarHeight: 45)
        #expect(snapshot.menuBarHeight(of: screen) == 45)
    }

    @Test(
        "With no usable reported height, a hidden menu bar falls back to the housing",
        arguments: [nil, 0.0, -1.0, .nan, .infinity] as [Double?])
    func hiddenMenuBarWithoutReport(reported: Double?) {
        let screen = ScreenMetrics.builtIn(reservedTop: 0)
        let snapshot = DisplaySnapshot(screens: [screen], reportedMenuBarHeight: reported)
        #expect(snapshot.menuBarHeight(of: screen) == 40)
    }

    @Test("An external display keeps its own menu bar height")
    func externalDisplay() {
        let builtIn = ScreenMetrics.builtIn()
        let external = ScreenMetrics.external()
        let snapshot = DisplaySnapshot(screens: [builtIn, external], reportedMenuBarHeight: 45)
        #expect(snapshot.menuBarHeight(of: external) == 24)
        #expect(snapshot.menuBarHeight(of: builtIn) == 45)
    }

    @Test("Without separate Spaces only the primary screen has a menu bar")
    func sharedSpaces() {
        let builtIn = ScreenMetrics.builtIn()
        let external = ScreenMetrics.external(reservedTop: 0)
        let snapshot = DisplaySnapshot(
            screens: [builtIn, external],
            screensHaveSeparateSpaces: false,
            reportedMenuBarHeight: 45
        )
        #expect(snapshot.menuBarHeight(of: builtIn) == 45)
        #expect(snapshot.menuBarHeight(of: external) == 0)
        #expect(snapshot.blackoutShape(for: external) == nil)
    }

    @Test("A screen with no menu bar and no housing gets no shape")
    func noMenuBarAnywhere() {
        let screen = ScreenMetrics.external(reservedTop: 0)
        let snapshot = DisplaySnapshot(screens: [screen])
        #expect(snapshot.blackoutShape(for: screen) == nil)
    }

    @Test("The shape uses the menu bar height and the default 28 pt fillet")
    func shapeForTargetMac() throws {
        let screen = ScreenMetrics.builtIn()
        let snapshot = DisplaySnapshot(screens: [screen], reportedMenuBarHeight: 45)
        let shape = try #require(snapshot.blackoutShape(for: screen))
        #expect(shape.stripHeight == 45)
        #expect(shape.filletRadius == 28)
        #expect(snapshot.blackoutShape(for: screen, filletRadius: 0)?.filletRadius == 0)
    }
}

@Suite("Display identifier")
struct DisplayIDTests {
    @Test("Persists as a plain string")
    func codesAsString() throws {
        let id = DisplayID(rawValue: "37D8832A-2D66-02CA-B9F7-8F30A301B230")
        let data = try JSONEncoder().encode([id])
        #expect(String(bytes: data, encoding: .utf8) == #"["37D8832A-2D66-02CA-B9F7-8F30A301B230"]"#)
        #expect(try JSONDecoder().decode([DisplayID].self, from: data) == [id])
    }
}
