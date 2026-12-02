/// A stable identifier for one display, for persisting per-display state.
///
/// The live value comes from ``DisplayID/init(displayID:)``: the display's
/// ColorSync UUID, which stays the same across reboots and reconnection,
/// unlike a `CGDirectDisplayID`. It encodes as a plain string, so it can be
/// stored in `UserDefaults` or JSON as is.
public struct DisplayID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
    /// The identifier text, for example `"37D8832A-2D66-02CA-B9F7-8F30A301B230"`.
    public let rawValue: String

    /// Wraps a stored identifier.
    ///
    /// - Parameter rawValue: An identifier read back from storage, or any
    ///   unique text in tests.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The identifier text.
    public var description: String { rawValue }
}
