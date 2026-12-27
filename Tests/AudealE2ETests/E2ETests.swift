import Foundation
import Testing
@testable import TestSupport

/// What only the packaged app shows, launched as a person would. scripts/e2e.sh runs them; a plain `swift test` doesn't.
@MainActor @Suite(.serialized, .enabled(if: RunningApp.folder != nil, "scripts/e2e.sh runs these"))
struct E2ETests {
    private static let library = FakeYouTube.Library(
        playlists: (1...200).map { .init(id: "VLPL\($0)", title: "Playlist \($0)", subtitle: "Test Listener • \($0) songs") },
        songs: songs("song"), liked: songs("liked"),
        albums: (1...200).map { .init(id: "MPREb_\($0)", title: "Album \($0)", subtitle: "Artist \($0)") },
        artists: (1...200).map { .init(id: "UC\($0)", title: "Artist \($0)", subtitle: "\($0) songs") })

    private static func songs(_ kind: String) -> [FakeYouTube.Song] {
        (1...300).map { .init(id: "\(kind)\($0)", title: "Song \($0)", artist: "Artist \($0)", album: "Album \($0)",
                              length: "3:\(10 + $0 % 50)") }
    }

    /// What a search for songs finds (search_songs.json).
    private static let found = ["BSTsnWoslP4", "1g9eVD54dZo", "E5_0QSyIdZ4", "ox7-Fm7KVHU", "w2B3AjKDqfo"]

    private let server: PretendServer

    init() async throws {
        FakeYouTube.library = Self.library
        server = try await PretendServer()
    }

    /// The app open on a new home, its library there.
    private func signedIn(_ body: (RunningApp) async throws -> Void) async throws {
        try await RunningApp.with(server) { audeal in
            try await audeal.wait(for: "the library arrives") { $0.account.playlists > 0 && $0.account.liked != nil }
            try await body(audeal)
        }
    }

    // MARK: Opening

    @Test func opensSignedInWithItsLibrary() async throws {
        try await signedIn { audeal in
            let state = try await audeal.state()
            #expect(state.account.signedIn)
            #expect(state.account.playlists == 200)
            #expect(state.account.liked == 300)
            #expect(state.account.problem == nil)
            #expect(audeal.windows.contains { $0.frame.width >= 980 && $0.frame.height >= 600 })
            // Its data is in its own container, and it has none of the person's own Audeal's open.
            let files = try audeal.openFiles()
            #expect(files.contains { $0 == RunningApp.container + "/Library/Application Support/Echium/echium.sqlite" })
            #expect(files.filter {
                $0.hasPrefix(NSHomeDirectory() + "/Library/") && $0.contains("Audeal") && !$0.hasPrefix(RunningApp.container + "/")
            } == [])
        }
    }

    private static let pages = ["home", "explore", "playlists", "albums", "artists", "songs", "liked", "history", "downloads",
                                "VLPL1", "MPREb_1", "UC1"]

    @Test func everyPageOpensWithoutAStall() async throws {
        try await signedIn { audeal in
            _ = try await audeal.stalls(opening: Self.pages, rounds: 1)   // the first time: each asks for its content
            let opened = try await audeal.state().events.filter { $0.contains("page: ") }
            #expect(opened.count >= Self.pages.count, "\(opened)")
            let asked = Set(FakeYouTube.asked)
            for page in ["FEmusic_home", "FEmusic_explore", "FEmusic_history", "VLPL1", "MPREb_1", "UC1"] {
                #expect(asked.contains("browse \(page)"), "\(page) didn't ask for its content")
            }
            let stalls = try await audeal.stalls(opening: Self.pages, rounds: 3)
            let usual = stalls.values.sorted()[stalls.count / 2]
            for (page, stall) in stalls { #expect(stall < usual * 4, "\(page) takes much longer than the others: \(stalls)") }
            let problem = try await audeal.state().account.problem
            #expect(problem == nil)
        }
    }

    /// The two are the same grid of covers, and Playlists' play buttons, hidden until the pointer comes, take it to 1.1 to
    /// 1.4 times Albums. Drawn with glass all the same, as they once were, they took it to 1.6 to 2.
    @Test func playlistsOpensAsFastAsAlbums() async throws {
        try await signedIn { audeal in
            let stalls = try await audeal.stalls(opening: ["playlists", "albums"], rounds: 15)
            print("playlists took \(stalls["playlists"]! / stalls["albums"]!) times as long as albums: \(stalls)")
            #expect(stalls["playlists"]! < stalls["albums"]! * 1.5, "\(stalls)")
        }
    }

    /// A click on the search field opens the search; one on the sidebar's empty space, above its rows or below, closes it.
    @Test func aClickOnTheSidebarClosesTheSearch() async throws {
        try await signedIn { audeal in
            for place in [[150, 8], [200, 26], [20, 990]] {
                try await audeal.call("ui", ["click": [900, 26]])
                try await audeal.wait(for: "the search opens", seconds: 5) { $0.isSearching }
                try await audeal.call("ui", ["click": place])
                try await audeal.wait(for: "a click at \(place) closes it", seconds: 5) { !$0.isSearching }
            }
        }
    }

    // MARK: Playing

    /// Searches for songs, as typed in the search field, and plays what it finds.
    private func play(_ audeal: RunningApp) async throws {
        try await audeal.call("ui", ["query": "queen"])
        try await audeal.wait(for: "the search page opens") { $0.events.contains { $0.hasSuffix("search: queen") } }
        try await audeal.call("play", ["query": "queen", "all": true])
        try await audeal.wait(for: "the song plays") { $0.player.isPlaying && $0.player.position > 1 }
    }

    @Test func searchesAndPlays() async throws {
        try await signedIn { audeal in
            try await play(audeal)
            var state = try await audeal.state()
            #expect(FakeYouTube.asked.contains("search queen"))
            #expect(state.player.queue.map(\.videoID) == Self.found)
            #expect(state.player.index == 0)
            #expect(abs(state.player.duration - 60) < 1)
            #expect(state.player.volume == 0)

            try await audeal.call("control", ["action": "seek", "seconds": 40])
            state = try await audeal.wait(for: "it plays on from there") { $0.player.position > 41 }
            #expect(state.player.position < 50)
            // Past half of it, it's in the account's History.
            try await waitUntil("the play is reported") { FakeYouTube.asked.contains("/api/stats/playback \(Self.found[0])") }

            try await audeal.call("control", ["action": "next"])
            state = try await audeal.wait(for: "the next song plays") { $0.player.index == 1 && $0.player.position > 0.5 }
            #expect(state.player.isPlaying && state.player.position < 10)
            try await audeal.call("control", ["action": "previous"])
            try await audeal.wait(for: "the one before plays") { $0.player.index == 0 && $0.player.position > 0.5 }

            try await audeal.call("control", ["action": "toggle"])
            let paused = try await audeal.wait(for: "it pauses") { !$0.player.isPlaying }
            try await Task.sleep(for: .seconds(1))
            state = try await audeal.state()
            #expect(abs(state.player.position - paused.player.position) < 0.2, "the clock runs on")
            #expect(state.player.queue.map(\.videoID) == Self.found)
            #expect(state.player.lastError == nil)
        }
    }

    @Test func comesBackWhereItWas() async throws {
        try await signedIn { audeal in
            try await play(audeal)
            try await audeal.call("control", ["action": "next"])
            try await audeal.wait(for: "the next song plays") { $0.player.index == 1 && $0.player.position > 0.5 }
            try await audeal.call("control", ["action": "seek", "seconds": 20])
            let before = try await audeal.wait(for: "it plays on from there") { $0.player.position > 21 }.player
            try await audeal.quit()

            try await RunningApp.with(server, home: audeal.home) { audeal in
                let after = try await audeal.state().player
                #expect(after.queue == before.queue)
                #expect(after.index == 1)
                #expect((before.position..<before.position + 5).contains(after.position))
                #expect(!after.isPlaying)
                try await audeal.call("control", ["action": "toggle"])
                try await audeal.wait(for: "it plays on") { $0.player.position > after.position + 1 }
            }
        }
    }

    // MARK: When things go wrong, and when nothing happens

    @Test(arguments: PretendServer.Trouble.allCases) func saysWhatsWrong(_ trouble: PretendServer.Trouble) async throws {
        server.fail(trouble)
        try await RunningApp.with(server) { audeal in
            let problem = try await audeal.wait(for: "it says what's wrong") { $0.account.problem != nil }.account.problem ?? ""
            switch trouble {
            case .serverError: #expect(problem.contains("HTTP 500"))
            case .garbage: #expect(problem.contains("can't read"))
            case .signedOut: #expect(problem.contains("session ended"))
            case .offline: #expect(problem.contains("connection"))
            }
            _ = try await audeal.stalls(opening: ["home", "explore", "playlists", "VLPL1", "UC1"], rounds: 1)
            try await audeal.call("play", ["videoID": "BSTsnWoslP4"])
            let state = try await audeal.wait(for: "it says why it isn't playing") { $0.player.lastError != nil }
            #expect(!state.player.isPlaying)
            server.fail(nil)   // and when YouTube Music is back, so is Audeal
            try await audeal.call("play", ["videoID": "BSTsnWoslP4"])
            try await audeal.wait(for: "it plays again") { $0.player.position > 1 }
        }
    }

    @Test func restsWhenNothingHappens() async throws {
        try await signedIn { audeal in
            try await play(audeal)
            try await audeal.call("control", ["action": "toggle"])
            for page in Self.pages {
                try await audeal.call("ui", ["page": page])
                try await waitUntil("Audeal rests on \(page)") { try await audeal.cpu(over: 1) < 0.1 }
            }
            try await audeal.call("ui", ["nowPlaying": true])
            try await audeal.wait(for: "Now Playing opens") { $0.events.contains { $0.hasSuffix("Now Playing opened") } }
            try await waitUntil("Audeal rests on Now Playing") { try await audeal.cpu(over: 1) < 0.1 }
        }
    }
}

private extension String {
    /// A queue's line, "▶ Title — Artist [id]".
    var videoID: String { String(split(separator: "[").last?.dropLast() ?? "") }
}
