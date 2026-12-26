import AppKit
import Testing
@testable import Fonola
@testable import WidgetShared

/// The folder downloads go to, and macOS's permission for it, kept from launch to launch.
struct DownloadFolderTests {
    @Test func aPickedFolderIsUnlockedAtTheNextLaunch() throws {
        let defaults = MemoryDefaults()
        #expect(DownloadFolder.unlock(in: defaults).isEmpty)   // none picked: Music/Fonola needs no permission
        let folder = URL.temporaryDirectory.appending(path: "fonola-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        DownloadFolder.choose(folder, in: defaults)
        let unlocked = try #require(DownloadFolder.unlock(in: defaults).first)
        #expect(unlocked.resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path)
        #expect(defaults.string(forKey: DownloadFolder.key) == folder.path(percentEncoded: false))
    }

    /// Songs stay in the folder they were saved to. Only the last one's permission was kept, so after a second change the
    /// first folder's songs couldn't be read at the next launch, and were forgotten.
    @Test func everyFolderPickedStaysUnlocked() throws {
        let defaults = MemoryDefaults(), folders = try (1...3).map { _ in try makeFolder() }
        defer { folders.forEach { try? FileManager.default.removeItem(at: $0) } }
        // The first as Fonola 1.0 saved it: with no list.
        defaults.set(folders[0].path(percentEncoded: false), forKey: DownloadFolder.key)
        defaults.set(try folders[0].bookmarkData(options: .withSecurityScope), forKey: DownloadFolder.bookmarkKey)
        DownloadFolder.choose(folders[1], in: defaults)
        DownloadFolder.choose(folders[2], in: defaults)
        DownloadFolder.choose(folders[2], in: defaults)
        let unlocked = DownloadFolder.unlock(in: defaults).map { $0.resolvingSymlinksInPath().path }
        #expect(unlocked.sorted() == folders.map { $0.resolvingSymlinksInPath().path }.sorted())

        // An older version reads the last one, from the key it knows.
        var isStale = false
        let last = try URL(resolvingBookmarkData: #require(defaults.data(forKey: DownloadFolder.bookmarkKey)),
                           options: .withSecurityScope, bookmarkDataIsStale: &isStale)
        #expect(last.resolvingSymlinksInPath().path == folders[2].resolvingSymlinksInPath().path)
    }

    @Test func aFolderOnADriveConnectedLaterIsUnlockedThen() async throws {
        let defaults = MemoryDefaults(), center = NotificationCenter(), folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let watch = DownloadFolder.unlockWhenConnected(in: defaults, center: center)
        defer { center.removeObserver(watch) }
        DownloadFolder.choose(folder, in: defaults)
        #expect(!DownloadFolder.isUnlocked(folder))
        center.post(name: NSWorkspace.didMountNotification, object: nil)
        for _ in 0..<500 where !DownloadFolder.isUnlocked(folder) { try await Task.sleep(for: .milliseconds(10)) }
        #expect(DownloadFolder.isUnlocked(folder))
    }

    private func makeFolder() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "fonola-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func pathsAreWrittenFromTheRealHome() {
        #expect(DownloadFolder.standard.path == realHome + "/Music/Fonola")
        #expect(abbreviatedPath(realHome + "/Music/Fonola") == "~/Music/Fonola")
        #expect(abbreviatedPath(realHome + "2/Music") == realHome + "2/Music")
        #expect(abbreviatedPath("/Volumes/Songs") == "/Volumes/Songs")
        #expect(DiagnosticLog.redact("saved in \(realHome)/Music/Fonola", secrets: []) == "saved in ~/Music/Fonola")
    }
}
