import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

/// Random libraries, window sizes and moves through the real window. Each rule here is one that a freeze broke.
extension WindowTests {
    nonisolated static let libraryPages = ["playlists", "albums", "artists", "songs", "liked"]
    nonisolated static let otherPages = ["home", "explore", "history", "downloads", "VLPL1", "MPREb_1", "UC1"]
    nonisolated static let podcastPages = ["podcasts", "MPSP0"]
    nonisolated static let everyPage: [String] = libraryPages + otherPages + podcastPages + ["search"]

    /// On every page, so that none waits for a seed to pick it.
    @Test(arguments: everyPage) func noPageIsShorterWithAScrollBar(page: String) async throws {
        try await TestWindow.with(Self.library(of: 40)) { audeal in
            try await unlessStuck(page) {
                if page == "search" { try await audeal.ask(["query": "1"]) } else { try await audeal.open(page) }
                var fuzz = Fuzz(seed: 1)
                #expect(try await expectSteadyHeight(try #require(audeal.page), of: page, audeal, &fuzz), "too tall to tell")
            }
        }
    }

    /// The last is a podcast with a few episodes, in a window it only just fits: its scroll bar came and went for good.
    @Test(arguments: Fuzz.seeds(8) + [376_265_152]) func fuzzPages(seed: UInt64) async throws {
        var fuzz = Fuzz(seed: seed)
        let library = FakeYouTube.Library(&fuzz)
        let bars = fuzz.chance(75) ? NSScroller.Style.legacy : .overlay
        let size = NSSize(width: fuzz.int(880...1900), height: fuzz.int(600...1200))
        try await TestWindow.with(library, size: size, scrollBars: bars, animates: fuzz.chance(50),
                                  player: fuzz.pick(PlayerStyle.allCases)) { audeal in
            UserDefaults.standard.set(seed.isMultiple(of: 2), forKey: SidebarPlayerCard.detailedKey)
            if fuzz.chance(30) { try await audeal.ask(["upNext": true]) }
            for name in [fuzz.pick(Self.libraryPages), fuzz.pick(Self.libraryPages + Self.otherPages + Self.podcastPages)] {
                try await unlessStuck("seed \(seed), \(name), \(library.summary), \(size)") {
                    try await audeal.open(name)
                    let page = try #require(audeal.page, "\(name) doesn't scroll")
                    try await expectSteadyHeight(page, of: name, audeal, &fuzz)
                    try await expectSteadyEnd(page, of: name, audeal, &fuzz)
                }
            }
            try await expectSteadyEnd(try #require(audeal.sidebar), of: "the sidebar", audeal, &fuzz)
            try await unlessStuck("seed \(seed), search, \(library.summary), \(size)") {
                try await audeal.ask(["query": fuzz.pick(["trip", "a", "1", "queen", "🍓", "drive home", "שירים"])])
                try await expectSteadyHeight(try #require(audeal.page), of: "search", audeal, &fuzz)
            }
            try await expectNothingOverlaps(audeal)
        }
    }

    /// With Up Next open in a narrow window the video beside Top songs left them 21 pt: the heading ran down the page a
    /// letter at a time.
    @Test func topSongsHaveRoomInANarrowWindow() async throws {
        try await TestWindow.with(.init(), size: NSSize(width: 1080, height: 900)) { audeal in
            try await audeal.ask(["upNext": true])
            try await audeal.open("UC1")
            let heading = try #require(try await audeal.pageElements.all.first { $0.label == "Top songs" })
            #expect(heading.frame.height < 40, "\(heading.frame.size)")
        }
    }

    /// A page is as tall in a short window, with a scroll bar, as in a tall one without. Where it's shorter, as smaller
    /// covers make it, a window just between the two has a bar come and go without end (`SteadyScrollView`). Taller,
    /// as text that wraps makes it, the bar stays.
    @discardableResult
    private func expectSteadyHeight(_ page: NSScrollView, of name: String, _ audeal: TestWindow,
                                    _ fuzz: inout Fuzz) async throws -> Bool {
        let size = audeal.window.contentLayoutRect.size
        func height() -> CGFloat { page.documentView?.frame.height ?? 0 }
        // As tall as the page and what's above it. Past a few screens it's a list, whose bar is always there.
        let whole = size.height - page.contentView.bounds.height + page.contentInsets.top + height()
        guard whole < 3500 else { return false }
        try await audeal.resize(NSSize(width: size.width, height: whole + 60))
        let without = height()
        try await audeal.resize(NSSize(width: size.width, height: max(400, whole - 60)))
        #expect(height() >= without, "\(name) is shorter with a scroll bar")
        // And the sizes in between, where it only just fits.
        try await audeal.resize(NSSize(width: size.width, height: whole + CGFloat(fuzz.int(-12...12))))
        try await audeal.resize(size)
        return true
    }

    /// Scrolled to the end, the end stays where it is.
    private func expectSteadyEnd(_ view: NSScrollView, of name: String, _ audeal: TestWindow, _ fuzz: inout Fuzz) async throws {
        for part in [Double(fuzz.int(1...9)) / 10, 1, 1] { try await audeal.scroll(view, to: part) }
        let height = view.documentView?.frame.height ?? 0
        for _ in 0..<3 { try await audeal.settle() }
        #expect(view.documentView?.frame.height == height, "the end of \(name) keeps moving")
        try await audeal.scroll(view, to: 0)
    }

    /// The bar's controls fit beside each other, in the window, however wide it is.
    private func expectNothingOverlaps(_ audeal: TestWindow) async throws {
        let bar = try await audeal.elements.children.filter { $0.role.hasSuffix("Button") || $0.role == "CheckBox" }
        #expect(bar.count >= 8, "\(bar.map(\.label))")   // the slim sidebar player's, and the account
        let window = audeal.window.frame
        for (n, control) in bar.enumerated() {
            #expect(window.contains(control.frame), "\(control.label) sticks out of the window: \(control.frame)")
            for other in bar.dropFirst(n + 1) {
                let shared = control.frame.intersection(other.frame)
                #expect(shared.width < 1 || shared.height < 1, "\(control.label) is over \(other.label): \(control.frame), \(other.frame), window \(window)")
            }
        }
    }
}

extension FakeYouTube.Library {
    /// Nothing, a few or thousands of things, with names short, long, right to left and empty-looking.
    init(_ fuzz: inout Fuzz) {
        func count() -> Int { fuzz.pick([0, 1, 2, fuzz.int(3...12), fuzz.int(13...60), fuzz.int(60...400), 2000]) }
        func name() -> String {
            fuzz.pick(["Trip", "A", "Songs for a very long drive home through the hills in the rain, part two", "🍓🍓",
                       "שירים", "夜のドライブ", "   ", "Line\nbreak", "é́́́", "100%"]) + " \(fuzz.int(1...999))"
        }
        func cards(_ kind: String) -> [FakeYouTube.Card] {
            (0..<count()).map { .init(id: "\(kind)\($0)", title: name(), subtitle: name()) }
        }
        func songs(_ kind: String) -> [FakeYouTube.Song] {
            (0..<count()).map { .init(id: "\(kind)\($0)", title: name(), artist: name(), album: name(),
                                      length: "\(fuzz.int(0...75)):\(fuzz.int(10...59))") }
        }
        self.init(playlists: cards("VLPL"), songs: songs("song"), liked: songs("liked"), albums: cards("MPREb_"),
                  artists: cards("UC"))
        // Small pages find more, but a long list in pages of one takes all day.
        pageSize = max(fuzz.pick([1, 25, 100]), [self.playlists, albums, artists].map(\.count).max()! / 40,
                       max(self.songs.count, liked.count) / 40)
        podcasts = cards("MPSP")
        episodes = (0..<count()).map {
            .init(id: "episode\($0)", title: name(), show: podcasts.first?.title ?? name(), date: name(),
                  length: "\(fuzz.int(1...5)) hr \(fuzz.int(1...59)) min", heard: fuzz.pick([0, 0, fuzz.int(1...99), 100]))
        }
    }

    var summary: String {
        "\(playlists.count) playlists, \(albums.count) albums, \(artists.count) artists, \(songs.count) songs, "
            + "\(liked.count) liked, \(podcasts.count) podcasts, \(episodes.count) episodes"
    }
}
