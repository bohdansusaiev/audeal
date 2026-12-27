import Foundation
import Testing
@testable import Audeal

/// The top of a playlist, album or artist opened in Downloads: what it says it is, and what its menu can remove.
struct DownloadsDetailTests {
    private let index: DownloadIndex = {
        var index = DownloadIndex()
        for id in ["a", "b"] {
            index.songs[id] = DownloadedSong(videoID: id, title: id, artist: "Marsh",
                                             artworkURL: URL(string: "https://example.invalid/\(id)"))
        }
        index.items = [
            DownloadItem(id: "VL1", kind: .playlist, title: "Night Drive", subtitle: "",
                         artworkURL: URL(string: "https://example.invalid/list"), videoIDs: ["a", "b"]),
            DownloadItem(id: "MPREb_1", kind: .album, title: "Tides", subtitle: "Marsh", videoIDs: ["a"])
        ]
        return index
    }()

    @Test func aPlaylistHasItsCoverAndItsRow() {
        let page = DownloadsDetail(.playlist(id: "VL1", title: "Night Drive"), in: index)
        #expect(page.kicker == "Downloaded playlist" && page.subtitle == "2 songs" && page.item?.id == "VL1")
        #expect(page.artworkURL?.lastPathComponent == "list")
        guard case .playlist = page.played(starting: page.tracks[0]) else {
            Issue.record("it goes into Recently played as the playlist")
            return
        }
    }

    /// Without a picture of its own, its first song's; reached through a playlist, there's no whole album to remove.
    @Test func anAlbumSaysWhoseItIs() {
        func page(in playlist: String?) -> DownloadsDetail {
            DownloadsDetail(.album(id: "MPREb_1", title: "Tides", subtitle: "Marsh", playlistID: playlist, artistID: nil),
                            in: index)
        }
        #expect(page(in: nil).subtitle == "Marsh · 1 song" && page(in: nil).item?.id == "MPREb_1")
        #expect(page(in: nil).artworkURL?.lastPathComponent == "a")
        #expect(page(in: "VL1").item == nil)
    }

    @Test func aRemovedOneIsEmpty() {
        #expect(DownloadsDetail(.playlist(id: "VL2", title: "Gone"), in: index).tracks.isEmpty)
    }
}
