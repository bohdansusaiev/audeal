import Foundation
import os
import Testing
import YTMKit
@testable import Fonola

/// The downloads themselves, with everything outside the app made up: no network, no Trash, a folder of their own.
@MainActor
struct DownloadQueueTests {
    // MARK: Files that can't be reached

    /// A folder macOS doesn't let the app into looked empty: its songs were forgotten, at launch and when played.
    @Test func aSongThatCantBeReadStreamsAndIsKept() async throws {
        try await withFolder { folder in
            let locked = folder.appending(path: "Locked"), file = locked.appending(path: "a.m4a")
            try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
            try Data([1]).write(to: file)
            let url = try save(["a"], in: folder) { _ in file }
            let downloads = Downloads(indexURL: url)
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }
            await downloads.load()
            #expect(downloads.isDownloaded("a"), "at launch")
            #expect(downloads.localStream("a") == nil)
            #expect(downloads.isDownloaded("a"), "when played")

            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path)
            #expect(downloads.localStream("a")?.url == file)
            try FileManager.default.removeItem(at: file)
            #expect(downloads.localStream("a") == nil)
            #expect(!downloads.contains("a"), "one deleted in Finder is forgotten")
        }
    }

    /// The song went from the list and its file stayed, and nobody was told.
    @Test func aFileThatCantGoToTheTrashIsSaid() async throws {
        try await withFolder { folder in
            let url = try save(["a", "b"], in: folder)
            var outside = Downloads.Outside()
            outside.trash = { if $0.lastPathComponent == "a.m4a" { throw CocoaError(.fileWriteNoPermission) } }
            let downloads = Downloads(indexURL: url, outside: outside)
            await downloads.load()
            downloads.remove(videoID: "a")
            try await wait { downloads.problem != nil }
            #expect(downloads.problem?.contains("“a”") == true && downloads.problem?.contains(folder.lastPathComponent) == true)
            #expect(downloads.problemTitle == "Couldn't Move to the Trash")
        }
    }

    // MARK: Saving

    /// Each song that came wrote the whole index anew.
    @Test func manySongsAreOneWriteOrTwo() async throws {
        try await withFolder { folder in
            let written = OSAllocatedUnfairLock(initialState: [DownloadIndex]())
            var outside = downloading(into: folder)
            outside.write = { index, _ in written.withLock { $0.append(index) } }
            let downloads = Downloads(indexURL: folder.appending(path: "downloads.json"), outside: outside)
            downloads.download((1...40).map { track("\($0)") })
            try await wait { downloads.progress.isEmpty }
            #expect(downloads.index.songs.values.count { $0.file != nil } == 40)
            Downloads.saving.sync {}   // the last one goes in at once, not after the wait
            let all = written.withLock(\.self)
            #expect(all.last == downloads.index)
            #expect(all.count <= 3, "\(all.count) writes")
        }
    }

    @Test func quittingWritesWhatWaits() async throws {
        try await withFolder { folder in
            let url = folder.appending(path: "downloads.json")
            var outside = Downloads.Outside()
            outside.song = { _, _ in
                try await Task.sleep(for: .seconds(3600))
                throw CancellationError()
            }
            let downloads = Downloads(indexURL: url, outside: outside)
            downloads.download(track("a"))
            downloads.saveNow()
            #expect(DownloadIndex.read(from: url) == downloads.index)
            #expect(downloads.index.songs.count == 1)
            downloads.removeAll()
        }
    }

    /// Choosing Download for many songs changed the list once for each.
    @Test func manySongsAreOneChange() async throws {
        try await withFolder { folder in
            let downloads = Downloads(indexURL: folder.appending(path: "downloads.json"),
                                      outside: downloading(into: folder))
            let changes = changes(of: downloads)
            downloads.download(["a", "b", "a", "c"].map(track))
            #expect(changes.withLock(\.self) == 1)
            #expect(downloads.index.items.map(\.id) == ["c", "b", "a"], "the newest first, as one by one")
            downloads.download(["c", "d"].map(track))
            #expect(downloads.index.items.map(\.id) == ["d", "c", "b", "a"], "one already here stays")
            try await wait { downloads.progress.isEmpty }
        }
    }
}

// MARK: - What the tests share

extension DownloadQueueTests {
    func track(_ id: String) -> Track {
        Track(videoID: id, title: id, artists: [], album: nil, duration: nil, thumbnails: [], isExplicit: false)
    }

    /// A folder for one test, deleted after it once nothing more is written there.
    func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = URL.temporaryDirectory.appending(path: "fonola-queue-\(UUID().uuidString)",
                                                      directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            Downloads.saving.sync {}
            try? FileManager.default.removeItem(at: folder)
        }
        try await body(folder)
    }

    /// An index of songs already downloaded, each in a row of its own, as an earlier launch left it.
    func save(_ ids: [String], in folder: URL, file: ((String) -> URL)? = nil) throws -> URL {
        var index = DownloadIndex()
        for id in ids {
            let place = file?(id) ?? folder.appending(path: "\(id).m4a")
            if file == nil { try Data([1]).write(to: place) }
            index.songs[id] = DownloadedSong(videoID: id, title: id, artist: "", file: place, size: 1)
            index.items.append(DownloadItem(id: id, kind: .song, title: id, subtitle: "", videoIDs: [id]))
        }
        let url = folder.appending(path: "downloads.json")
        try index.write(to: url)
        return url
    }

    /// Counts how often the index changes from now on.
    func changes(of downloads: Downloads) -> OSAllocatedUnfairLock<Int> {
        let changes = OSAllocatedUnfairLock(initialState: 0)
        count(changes, of: downloads)
        return changes
    }

    private func count(_ changes: OSAllocatedUnfairLock<Int>, of downloads: Downloads) {
        withObservationTracking { _ = downloads.index } onChange: {
            changes.withLock { $0 += 1 }
            MainActor.assumeIsolated { count(changes, of: downloads) }
        }
    }

    /// Every song asked for comes at once, unless `fails` says otherwise.
    func downloading(into folder: URL,
                     fails: @escaping @Sendable (String) throws -> Void = { _ in }) -> Downloads.Outside {
        var outside = Downloads.Outside()
        outside.trash = { _ in }
        outside.song = { job, _ in
            try fails(job.song.videoID)
            var song = job.song
            song.file = folder.appending(path: "\(song.videoID).m4a")
            try Data([1]).write(to: song.file!)
            song.size = 1
            return song
        }
        return outside
    }

    func wait(for done: () -> Bool) async throws {
        for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(10)) }
    }
}
