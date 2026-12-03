import Foundation

/// Keeps a second copy of the app from touching the wallpapers.
///
/// Two copies would share the ledger and the baked folder: one could
/// delete baked files the other just set, or read a ledger the other is
/// writing. The lock is an advisory `flock(2)` on a file in Application
/// Support. The system drops it when the process ends, also after a
/// crash, so a stale lock never blocks the next launch.
public final class InstanceLock: Sendable {
    private let descriptor: Int32

    /// Takes the lock.
    ///
    /// The initializer fails when another process holds the lock, or when
    /// the file cannot be opened.
    ///
    /// - Parameter file: The lock file. It is created if needed and never
    ///   written to.
    public init?(file: URL) {
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let descriptor = open(file.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else {
            logger.error("Could not open the instance lock: \(String(cString: strerror(errno)), privacy: .public)")
            return nil
        }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        self.descriptor = descriptor
    }

    deinit {
        close(descriptor)
    }
}
