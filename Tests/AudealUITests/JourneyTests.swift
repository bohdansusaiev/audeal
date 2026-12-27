import AppKit
import Testing
import YTMKit
@testable import TestSupport
@testable import Audeal

/// What people do, by clicking the window's own controls.
extension WindowTests {
    @Test func theSidebarGoesEverywhereAndBackComesBack() async throws {
        func title(_ row: String) -> String { row.replacing("All ", with: "") }
        try await TestWindow.with(Self.small) { audeal in
            UserDefaults.standard.set("", forKey: "hiddenSidebarItems")   // every row
            try await audeal.settle()
            let pages = ["All Playlists", "Songs", "Liked Songs", "Albums", "Artists", "Podcasts", "History", "Downloads"]
            for page in pages {
                try await audeal.press(page)
                #expect(try await audeal.title == title(page))
            }
            for page in pages.dropLast().reversed() {
                try await audeal.goBack()
                #expect(try await audeal.title == title(page), "Back from the page after it")
            }
            try await audeal.goForward()
            #expect(try await audeal.title == "Songs")
        }
    }

    /// Its page says Following, and Podcasts loses the show at once; YouTube Music is told of its playlist.
    @Test func unfollowingAPodcastTakesItOut() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("podcasts")
            try await audeal.pageElements.control("Night Shift, Field Radio").press()
            try await audeal.settle()
            #expect(try await audeal.title == "Night Shift")
            try await audeal.pageElements.control("Following").press()
            try await audeal.settle()
            #expect(FakeYouTube.asked.contains("like/removelike PLnight"), "\(FakeYouTube.asked.suffix(3))")
            _ = try await audeal.pageElements.control("Follow")
            #expect(audeal.account.library.sections[.podcasts]?.map(\.title) == ["The Slow Machine"])
        }
    }

    @Test func aCardOpensItsPage() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("playlists")
            try await audeal.pageElements.control("Playlist 2").press()
            try await audeal.settle()
            #expect(FakeYouTube.asked.contains("browse VLPL2"))
            #expect(try await audeal.title == "The Hits: '70s")
            try await audeal.press("Back")
            #expect(try await audeal.title == "Playlists")
            #expect(try await !audeal.elements.all.contains { $0.label == "Back" }, "only on a page opened from another")
        }
    }

    /// Explore is what's new: a shelf from each of the pages behind Explore's big buttons.
    @Test func exploreIsWhatsNew() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.press("Explore")
            let headings = try await audeal.pageElements.all.filter { $0.role == "Heading" }.map(\.label)
            #expect(headings.prefix(4) == ["Explore", "New releases", "Charts", "Moods & genres"], "\(headings)")
            try await audeal.pageElements.control("See all").press()   // New releases'
            try await audeal.settle()
            #expect(try await !audeal.pageElements.all.contains { $0.label == "Charts" }, "their own page")
            _ = try await audeal.pageElements.control("New Album 1")
            let asked = FakeYouTube.asked.count
            try await audeal.press("Back")
            _ = try await audeal.pageElements.control("Chill")
            #expect(FakeYouTube.asked.count == asked, "kept from before")
        }
    }

    /// The account, its menu and its sheets are at the bottom of the sidebar, and on the page while that's hidden.
    @Test func theAccountIsAlwaysThere() async throws {
        try await TestWindow.with(Self.small) { audeal in
            for shows in [true, false] {
                try await audeal.ask(["sidebar": shows])
                #expect(try await audeal.elements.all.count { $0.label == "Account" } == 1, "sidebar: \(shows)")
            }
        }
    }

    /// It opened as anyone's playlist, and half a second later as the account's own: the songs moved right for their
    /// handles, the name up for its description, and Edit and Sort squeezed the buttons.
    @Test func theAccountsOwnPlaylistStaysPutWhenItsReadAgain() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("VLOWN")
            try await audeal.open("playlists")
            FakeYouTube.hold("browse VLOWN")
            defer { FakeYouTube.hold(nil) }
            let before = FakeYouTube.asked.count
            try await audeal.open("VLOWN")
            @MainActor func places() async throws -> [String] {
                try await audeal.pageElements.all.filter { !$0.label.isEmpty }
                    .map { "\($0.role) \($0.label) \($0.frame)" }
            }
            let kept = try await places()
            #expect(kept.contains { $0.hasPrefix("Button") && $0.contains("Paused") || $0.hasPrefix("Heading") }, "\(kept)")
            FakeYouTube.hold(nil)
            try await audeal.settle()
            #expect(FakeYouTube.asked.dropFirst(before).contains("browse VLOWN"))
            #expect(try await places() == kept)
        }
    }

    /// The pick reaches the page at once (with a dot in the setting's name, it didn't).
    @Test func sortingPlaylistsOrdersTheCovers() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("playlists")
            @MainActor func covers() async throws -> [String] {
                try await audeal.pageElements.all.map { $0.label }.filter { $0.hasPrefix("Playlist ") }
            }
            let listed = try await covers()
            #expect(listed.count == 6)
            UserDefaults.standard.set("Z to A", forKey: "playlistsOrder")
            try await audeal.settle()
            #expect(try await covers() == listed.reversed())
        }
    }

    /// In the order picked last time, all of them come, however many pages they're on. (The pick itself is macOS's menu,
    /// which a test can't open.)
    @Test(arguments: ["albums", "artists"]) func theLibraryOpensInTheOrderPicked(page: String) async throws {
        var library = Self.small
        library.pageSize = 2
        try await TestWindow.with(library) { audeal in
            let name = page == "albums" ? "Album " : "Artist "
            @MainActor func cards() async throws -> [String] {
                try await audeal.open(page)
                return try await audeal.pageElements.all.filter { $0.role == "Button" && $0.label.hasPrefix(name) }.map { $0.label }
            }
            let saved = try await cards()
            #expect(saved.count == (page == "albums" ? library.albums : library.artists).count)
            try await audeal.open("downloads")
            let section: LibrarySection = page == "albums" ? .albums : .artists
            UserDefaults.standard.set("Z to A", forKey: "librarySort." + section.rawValue)
            #expect(try await cards() == saved.reversed())
        }
    }

    /// What goes by the page's order was missing until YouTube Music had said it again: Group by date and Sort by came
    /// late, and the artists' names moved up for how many songs.
    @Test func theLibrarysControlsAreThereBeforeItsAnswer() async throws {
        try await TestWindow.with(Self.small) { audeal in
            for (page, id) in [("albums", "FEmusic_liked_albums"), ("artists", "FEmusic_library_corpus_track_artists")] {
                try await audeal.open(page)
                let there = try await audeal.pageElements.outline()
                try await audeal.open("downloads")
                FakeYouTube.hold("browse " + id)
                let before = FakeYouTube.asked.count
                try await audeal.open(page)
                #expect(FakeYouTube.asked.dropFirst(before).contains("browse " + id))
                #expect(try await audeal.pageElements.outline() == there)
                FakeYouTube.hold(nil)
                try await audeal.settle()
            }
        }
    }

    /// What a save did, with its Undo, is said over Now Playing too.
    @Test func undoIsThereInNowPlaying() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.press("Song 1", on: "songs")
            try await audeal.press("Open Now Playing")
            let song = try #require(audeal.player.current)
            audeal.account.saver.show(PlaylistChange(kind: .added, songs: [song], playlist: "Playlist 1"))
            _ = try await audeal.elements.control("Undo")
            #expect(try await !audeal.elements.all.contains { $0.label == "Liked Songs" }, "the sidebar is behind it")
        }
    }

    @Test func clickingASongPlaysTheListFromThere() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.press("Song 2", on: "songs")
            #expect(audeal.player.current?.videoID == "song2")
            #expect(audeal.player.queue.map(\.videoID) == ["song1", "song2", "song3", "song4", "song5"])
            try await audeal.press("Next")
            #expect(audeal.player.current?.videoID == "song3")
            _ = try await audeal.elements.control("Song 3, Artist 1")   // the bar says what's playing
            try await audeal.ask(["upNext": true])
            let upNext = try await audeal.elements.all.map { $0.label }
            #expect(upNext.contains { $0.hasPrefix("Song 5") })
        }
    }

    /// Each click goes on to the next: off, all, one, off. In the bar and in Now Playing, which say so.
    @Test func repeatGoesRoundItsThreeStates() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.press("Song 1", on: "songs")
            for nowPlaying in [false, true] {
                if nowPlaying { try await audeal.press("Open Now Playing") }
                #expect(try await audeal.elements.control("Repeat").value == "Off")
                for repeats in [Repeat.all, .one, .off] {
                    try await audeal.press("Repeat")
                    #expect(audeal.player.repeats == repeats)
                    #expect(try await audeal.elements.control("Repeat").value == repeats.name)
                }
            }
        }
    }

    @Test func likeFillsAtOnceAndReachesYouTube() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.press("Song 1", on: "songs")   // not among the liked ones
            #expect(!audeal.account.likedIDs.contains("song1"))
            try await audeal.press("Like")
            #expect(audeal.account.likedIDs.contains("song1"))
            #expect(FakeYouTube.asked.contains("like/like song1"))
            try await audeal.press("Remove from Liked Songs")
            #expect(!audeal.account.likedIDs.contains("song1"))
        }
    }

    /// A playlist YouTube Music lists on two pages shows once: twice, it left a blank row.
    @Test func aPlaylistListedTwiceShowsOnce() async throws {
        var library = Self.small
        library.playlists.append(library.playlists[0])
        library.pageSize = 3
        try await TestWindow.with(library) { audeal in
            let rows = try await audeal.elements.all.filter { $0.role == "Button" && $0.label == "Playlist 1" }
            #expect(rows.count == 1)
            #expect(audeal.account.playlists.count == 6)
        }
    }

    /// A page opens with what it had last time and loads it again behind it. Scrolled down by then, it stays there.
    @Test(arguments: libraryPages) func reloadingKeepsThePlace(page: String) async throws {
        var library = Self.library(of: 300)
        library.pageSize = 50
        try await TestWindow.with(library) { audeal in
            try await audeal.open(page)
            try await audeal.open("downloads")
            NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["page": page])
            audeal.window.layoutIfNeeded()
            let view = try #require(audeal.page)
            try await unlessStuck("\(page) shows what it had") {
                while (view.documentView?.frame.height ?? 0) < 3000 {
                    try await Task.sleep(for: .milliseconds(1))
                    audeal.window.layoutIfNeeded()
                }
            }
            try await audeal.scroll(view, to: 0.8)
            let hidden = (view.documentView?.frame.height ?? 0) - view.contentView.bounds.height
            #expect(view.contentView.bounds.minY > hidden * 0.7, "it jumped up")
        }
    }
}
