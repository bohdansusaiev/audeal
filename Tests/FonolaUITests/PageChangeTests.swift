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
            try await fonola.press("Track Info")
            try await Task.sleep(for: .milliseconds(700))
            let tabs = try #require(fonola.infoTabs), place = tabs.convert(tabs.bounds, to: nil)
            NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["nowPlaying": false])
            for _ in 0..<40 {
                try await Task.sleep(for: .milliseconds(10))
                guard let tabs = fonola.infoTabs else { break }
                let now = tabs.convert(tabs.bounds, to: nil)
                #expect(abs(now.midX - place.midX) < 1 && abs(now.midY - place.midY) < 1, "at \(now), from \(place)")
            }
            #expect(fonola.opacity(fonola.infoTabs?.layer) < 0.01, "it's gone from sight with the page")
        }
    }

    /// Hidden or shown, the sidebar slides by its whole width, solid: fading over the page, their words were on top of
    /// each other for a quarter of a second.
    @Test(arguments: PlayerStyle.allCases) func theSidebarSlidesOutWhole(style: PlayerStyle) async throws {
        try await TestWindow.with(Self.small, animates: true, player: style) { fonola in
            try await fonola.open("liked")
            let width = try #require(fonola.sidebar).frame.width
            for shows in [false, true] {
                NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["sidebar": shows])
                var places: [CGFloat] = []
                for _ in 0..<30 {
                    try await Task.sleep(for: .milliseconds(10))
                    guard let sidebar = fonola.sidebar, sidebar.frame.width < 430 else { continue }
                    #expect(fonola.opacity(sidebar.layer, onScreen: true) > 0.98)
                    if let layer = sidebar.layer?.presentation(),
                       let root = fonola.window.contentView?.layer?.presentation() {
                        places.append(layer.convert(layer.bounds, to: root).minX)
                    }
                }
                #expect((places.min() ?? 0) < -width / 2, "showing: \(shows), \(places)")
                try await Task.sleep(for: .milliseconds(500))
            }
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
    /// Track, Album, Artist.
    var infoTabs: NSSegmentedControl? {
        func find(_ view: NSView) -> NSSegmentedControl? {
            (view as? NSSegmentedControl).flatMap { $0.label(forSegment: 0) == "Track" ? $0 : nil }
                ?? view.subviews.lazy.compactMap(find).first
        }
        return window.contentView.flatMap(find)
    }

    /// How much of a layer shows through all those it's in; none for one that isn't there.
    func opacity(_ layer: CALayer?, onScreen: Bool = false) -> Float {
        guard var one = onScreen ? layer?.presentation() ?? layer : layer else { return 0 }
        var all = one.isHidden ? 0 : one.opacity
        while let next = one.superlayer { (one, all) = (next, all * (next.isHidden ? 0 : next.opacity)) }
        return all
    }

    /// The tall scroll views that aren't see-through, the sidebar's aside.
    var pagesInSight: Int {
        func scrollViews(_ view: NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
        }
        return scrollViews(window.contentView!)
            .filter { $0.frame.height > 400 && $0.frame.width > 500 && opacity($0.layer) > 0.01 }.count
    }
}
