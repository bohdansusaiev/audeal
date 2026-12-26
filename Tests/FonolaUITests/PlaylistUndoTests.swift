import Foundation
import Testing
@testable import TestSupport
@testable import YTMKit
@testable import Fonola

/// Changes to a playlist, and the account they're for.
extension WindowTests {
    private static let edit = "browse/edit_playlist"

    /// An account signed in to `FakeYouTube`, whose session is kept nowhere, and its playlist's page.
    private func ownPlaylist() async throws -> (Account, PlaylistSongs, UndoManager) {
        let account = Account(sessions: SavedSessions(read: { _ in "SAPISID=test; __Secure-3PAPISID=test" },
                                                      write: { _, _ in true }))
        await account.use(Identity(account: try #require(account.accounts.first).id))
        var page = CollectionPage(title: "Night Drive", subtitle: "", artists: [], summary: nil, thumbnails: [],
                                  isAlbum: false, tracks: [], continuation: nil)
        page.isEditable = true
        let tracks = ["a", "b", "c"].map { id in
            var track = Track(videoID: id, title: id, artists: [], album: nil, duration: 60, thumbnails: [],
                              isExplicit: false)
            track.setVideoID = "e" + id
            return track
        }
        let songs = PlaylistSongs(), undo = UndoManager()
        account.saver.undoManager = undo
        songs.show(tracks, of: page, browseID: "VLPLnight", account: account, complete: true)
        return (account, songs, undo)
    }

    private func done(_ account: Account) async throws {
        let edits = account.saver.edits(of: "VLPLnight")
        for _ in 0..<500 where edits.isBusy { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!edits.isBusy)
    }

    /// Undo of a change to one account's playlist, once another account or none is in use, does nothing.
    @Test func undoIsNotForAnotherAccount() async throws {
        try await TestWindow.with(FakeYouTube.Library()) { _ in
            let (account, songs, undo) = try await ownPlaylist()
            songs.remove([songs.tracks[1]])
            try await done(account)
            #expect(FakeYouTube.asked.count { $0 == Self.edit } == 1)
            await account.signOut()
            undo.undo()
            #expect(songs.tracks.map(\.videoID) == ["a", "c"])
            try await done(account)
            #expect(FakeYouTube.asked.count { $0 == Self.edit } == 1)
            #expect(account.problem == nil || account.identity == nil)
        }
    }

    /// Nor is a change still waiting then sent as the other one.
    @Test func aWaitingChangeIsNotSentAsAnotherAccount() async throws {
        try await TestWindow.with(FakeYouTube.Library()) { _ in
            let (account, songs, _) = try await ownPlaylist()
            FakeYouTube.hold(Self.edit)
            songs.remove([songs.tracks[1]])
            songs.remove([songs.tracks[1]])
            for _ in 0..<500 where FakeYouTube.asked.last != Self.edit { try await Task.sleep(for: .milliseconds(5)) }
            await account.signOut()
            account.problem = nil
            FakeYouTube.hold(nil)
            try await done(account)
            #expect(FakeYouTube.asked.count { $0 == Self.edit } == 1)
            #expect(account.problem == nil, "its answer is nobody's now")
        }
    }

    /// Without an end to it, a key held down kept a list of the playlist for each repeat.
    @Test func undoKeepsThirtySteps() async throws {
        try await TestWindow.with(FakeYouTube.Library()) { fonola in
            let undo = try #require(fonola.account.saver.undoManager)
            #expect(undo.levelsOfUndo == 30)
        }
    }
}
