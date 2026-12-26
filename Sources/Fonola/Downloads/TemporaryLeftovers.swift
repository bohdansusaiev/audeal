import Foundation

/// What downloads (`SongDownload`) and Smart crossfade (`MusicEdges`) keep while they work. They delete it themselves,
/// but not when Fonola is ended in the middle of one, and macOS doesn't empty a sandboxed app's own temporary folder.
enum TemporaryLeftovers {
    private static let prefixes = ["fonola-download-", "fonola-edge-"]

    /// Deletes those in `folder` that nothing has touched since `launch`: newer ones are in use.
    @concurrent nonisolated static func remove(from folder: URL, olderThan launch: Date) async {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .creationDateKey]
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        for file in files ?? [] where prefixes.contains(where: file.lastPathComponent.hasPrefix) {
            guard let values = try? file.resourceValues(forKeys: keys), let changed = values.contentModificationDate,
                  max(changed, values.creationDate ?? changed) < launch else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }
}
