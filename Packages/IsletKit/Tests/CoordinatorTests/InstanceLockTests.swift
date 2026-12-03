import Foundation
import Testing

@testable import Coordinator

/// Only one holder of the instance lock at a time, and the lock is free
/// again once its holder is gone.
@Suite("Instance lock")
struct InstanceLockTests {
    @Test("A second lock on the same file fails until the first is released")
    func exclusive() throws {
        let folder = try TestFolder()
        let file = folder.support.appending(path: "Nested/instance.lock")

        var first = InstanceLock(file: file)
        #expect(first != nil)
        #expect(InstanceLock(file: file) == nil)

        first = nil
        #expect(InstanceLock(file: file) != nil)
    }
}
