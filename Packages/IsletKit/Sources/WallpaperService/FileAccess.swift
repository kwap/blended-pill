import Foundation

/// Gives the app access to a user file outside its container while it
/// checks or sets that file as the wallpaper.
///
/// In the App Sandbox the app can read a user's wallpaper only through a
/// security-scoped bookmark. The coordinator implements this with the
/// bookmarks from `Settings`: resolve, start access, run `body`, stop
/// access. ``DirectFileAccess`` grants nothing and suits files the app can
/// always read.
///
/// The provider only grants access. The service still reads and sets the
/// URL it was given, even when the bookmark now resolves elsewhere.
@MainActor
public protocol FileAccessProviding {
    /// Runs `body` while the app may read the file.
    ///
    /// - Parameters:
    ///   - url: The file to read or set as wallpaper.
    ///   - bookmark: The bookmark recorded for the file, if any: the bytes
    ///     passed to ``WallpaperChanger/apply(_:to:options:originalBookmark:)``.
    ///     `nil` when none is known; an implementation may then look one up
    ///     by URL.
    ///   - body: The work that needs access.
    /// - Returns: The result of `body`.
    /// - Throws: An error when access cannot be granted, or the error from `body`.
    func withAccess<Value>(to url: URL, bookmark: Data?, _ body: () throws -> Value) throws -> Value
}

/// File access without security scope: `body` just runs.
public struct DirectFileAccess: FileAccessProviding {
    /// Creates the provider.
    public init() {}

    /// Runs `body` with the access the app already has.
    ///
    /// - Parameters:
    ///   - url: Ignored.
    ///   - bookmark: Ignored.
    ///   - body: The work to run.
    /// - Returns: The result of `body`.
    /// - Throws: The error from `body`.
    public func withAccess<Value>(to url: URL, bookmark: Data?, _ body: () throws -> Value) throws -> Value {
        try body()
    }
}
