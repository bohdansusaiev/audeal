import AVFoundation
import Foundation
import os
import Testing
import YTMKit
@testable import Audeal

/// Downloads that fail for a reason that passes.
extension DownloadQueueTests {
    @Test func whatPassesAndWhatDoesnt() {
        let full = NSError(domain: AVFoundationErrorDomain, code: -1, userInfo: [
            NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        ])
        let passing: [any Error] = [URLError(.notConnectedToInternet), URLError(.timedOut), full, AVError(.diskFull),
                                    YTMError.http(status: 403, message: ""), YTMError.http(status: 429, message: ""),
                                    YTMError.http(status: 503, message: ""), CocoaError(.fileWriteOutOfSpace),
                                    DownloadError.interrupted]
        for error in passing { #expect(Downloads.isPassing(error) && !Downloads.isFinal(error), "\(error)") }
        let other: [any Error] = [YTMError.unplayable("removed"), YTMError.gone(""), DownloadError.streamOnly,
                                  YTMError.http(status: 404, message: ""), DownloadError.fileRefused,
                                  CocoaError(.fileWriteNoPermission)]
        for error in other { #expect(!Downloads.isPassing(error), "\(error)") }
    }

    /// A moment without a connection failed every song in the queue, one after another, until the next launch.
    @Test func theQueueCarriesOnWhenTheConnectionIsBack() async throws {
        try await withFolder { folder in
            let connection = Connection(isOnline: false), isOnline = OSAllocatedUnfairLock(initialState: false)
            let asked = OSAllocatedUnfairLock(initialState: [String]())
            var outside = downloading(into: folder) { id in
                asked.withLock { $0.append(id) }
                if !isOnline.withLock(\.self) { throw URLError(.notConnectedToInternet) }
            }
            outside.waits = [.seconds(3600)]
            let downloads = Downloads(indexURL: folder.appending(path: "downloads.json"), outside: outside,
                                      connection: connection)
            await downloads.load()
            let list = DownloadItem(id: "VL1", kind: .playlist, title: "", subtitle: "", videoIDs: [])
            downloads.download(list, tracks: (1...9).map { track("\($0)") })
            try await wait { downloads.isWaiting && asked.withLock { $0.count } == 2 }
            try await Task.sleep(for: .milliseconds(50))
            #expect(asked.withLock { Set($0) } == ["1", "2"], "the others aren't tried")
            #expect(downloads.progress.count == 9 && downloads.problem == nil)
            #expect(downloads.isWaiting(downloads.index.items[0]))

            isOnline.withLock { $0 = true }
            connection.changed(to: true)
            try await wait { downloads.progress.isEmpty }
            #expect(downloads.index.songs.values.allSatisfy { $0.file != nil } && downloads.index.songs.count == 9)
            #expect(!downloads.isWaiting && downloads.problem == nil)
            #expect(Set(asked.withLock { $0[2...3] }) == ["1", "2"], "those that failed go first")
        }
    }

    /// Online, but refused: tried again by the clock, and not for ever.
    @Test func aSongIsTriedAFewTimes() async throws {
        try await withFolder { folder in
            let asked = OSAllocatedUnfairLock(initialState: [String]())
            var outside = downloading(into: folder) { id in
                let n = asked.withLock { $0.append(id); return $0.count { $0 == id } }
                if id == "bad" || n == 1 { throw YTMError.http(status: 429, message: "") }
            }
            outside.waits = [.milliseconds(5), .milliseconds(10), .milliseconds(20)]
            let downloads = Downloads(indexURL: folder.appending(path: "downloads.json"), outside: outside,
                                      connection: Connection(isOnline: true))
            downloads.download(["bad", "a", "b"].map(track))
            try await wait { downloads.progress.isEmpty }
            #expect(asked.withLock { $0.count { $0 == "bad" } } == 4)
            #expect(downloads.isDownloaded("a") && downloads.isDownloaded("b"))
            #expect(downloads.contains("bad") && !downloads.isDownloaded("bad"), "it stays, for the next launch")
            #expect(downloads.problem?.contains("“bad”") == true)
        }
    }

    @Test func aFullDiskIsSaidAtOnceAndFinalRefusalsDontWait() async throws {
        try await withFolder { folder in
            var outside = downloading(into: folder) { id in
                if id == "gone" { throw YTMError.unplayable("removed") }
                if id == "big" { throw CocoaError(.fileWriteOutOfSpace) }
            }
            outside.waits = [.seconds(3600)]
            let downloads = Downloads(indexURL: folder.appending(path: "downloads.json"), outside: outside,
                                      connection: Connection(isOnline: true))
            downloads.download(["gone", "a"].map(track))
            try await wait { downloads.progress.isEmpty }
            #expect(!downloads.contains("gone") && downloads.isDownloaded("a") && !downloads.isWaiting)
            downloads.problem = nil
            downloads.download(track("big"))
            try await wait { downloads.isWaiting }
            #expect(downloads.isWaiting && downloads.problem?.contains("“big”") == true)
            downloads.remove(videoID: "big")
            #expect(!downloads.isWaiting, "nothing left to wait for")
            downloads.download(track("c"))
            try await wait { downloads.isDownloaded("c") }
            #expect(downloads.isDownloaded("c"))
        }
    }

    /// Removed and asked for again while it still downloaded: the first try's end took the second for its own.
    @Test func aRemovedSongsEndLeavesTheNextTryAlone() async throws {
        try await withFolder { folder in
            let asked = OSAllocatedUnfairLock(initialState: 0)
            var outside = Downloads.Outside()
            outside.song = { _, _ in
                asked.withLock { $0 += 1 }
                try await Task.sleep(for: .seconds(3600))
                throw CancellationError()
            }
            let downloads = Downloads(indexURL: folder.appending(path: "downloads.json"), outside: outside)
            downloads.download(track("a"))
            try await wait { asked.withLock(\.self) == 1 }
            downloads.remove(videoID: "a")
            downloads.download(track("a"))
            try await wait { asked.withLock(\.self) == 2 }
            try await Task.sleep(for: .milliseconds(50))
            #expect(downloads.progress["a"] == 0)
            downloads.removeAll()
        }
    }

    /// Asked for without a connection, the playlists counted as looked through until the next launch.
    @Test func playlistsThatCouldntBeAskedForAreAskedForAgain() async throws {
        try await withFolder { folder in
            var index = DownloadIndex()
            for id in ["VL1", "VL2", "VLgone"] {
                index.items.append(DownloadItem(id: id, kind: .playlist, title: "", subtitle: "", videoIDs: ["a"]))
            }
            index.songs["a"] = DownloadedSong(videoID: "a", title: "a", artist: "", file: folder)
            let url = folder.appending(path: "downloads.json")
            try index.write(to: url)
            let asked = OSAllocatedUnfairLock(initialState: [String]())
            let connection = Connection(isOnline: false)
            var outside = downloading(into: folder)
            outside.waits = [.seconds(3600)]
            outside.tracks = { id in
                let n = asked.withLock { $0.append(id); return $0.count }
                if id == "VLgone" { throw YTMError.gone("") }
                if id == "VL2", n <= 3 { throw URLError(.notConnectedToInternet) }
                return [Track(videoID: "new " + id, title: "", artists: [], album: nil, duration: nil, thumbnails: [],
                              isExplicit: false)]
            }
            let downloads = Downloads(indexURL: url, outside: outside, connection: connection)
            await downloads.load()
            await downloads.refreshPlaylists()
            try await wait { downloads.isDownloaded("new VL1") }
            #expect(asked.withLock(\.self) == ["VL1", "VL2", "VLgone"] && !downloads.contains("new VL2"))
            connection.changed(to: true)
            try await wait { downloads.isDownloaded("new VL2") }
            #expect(downloads.isDownloaded("new VL2"))
            #expect(asked.withLock { $0.count { $0 == "VL1" } } == 1, "one that answered isn't asked again")
            await downloads.refreshPlaylists()
            #expect(asked.withLock { $0.count { $0 == "VL2" } } == 2)
        }
    }
}
