// Tests for the WallpaperProcessing module. Image fixtures are generated in
// code (Fixtures.swift), never checked in. This file covers bad input;
// WallpaperBakerTests covers bakes, BlackoutLayoutTests the geometry.

import CoreGraphics
import Foundation
import Testing

@testable import WallpaperProcessing

/// Bad input fails with a clear error and leaves nothing in the cache.
@Suite("Bad input")
struct BadInputTests {
    static let parameters = WallpaperBakerTests.parameters

    @Test("A missing file is reported as missing")
    func missingFile() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("missing.heic")

        await #expect(throws: WallpaperProcessingError.sourceNotFound(source)) {
            try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)
        }
        #expect(workspace.cachedFiles().isEmpty)
    }

    @Test("Empty, random and folder sources are not images", arguments: ["empty", "random", "folder"])
    func notAnImage(kind: String) async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("bad.heic")
        switch kind {
        case "empty":
            try Data().write(to: source)
        case "random":
            try Data((0..<4096).map { UInt8(truncatingIfNeeded: $0 &* 7919 &+ 13) }).write(to: source)
        default:
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: false)
        }

        await #expect(throws: WallpaperProcessingError.notAnImage(source)) {
            try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)
        }
        #expect(workspace.cachedFiles().isEmpty)
    }

    @Test("A truncated HEIC fails without leaving a partial file")
    func truncatedHEIC() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("truncated.heic")
        try Fixture.write([try Fixture.frame(width: 640, height: 400)], to: source)
        let data = try Data(contentsOf: source)
        try data.prefix(data.count / 2).write(to: source)

        await #expect(throws: WallpaperProcessingError.frameNotDecodable(index: 0)) {
            try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)
        }
        #expect(workspace.cachedFiles().isEmpty)
    }

    @Test("Other image formats are named in the error")
    func unsupportedFormat() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("image.gif")
        try Fixture.write([try Fixture.frame(width: 64, height: 40)], to: source, type: "com.compuserve.gif")

        await #expect(throws: WallpaperProcessingError.unsupportedFormat("com.compuserve.gif")) {
            try await WallpaperBaker(cacheDirectory: workspace.cache).bake(source, with: Self.parameters)
        }
    }

    @Test(
        "Out-of-range parameters are rejected before the file is read",
        arguments: [
            BakeParameters(screenWidth: 0, screenHeight: 800, stripHeight: 60, filletRadius: 0),
            BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: 0, filletRadius: 0),
            BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: 60, filletRadius: 0, safetyMargin: 3),
            BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: 60, filletRadius: 0, safetyMargin: -1),
            BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: 60, filletRadius: -1),
            BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: 60, filletRadius: 641),
            BakeParameters(screenWidth: 1280, screenHeight: 800, stripHeight: 800, filletRadius: 0),
            // Sums and products that would overflow Int are rejected, not trapped.
            BakeParameters(screenWidth: 1280, screenHeight: .max, stripHeight: .max, filletRadius: 0, safetyMargin: 2),
            BakeParameters(screenWidth: .max, screenHeight: .max, stripHeight: 60, filletRadius: .max),
            BakeParameters(screenWidth: .max, screenHeight: .max, stripHeight: .max - 10, filletRadius: .max / 2),
        ])
    func invalidParameters(_ parameters: BakeParameters) async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let baker = WallpaperBaker(cacheDirectory: workspace.cache)

        let error = await #expect(throws: WallpaperProcessingError.self) {
            try await baker.bake(workspace.file("none.heic"), with: parameters)
        }
        guard case .invalidParameters(let reason) = error else {
            Issue.record("expected invalidParameters, got \(String(describing: error))")
            return
        }
        #expect(error?.errorDescription?.contains(reason) == true)
    }

    @Test(
        "A cache that cannot be written fails with writeFailed and leaves no file",
        arguments: [
            (name: "cache is a file", step: "cannot prepare the cache folder"),
            (name: "cache is read-only", step: "cannot move the result into the cache"),
        ])
    func writeFailed(name: String, step: String) async throws {
        let workspace = try Workspace()
        let cache = workspace.cache
        defer {
            // Make the folder writable again so the workspace can be removed.
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cache.path)
            workspace.remove()
        }
        let source = workspace.file("static.png")
        try Fixture.write([try Fixture.frame(width: 64, height: 40)], to: source, type: "public.png")
        if name == "cache is a file" {
            // The folder cannot be created.
            try Data("not a folder".utf8).write(to: cache)
        } else {
            // The folder exists, so the bake runs, but the result cannot move in.
            try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: cache.path)
        }

        let error = await #expect(throws: WallpaperProcessingError.self) {
            try await WallpaperBaker(cacheDirectory: cache).bake(source, with: Self.parameters)
        }

        guard case .writeFailed(let reason) = error else {
            Issue.record("expected writeFailed, got \(String(describing: error))")
            return
        }
        #expect(reason.hasPrefix(step), "\(reason)")
        #expect(error?.errorDescription?.contains(reason) == true)
        #expect(workspace.cachedFiles().isEmpty)
    }

    @Test("A cancelled bake stops and leaves nothing in the cache")
    func cancellation() async throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = workspace.file("static.heic")
        try Fixture.write([try Fixture.frame(width: 640, height: 400)], to: source)
        let baker = WallpaperBaker(cacheDirectory: workspace.cache)

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await baker.bake(source, with: Self.parameters)
        }

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(workspace.cachedFiles().isEmpty)
    }
}
