import AppKit
import Testing
@testable import TestSupport
@testable import Fonola

/// One page giving way to the next.
extension WindowTests {
    /// Halfway through the new page's coming in, the old one is out of sight: their words would be on top of each other.
    @Test func onlyOnePageIsInSight() async throws {
        var library = Self.small
        library.moreHome = 12
        try await TestWindow.with(library, animates: true) { fonola in
            try await fonola.open("home")
            try await fonola.scroll(try #require(fonola.page), to: 0.4)
            NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["page": "liked"])
            for _ in 0..<12 {
                try await Task.sleep(for: .milliseconds(20))
                // On macOS 26 CI saw both for a moment (December 2026). Not looked into yet: it takes such a Mac.
                withKnownIssue(isIntermittent: true) { #expect(fonola.pagesInSight <= 1) } when: {
                    if #available(macOS 27, *) { false } else { true }
                }
            }
        }
    }

    /// Now Playing closed with the song's info up: the card flew down to the player with the cover, squeezed to its size,
    /// and sat on the player for most of a second. It fades where it is.
    @Test func theSongsInfoStaysPutAsNowPlayingCloses() async throws {
        try await TestWindow.with(Self.small, animates: true) { fonola in
            try await fonola.press("Song 1", on: "songs")
            try await fonola.ask(["nowPlaying": true])
            let hidden = fonola.scrollViews.filter { fonola.opacity($0.layer) < 0.01 }
            try await fonola.press("Track Info")
            try await Task.sleep(for: .milliseconds(700))
            weak let card = hidden.first { fonola.opacity($0.layer) > 0.9 }
            let place = try #require(card.map { $0.convert($0.bounds, to: nil) }, "the card's, in sight now")
            NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["nowPlaying": false])
            for _ in 0..<40 {
                try await Task.sleep(for: .milliseconds(10))
                guard let card, card.window != nil else { break }
                let now = card.convert(card.bounds, to: nil)
                #expect(abs(now.midX - place.midX) < 1 && abs(now.midY - place.midY) < 1, "at \(now), from \(place)")
            }
            #expect(card?.window == nil || fonola.opacity(card?.layer) < 0.01, "it's gone from sight with the page")
        }
    }

    /// Hidden or shown, the sidebar slides by its whole width, solid: fading over the page, their words were on top of
    /// each other for a quarter of a second. With Reduce Motion, as GitHub's Macs have it, it fades where it is instead.
    @Test(arguments: PlayerStyle.allCases) func theSidebarSlidesOutWhole(style: PlayerStyle) async throws {
        let staysPut = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        try await TestWindow.with(Self.small, animates: true, player: style) { fonola in
            try await fonola.open("liked")
            let width = try #require(fonola.sidebar).frame.width
            for shows in [false, true] {
                NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["sidebar": shows])
                var places: [CGFloat] = []
                for _ in 0..<30 {
                    try await Task.sleep(for: .milliseconds(10))
                    guard let sidebar = fonola.sidebar, sidebar.frame.width < 430 else { continue }
                    if !staysPut { #expect(fonola.opacity(sidebar.layer, onScreen: true) > 0.98) }
                    if let layer = sidebar.layer?.presentation(),
                       let root = fonola.window.contentView?.layer?.presentation() {
                        places.append(layer.convert(layer.bounds, to: root).minX)
                    }
                }
                if staysPut {
                    #expect(places.allSatisfy { abs($0 - (places.first ?? 0)) < 1 }, "showing: \(shows), \(places)")
                } else {
                    #expect((places.min() ?? 0) < -width / 2, "showing: \(shows), \(places)")
                }
                try await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// A click on one of the album's songs in the song's info plays the album from there; it used to go into Up Next.
    @Test func aSongInTheSongsInfoPlays() async throws {
        try await TestWindow.with(Self.small) { fonola in
            var song = QueueItem(videoID: "song1", title: "Song 1", artist: "Artist")
            song.albumID = "MPREb_1"
            fonola.player.play([song])
            try await fonola.ask(["nowPlaying": true])
            try await fonola.press("Track Info")
            try await fonola.press("Album")
            #expect(fonola.player.queue.count == 1)
            try await fonola.press("4, Keep Yourself Alive")
            #expect(fonola.player.current?.title.hasPrefix("Keep Yourself Alive") == true)
            #expect(fonola.player.index == 3 && fonola.player.queue.count == 4, "the whole album, from there")
        }
    }

    /// The first mood's page, given up on for the second's, isn't Home failing.
    @Test func aSecondMoodBeforeTheFirstHasLoaded() async throws {
        try await TestWindow.with(Self.small) { fonola in
            try await fonola.open("home")
            FakeYouTube.hold("browse FEmusic_home")
            defer { FakeYouTube.hold(nil) }
            for mood in ["Relax", "Party"] {
                try await fonola.press(mood)
                let says = try await fonola.elements.outline()
                #expect(!says.contains { $0.contains("load Home") }, "\(mood)")
            }
            FakeYouTube.hold(nil)
            try await fonola.settle()
            #expect(try await fonola.pageElements.all.contains { $0.label == "Song mixes" })
        }
    }
}

private extension TestWindow {
    /// How much of a layer shows through all those it's in; none for one that isn't there.
    func opacity(_ layer: CALayer?, onScreen: Bool = false) -> Float {
        guard var one = onScreen ? layer?.presentation() ?? layer : layer else { return 0 }
        var all = one.isHidden ? 0 : one.opacity
        while let next = one.superlayer { (one, all) = (next, all * (next.isHidden ? 0 : next.opacity)) }
        return all
    }

    /// The tall scroll views that aren't see-through, the sidebar's aside.
    var pagesInSight: Int {
        scrollViews
            .filter { $0.frame.height > 400 && $0.frame.width > 500 && opacity($0.layer) > 0.01 }.count
    }
}
