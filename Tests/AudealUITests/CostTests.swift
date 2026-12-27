import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

/// What opening a page costs, by what it shouldn't go by. No limit in milliseconds: machines differ.
extension WindowTests {
    /// Only what shows is made, so a library fifty times the size opens about as fast. A page over the limit is measured
    /// again: GitHub's Macs are shared, and one busy moment made Albums look four times as slow. A slow page stays slow.
    @Test func aBigLibraryOpensLikeASmallOne() async throws {
        var small: [String: Double] = [:], big: [String: Double] = [:]
        for _ in 1...3 {
            small.merge(try await opening(Self.library(of: 60)), uniquingKeysWith: min)
            big.merge(try await opening(Self.library(of: 3000)), uniquingKeysWith: min)
            if big.allSatisfy({ page, cost in cost < (small[page] ?? 0) * 3 }) { break }
        }
        for (page, cost) in big {
            let usual = try #require(small[page])
            #expect(cost < usual * 3, "\(page): \(Int(cost * 1000)) ms with 3000 things, \(Int(usual * 1000)) with 60")
        }
    }

    /// An AppKit control in every row, such as a menu that only shows under the pointer, is built with each one all the
    /// same: it was a quarter of the time Liked Songs took to open.
    @Test(arguments: ["songs", "liked"]) func rowsHoldNoHiddenControls(page: String) async throws {
        try await TestWindow.with(Self.library(of: 60)) { audeal in
            @MainActor func views(_ view: NSView) -> Int { view.subviews.reduce(1) { $0 + views($1) } }
            try await audeal.open(page)
            let rows = try await audeal.pageElements.all.filter { $0.label.hasPrefix("Song ") && $0.role == "Button" }.count
            #expect(rows > 8)
            #expect(views(try #require(audeal.page?.documentView)) < rows)
        }
    }

    /// Each row of a downloaded playlist made the list of its songs again: the longer it was, the longer each took.
    @Test func aLongDownloadedPlaylistOpensLikeAShortOne() async throws {
        func opening(_ count: Int) async throws -> Double {
            var cost = Double.infinity
            try await TestWindow.with(Self.library(of: 3)) { audeal in
                try await audeal.hasDownloaded((1...count).map { "Song \($0)" }, playlist: "Long")
                for _ in 1...3 {
                    try await audeal.open("home")
                    try await audeal.open("downloads")
                    let before = TestWindow.cpuSeconds()
                    try await audeal.press("Long")
                    cost = min(cost, TestWindow.cpuSeconds() - before)
                }
            }
            return cost
        }
        let short = try await opening(60), long = try await opening(9000)
        #expect(long < short * 3, "\(Int(long * 1000)) ms with 9000 songs, \(Int(short * 1000)) with 60")
        print("COST", short, long)
    }

    /// The main thread's work to open each page, the better of two.
    private func opening(_ library: FakeYouTube.Library) async throws -> [String: Double] {
        var costs: [String: Double] = [:]
        try await TestWindow.with(library) { audeal in
            for page in Self.libraryPages { try await audeal.open(page) }   // loaded once
            for page in Self.libraryPages + Self.libraryPages {
                let before = TestWindow.cpuSeconds()
                try await audeal.open(page)
                costs[page] = min(costs[page] ?? .infinity, TestWindow.cpuSeconds() - before)
            }
        }
        return costs
    }

    static func library(of count: Int) -> FakeYouTube.Library {
        func cards(_ id: String, _ name: String) -> [FakeYouTube.Card] {
            (1...count).map { .init(id: "\(id)\($0)", title: "\(name) \($0)", subtitle: "\($0) songs") }
        }
        let songs = (1...count).map {
            FakeYouTube.Song(id: "song\($0)", title: "Song \($0)", artist: "Artist \($0 % 50)", album: "Album", length: "3:21")
        }
        return .init(playlists: cards("VLPL", "Playlist"), songs: songs, liked: songs, albums: cards("MPREb_", "Album"),
                     artists: cards("UC", "Artist"), pageSize: max(100, count / 5))
    }
}
