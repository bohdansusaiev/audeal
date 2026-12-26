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

    func wait(for done: () -> Bool) async throws {
        for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(10)) }
    }
}
