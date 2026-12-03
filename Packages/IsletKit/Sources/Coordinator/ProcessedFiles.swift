import Foundation

/// Housekeeping of the folder of baked wallpapers.
enum ProcessedFiles {
    /// Deletes the regular files directly in `directory` that are not in
    /// `keep`.
    ///
    /// The caller passes every file the ledger records, every file a
    /// display shows now, and every bake it may still set. What is left are
    /// bakes that were never set (an apply refused or overtaken) or that
    /// came from earlier versions: no Space can show them, because a baked
    /// file is recorded before it is set. Subfolders are left alone.
    ///
    /// The paths to keep are standardized and resolved once, into one set,
    /// so the cost grows with the number of files, not with their product.
    ///
    /// - Parameters:
    ///   - directory: The processed directory.
    ///   - keep: Files that must stay.
    /// - Returns: The files deleted.
    @discardableResult
    static func pruneUnrecorded(in directory: URL, keeping keep: [URL]) -> [URL] {
        let kept = Set(keep.flatMap(paths(of:)))
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey]
            )) ?? []
        var removed: [URL] = []
        for file in files where kept.isDisjoint(with: paths(of: file)) {
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else {
                continue
            }
            do {
                try FileManager.default.removeItem(at: file)
                removed.append(file)
            } catch {
                logger.error("Could not remove an unused baked wallpaper: \(error, privacy: .private)")
            }
        }
        return removed
    }

    /// A file URL's standardized path, and the same with symlinks resolved.
    private static func paths(of url: URL) -> [String] {
        let standardized = url.standardizedFileURL
        return [standardized.path, standardized.resolvingSymlinksInPath().path]
    }
}
