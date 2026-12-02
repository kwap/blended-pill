import CryptoKit
import Foundation

/// SHA-256 of a file's content, read in chunks so large files do not need
/// to fit in memory.
enum ContentDigest {
    /// Bytes read per chunk.
    static let chunkSize = 1 << 20

    /// Returns the lowercase hex SHA-256 of the file at `url`.
    ///
    /// - Throws: ``WallpaperProcessingError/sourceNotReadable(_:)`` if the
    ///   file cannot be opened or read.
    static func sha256(of url: URL) throws(WallpaperProcessingError) -> String {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var hasher = SHA256()
            while let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty {
                hasher.update(data: chunk)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        } catch {
            throw .sourceNotReadable(url)
        }
    }
}
