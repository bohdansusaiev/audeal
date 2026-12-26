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
            #expect(downloads.problem?.contains("“a”") == true)
            #expect(downloads.problem?.contains(folder.lastPathComponent) == true, "where the file is")
            #expect(downloads.problemTitle == "Couldn’t Move to the Trash")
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

    // MARK: Removing

    /// Every song removed went through every row anew: a playlist of 5,000 took seconds.
    @Test func removingGoesByHowManyThereAre() throws {
        func seconds(_ count: Int) -> Double {
            let ids = (0..<count).map { "song number \($0)" }
            var index = DownloadIndex()
            for id in ids {
                index.songs[id] = DownloadedSong(videoID: id, title: id, artist: "",
                                                 file: URL(filePath: "/nowhere/\(id)"))
            }
            index.items = [DownloadItem(id: "VL1", kind: .playlist, title: "", subtitle: "", videoIDs: ids)]
            return (0..<3).map { _ in
                var index = index
                let began = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                index.dropMissingFiles()
                #expect(index == DownloadIndex())
                return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - began) / 1e9
            }.min()!
        }
        let few = seconds(300), many = seconds(3000)
        #expect(many < few * 30, "\(many) s for 3,000, \(few) s for 300")
    }

    @Test func removingManyIsOneChangeAndKeepsWhatOthersHold() async throws {
        try await withFolder { folder in
            let gone = OSAllocatedUnfairLock(initialState: Set<String>())
            var outside = downloading(into: folder)
            outside.trash = { file in gone.withLock { _ = $0.insert(file.lastPathComponent) } }
            let downloads = Downloads(indexURL: folder.appending(path: "downloads.json"), outside: outside)
            let list = DownloadItem(id: "VL1", kind: .playlist, title: "", subtitle: "", videoIDs: [])
            downloads.download(list, tracks: ["b", "c", "d"].map(track))
            downloads.download(["a", "b"].map(track))
            try await wait { downloads.progress.isEmpty }
            let changes = changes(of: downloads)
            downloads.remove(videoIDs: ["a", "b", "c"])
            #expect(changes.withLock(\.self) == 1)
            #expect(downloads.index.items.map(\.id) == ["VL1"])
            #expect(downloads.index.items.first?.videoIDs == ["b", "d"], "b only loses its own row")
            try await wait { gone.withLock { $0.count } == 2 }
            #expect(gone.withLock(\.self) == ["a.m4a", "c.m4a"])
        }
    }

    // MARK: Leftovers

    /// A download Fonola was ended in left its song in the temporary folder for good.
    @Test func leftoversOfInterruptedDownloadsGo() async throws {
        try await withFolder { folder in
            func make(_ name: String, age: TimeInterval) throws {
                let file = folder.appending(path: name)
                if name.contains(".") { try Data([1]).write(to: file) } else {
                    try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
                    try Data([1]).write(to: file.appending(path: "fetched.mp4"))
                }
                let date = Date.now - age
                try FileManager.default.setAttributes([.creationDate: date, .modificationDate: date],
                                                      ofItemAtPath: file.path)
            }
            for name in ["fonola-download-1", "fonola-edge-1.mp4"] { try make(name, age: 60) }
            let kept = ["fonola-download-2", "fonola-edge-2.mp4", "my-fonola-download-3", "fonola-downloads",
                        "fonola-index.json", "Fonola-edge-4.mp4", "other.mp4"]
            for name in kept { try make(name, age: name.contains("2") ? -60 : 60) }
            var outside = Downloads.Outside()
            outside.temporary = folder
            await Downloads(indexURL: folder.appending(path: "none.json"), outside: outside).load()
            func left() throws -> Set<String> {
                Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)).subtracting(["none.json"])
            }
            try await wait { (try? left().count) == kept.count }
            #expect(try left() == Set(kept))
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
