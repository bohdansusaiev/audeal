import Foundation
import Observation
import Testing
@testable import TestSupport
@testable import YTMKit
@testable import Fonola

/// Changes to the account's own playlist and their Undo, against a pretend YouTube Music that keeps the playlist: what
/// it ends up with has to be what's shown.
@MainActor
struct PlaylistUndoTests {
    private let account = Account(), undo = UndoManager(), youTube: PretendPlaylist

    init() {
        youTube = PretendPlaylist(["a", "b", "c", "d"])
        account.saver.editing = youTube
        account.saver.undoManager = undo
        undo.groupsByEvent = false   // no run loop here: `step` makes each change a group
    }

    /// The playlist's page, opened: what YouTube Music has.
    private func open() -> PlaylistSongs {
        let songs = PlaylistSongs()
        load(songs)
        return songs
    }

    private func load(_ songs: PlaylistSongs) {
        var page = CollectionPage(title: "Night Drive", subtitle: "", artists: [], summary: nil, thumbnails: [],
                                  isAlbum: false, tracks: [], continuation: nil)
        page.isEditable = true
        songs.show(youTube.tracks, of: page, browseID: "VLPLnight", account: account, complete: true)
    }

    private func step(_ change: () -> Void) {
        undo.beginUndoGrouping()
        change()
        undo.endUndoGrouping()
    }

    /// Songs added have their Undo step once YouTube Music has answered.
    private func add(_ songs: [Track], to own: PlaylistSongs, before next: Track?) async throws {
        undo.beginUndoGrouping()
        own.add(songs, before: next)
        try await done()
        undo.endUndoGrouping()
    }

    /// Until YouTube Music has answered everything.
    private func done() async throws {
        let edits = account.saver.edits(of: "VLPLnight")
        for _ in 0..<500 where edits.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!edits.isBusy)
    }

    private func shown(_ songs: PlaylistSongs) -> String { songs.tracks.map(\.videoID).joined() }

    /// The same songs in the same order, each by the entry YouTube Music has for it.
    private func expectSame(_ songs: PlaylistSongs, _ order: String) {
        #expect(shown(songs) == order)
        #expect(youTube.order == order)
        #expect(songs.tracks.map(\.setVideoID) == youTube.tracks.map(\.setVideoID))
        #expect(account.problem == nil)
    }

    private func track(_ id: String) -> Track { PretendPlaylist.track(id, entry: nil) }

    @Test func undoWorksAfterThePageIsLeft() async throws {
        weak var left: PlaylistSongs?
        do {
            let songs = open()
            step { songs.remove([songs.tracks[1]]) }
            left = songs
        }
        try await done()
        #expect(youTube.order == "acd")
        undo.undo()
        try await done()
        #expect(youTube.order == "abcd")
        undo.removeAllActions()
        #expect(left == nil, "kept for Undo alone")
    }

    /// Opened again since, the page there is now shows what Undo does.
    @Test func undoShowsOnThePageOpenedSince() async throws {
        let first = open()
        step { first.remove([first.tracks[1]]) }
        try await done()
        let second = open()
        undo.undo()
        #expect(shown(second) == "abcd", "at once")
        try await done()
        expectSame(second, "abcd")
    }

    /// Opened while a change is on its way, a page can have read the playlist from before it.
    @Test func aPageOpenedMeanwhileLoadsAgain() async throws {
        let first = open()
        step { first.remove([first.tracks[1]]) }
        let second = open()
        #expect(second.reloads == 0)
        try await done()
        #expect(second.reloads == 1)
        load(second)
        expectSame(second, "acd")
    }

    @Test func redoAndUndoAgain() async throws {
        let songs = open()
        step { songs.remove([songs.tracks[1]]) }
        try await done()
        for _ in 0..<3 {
            undo.undo()
            try await done()
            expectSame(songs, "abcd")
            undo.redo()
            try await done()
            expectSame(songs, "acd")
        }
    }

    /// ⌘Z held down: nothing waits for an answer.
    @Test func undoAndRedoAtOnce() async throws {
        let songs = open()
        step { songs.remove([songs.tracks[1]]) }
        undo.undo()
        undo.redo()
        #expect(shown(songs) == "acd")
        undo.undo()
        #expect(shown(songs) == "abcd")
        try await done()
        expectSame(songs, "abcd")
    }

    /// The move was of a song that has a new entry since.
    @Test func undoOfAnEarlierMoveKnowsTheNewEntry() async throws {
        let songs = open()
        step { songs.moveToTop([songs.tracks[2]]) }
        step { songs.remove([songs.tracks[0]]) }
        try await done()
        expectSame(songs, "abd")
        undo.undo()
        try await done()
        expectSame(songs, "cabd")
        undo.undo()
        try await done()
        expectSame(songs, "abcd")
        undo.redo()
        undo.redo()
        try await done()
        expectSame(songs, "abd")
    }

    @Test func putBackKeepsSongsAddedSince() async throws {
        let songs = open()
        step { songs.remove([songs.tracks[1]]) }
        try await done()
        // Added elsewhere, so there's no Undo step for it here.
        youTube.add("x")
        load(songs)
        undo.undo()
        try await done()
        expectSame(songs, "abcdx")
    }

    @Test func anEntryListedTwiceIsPutBackOnce() async throws {
        let songs = open()
        songs.tracks.append(songs.tracks[1])
        step { songs.remove([songs.tracks[1]]) }
        #expect(shown(songs) == "acd")
        undo.undo()
        try await done()
        expectSame(songs, "abcd")
    }

    @Test func quickChangesGoOneAfterAnother() async throws {
        let songs = open()
        undo.beginUndoGrouping()
        for n in 0..<3 {
            step { songs.moveDown([songs.tracks[0]]) }
            try await Task.sleep(for: .milliseconds(3))
            step { songs.moveToTop([songs.tracks[3]]) }
            step { songs.remove([songs.tracks[1]]) }
            step { songs.add([track("x\(n)"), track("y\(n)")], before: songs.tracks[1]) }
            try await Task.sleep(for: .milliseconds(3))
            step { songs.moveToBottom([songs.tracks[0]]) }
        }
        let order = shown(songs)
        try await done()
        undo.endUndoGrouping()
        #expect(youTube.most == 1, "never two at once")
        expectSame(songs, order)
        undo.undo()   // all of it
        try await done()
        expectSame(songs, "abcd")
    }

    @Test func afterARefusalWhatWaitedIsNotSent() async throws {
        let songs = open()
        youTube.refuses = 1
        step { songs.remove([songs.tracks[0]]) }
        step { songs.moveToTop([songs.tracks[2]]) }
        step { songs.remove([songs.tracks[1]]) }
        try await done()
        #expect(youTube.asked.count == 1, "\(youTube.asked)")
        #expect(youTube.order == "abcd")
        #expect(songs.reloads == 1, "the page loads again, once")
        #expect(account.problem != nil)
        account.problem = nil
        load(songs)
        undo.undo()   // of a removal that never was
        try await done()
        expectSame(songs, "abcd")
        step { songs.moveToTop([songs.tracks[2]]) }
        try await done()
        expectSame(songs, "cabd")
    }

    @Test func addingSetsTheSongsOnceAndNamesThemOnce() async throws {
        let songs = open(), count = Count()
        count.watch(songs)
        undo.beginUndoGrouping()
        songs.add(["v", "w", "x", "y", "z"].map(track), before: songs.tracks[1])
        #expect(count.n == 1)
        try await done()
        undo.endUndoGrouping()
        #expect(count.n == 2, "their entries, all at once")
        expectSame(songs, "avwxyzbcd")
    }

    /// Any changes, taken back and made again at any moment: YouTube Music ends with what's shown.
    @Test(arguments: Fuzz.seeds(20)) func fuzzWhateverIsDoneBothEndTheSame(seed: UInt64) async throws {
        var random = Fuzz(seed: seed)
        let songs = open()
        for n in 0..<40 {
            let song = songs.tracks.randomElement(using: &random)
            switch Int.random(in: 0..<8, using: &random) {
            case 0: if let song { step { songs.remove([song]) } }
            case 1: if let song { step { songs.moveToTop([song]) } }
            case 2: if let song { step { songs.move([song], before: songs.tracks.randomElement(using: &random)) } }
            case 3: try await add([track("n\(n)")], to: songs, before: song)
            case 4, 5: if undo.canUndo { undo.undo() }
            case 6: if undo.canRedo { undo.redo() }
            default: try await Task.sleep(for: .milliseconds(Int.random(in: 0...4, using: &random)))
            }
        }
        let order = shown(songs)
        try await done()
        #expect(songs.reloads == 0)
        expectSame(songs, order)
    }

    @Test func songsNotInTheOrderStayWhereTheyAre() {
        func tracks(_ ids: String) -> [Track] {
            ids.map { PretendPlaylist.track(String($0), entry: $0.isUppercase ? nil : String($0)) }
        }
        func arranged(_ ids: String, as order: String) -> String {
            tracks(ids).arranged(as: order.map(String.init)).map(\.videoID).joined()
        }
        #expect(arranged("abc", as: "cab") == "cab")
        #expect(arranged("XabYc", as: "cba") == "XcbYa", "at the top, and under b")
        #expect(arranged("azb", as: "ba") == "baz", "an entry the order doesn't know")
        #expect(arranged("aba", as: "aba").count == 3)
        #expect(arranged("ab", as: "cbad") == "ba", "one that's gone")
    }
}

/// How many times the songs are set.
@MainActor private final class Count {
    private(set) var n = 0

    func watch(_ songs: PlaylistSongs) {
        withObservationTracking { _ = songs.tracks } onChange: {
            MainActor.assumeIsolated {
                self.n += 1
                self.watch(songs)
            }
        }
    }
}

/// YouTube Music's side of one playlist: it does what it's asked, a moment later, the first asked the slowest, and
/// refuses an entry it doesn't have.
@MainActor
private final class PretendPlaylist: PlaylistEditing {
    private(set) var tracks: [Track]
    private(set) var asked: [String] = []
    /// The most requests under way at once.
    private(set) var most = 0
    /// Refuses the next so many.
    var refuses = 0
    private var busy = 0, made = 0

    init(_ songs: [String]) { tracks = songs.map { Self.track($0, entry: "e-" + $0) } }

    var order: String { tracks.map(\.videoID).joined() }

    static func track(_ id: String, entry: String?) -> Track {
        var track = Track(videoID: id, title: id, artists: [], album: nil, duration: 60, thumbnails: [], isExplicit: false)
        track.setVideoID = entry
        return track
    }

    @discardableResult func add(_ video: String) -> String {
        made += 1
        tracks.append(Self.track(video, entry: "new\(made)-\(video)"))
        return "new\(made)-\(video)"
    }

    private func answer(_ what: String) async throws {
        asked.append(what)
        busy += 1
        most = max(most, busy)
        defer { busy -= 1 }
        try await Task.sleep(for: .milliseconds(max(1, 10 - asked.count)))
        if refuses > 0 {
            refuses -= 1
            throw EditRefused(status: "STATUS_FAILED")
        }
    }

    private func index(of entry: String) throws -> Int {
        guard let index = tracks.firstIndex(where: { $0.setVideoID == entry }) else {
            throw EditRefused(status: "no \(entry)")
        }
        return index
    }

    func movePlaylistEntries(_ playlistID: String, _ moves: [PlaylistMove]) async throws {
        try await answer("move \(moves.map(\.entry))")
        for move in moves {
            let song = tracks.remove(at: try index(of: move.entry))
            tracks.insert(song, at: try move.before.map(index) ?? tracks.count)
        }
    }

    func addPlaylistEntries(_ playlistID: String, videoIDs: [String]) async throws -> [String] {
        try await answer("add \(videoIDs)")
        return videoIDs.map { add($0) }
    }

    func removePlaylistEntries(_ playlistID: String, _ songs: [Track]) async throws {
        try await answer("remove \(songs.map(\.videoID))")
        for song in songs { tracks.remove(at: try index(of: song.setVideoID ?? "nothing")) }
    }

    func sortPlaylist(_ sort: PlaylistSort) async throws { try await answer("sort") }
}
