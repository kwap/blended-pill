import Foundation

/// Where ``PreferencesModel`` keeps its values: the subset of `UserDefaults`
/// it uses.
///
/// Values are property list types (`Bool`, `Int`, `Double`, `String`,
/// `Data`, and arrays and dictionaries of them). The live store is
/// `UserDefaults.standard`; tests and previews use ``InMemoryKeyValueStore``.
public protocol KeyValueStore: AnyObject {
    /// Returns the value stored for a key, or `nil` if there is none.
    ///
    /// - Parameter defaultName: The key.
    /// - Returns: The stored property list value.
    func object(forKey defaultName: String) -> Any?

    /// Stores a value for a key, or removes the key when the value is `nil`.
    ///
    /// - Parameters:
    ///   - value: A property list value, or `nil`.
    ///   - defaultName: The key.
    func set(_ value: Any?, forKey defaultName: String)
}

extension UserDefaults: KeyValueStore {}

/// A ``KeyValueStore`` that lives in memory, for tests and SwiftUI previews.
///
/// Like `UserDefaults`, it stores a property list copy of each value, so
/// numbers come back as `NSNumber` and a value that is not a property list
/// stops the program.
public final class InMemoryKeyValueStore: KeyValueStore {
    private var values: [String: Any] = [:]

    /// Creates an empty store.
    public init() {}

    /// Returns the value stored for a key, or `nil` if there is none.
    ///
    /// - Parameter defaultName: The key.
    /// - Returns: The stored property list value.
    public func object(forKey defaultName: String) -> Any? {
        values[defaultName]
    }

    /// Stores a property list copy of a value, or removes the key when the
    /// value is `nil`.
    ///
    /// - Parameters:
    ///   - value: A property list value, or `nil`.
    ///   - defaultName: The key.
    public func set(_ value: Any?, forKey defaultName: String) {
        guard let value else {
            values[defaultName] = nil
            return
        }
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
            values[defaultName] = try PropertyListSerialization.propertyList(from: data, format: nil)
        } catch {
            preconditionFailure("Not a property list value for key \(defaultName): \(value)")
        }
    }
}
