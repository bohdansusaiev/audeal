import AppKit
import SwiftUI
import Testing
@testable import TestSupport
@testable import YTMKit
@testable import Audeal

/// Up Next and the lyrics go along with the music, but not from under someone reading them.
extension WindowTests {
    /// How far down the window a song in Up Next is.
    private func place(of song: String, in audeal: TestWindow) async throws -> CGFloat {
        let row = try #require(try await audeal.elements.all.last { $0.role == "Button" && $0.label.hasPrefix(song) })
        return row.frame.midY
    }

    /// Turned by hand, which stops whatever scrolls by itself: down by so many points, below zero.
    private func wheel(_ points: Int32, over list: NSScrollView) throws {
        let turn = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: points,
                                        wheel2: 0, wheel3: 0))
        list.scrollWheel(with: try #require(NSEvent(cgEvent: turn)))
    }

    private func withQueue(animates: Bool = false,
                           _ body: (TestWindow, NSScrollView) async throws -> Void) async throws {
        try await TestWindow.with(Self.small, scrollBars: .overlay, animates: animates) { audeal in
            let songs = (10...60).map { QueueItem(videoID: "s\($0)", title: "Queued \($0)", artist: "Artist") }
            audeal.player.restore(SavedQueue(items: songs, index: 5, position: 0, source: nil))
            audeal.player.autoplay = false
            try await audeal.ask(["upNext": true])
            let list = try #require(audeal.scrollViews.filter { abs($0.frame.width - 304) < 90 }
                .max { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX })
            try await body(audeal, list)
        }
    }

    @Test func upNextFollowsFromWhereItOpened() async throws {
        try await withQueue { audeal, list in
            let next = try await place(of: "Queued 16", in: audeal)
            audeal.player.next()
            try await audeal.settle()
            let now = try await place(of: "Queued 17", in: audeal)
            #expect(abs(now - next) < 2)
            try await Task.sleep(for: .milliseconds(500))   // macOS moves it, unseen by settle
            // Scrolled away to read, it stays, further down or back in what was played.
            for (turns, points) in [(3, -300), (6, 600)] as [(Int, Int32)] {
                for _ in 0..<turns { try wheel(points, over: list) }
                try await audeal.settle()
                let read = list.contentView.bounds.minY
                audeal.player.next()
                try await audeal.settle()
                #expect(abs(list.contentView.bounds.minY - read) < 2, "\(points)")
            }
            // Another queue opens at its own next song.
            let others = (10...60).map { QueueItem(videoID: "t\($0)", title: "Other \($0)", artist: "Artist") }
            audeal.player.play(others, startingAt: 5)
            try await audeal.settle()
            try await Task.sleep(for: .milliseconds(700))
            let other = try await place(of: "Other 16", in: audeal)
            #expect(abs(other - next) < 2)
        }
    }

    @Test func upNextKeepsUpWithSkips() async throws {
        try await withQueue(animates: true) { audeal, _ in
            let next = try await place(of: "Queued 16", in: audeal)
            for _ in 0..<4 {
                audeal.player.next()
                try await Task.sleep(for: .milliseconds(60))
            }
            try await audeal.settle()
            try await Task.sleep(for: .milliseconds(500))   // macOS moves it, unseen by settle
            let now = try await place(of: "Queued 20", in: audeal)
            #expect(abs(now - next) < 2)
        }
    }

    /// Too short to bring its next song to the top, the list still goes along; a dragged row stays put.
    @Test func whenUpNextFollows() {
        let list = ListAnchor(), start = ContinuousClock.now
        (list.top, list.scroll) = (500, .init(offset: 300, end: 300))
        #expect(list.follows(isDragging: false, now: start))
        list.scroll = .init(offset: 200, end: 300)
        #expect(list.follows(isDragging: false, now: start + .milliseconds(200)), "still on its way from the last song")
        #expect(!list.follows(isDragging: false, now: start + .seconds(2)))
        list.scroll = .init(offset: 500, end: 900)
        #expect(!list.follows(isDragging: true, now: start + .seconds(4)))
        list.top = 548
        #expect(list.follows(isDragging: false, now: start + .seconds(6)), "left behind by the drag alone")
        list.scroll = .init(offset: 700, end: 900)
        #expect(!list.follows(isDragging: false, now: start + .seconds(8)))
    }

    @Observable @MainActor final class Song { var line = 10 }

    private struct Sung: View {
        let song: Song
        let lyrics = Lyrics(lines: (0..<60).map { .init(text: "Line \($0)", start: Double($0)) }, source: nil)
        var body: some View {
            SyncedLyrics(lyrics: lyrics, current: song.line, textSize: .medium, rest: .milliseconds(1500))
        }
    }

    @Test func lyricsWaitForTheReader() async throws {
        try await TestWindow.with(Self.small) { audeal in
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 600), styleMask: [.titled],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            let song = Song()
            window.contentView = NSHostingView(rootView: Sung(song: song).environment(audeal.player)
                .transaction { ($0.animation, $0.disablesAnimations) = (nil, true) })
            window.alphaValue = 0
            window.orderBack(nil)
            @MainActor func lay(_ time: Duration = .milliseconds(150)) async throws {
                window.layoutIfNeeded()
                try await Task.sleep(for: time)
                window.layoutIfNeeded()
            }
            @MainActor func scrollView(_ view: NSView) -> NSScrollView? {
                view as? NSScrollView ?? view.subviews.lazy.compactMap(scrollView).first
            }
            try await lay()
            let list = try #require(window.contentView.flatMap(scrollView))
            var top: CGFloat { list.contentView.bounds.minY }
            let first = top
            song.line = 11
            try await lay()
            #expect(top > first + 10, "goes along")
            let before = top
            try wheel(-300, over: list)
            try await lay()
            let read = top
            #expect(read > before + 100, "scrolled by hand")
            song.line = 12
            try await lay()
            #expect(abs(top - read) < 1, "stays to be read")
            try await lay(.milliseconds(1700))
            #expect(top < read - 50, "goes along again")
            // A click on a line ends it at once.
            try wheel(-300, over: list)
            try await lay()
            _ = try await audeal.elements   // makes SwiftUI say what's in its windows
            window.contentView.map { _ = Element(object: $0).all.count }
            try await lay()
            let away = top
            try Element(object: window.contentView!).control("Line 14").press()
            song.line = 14
            try await lay()
            #expect(top < away - 50)
        }
    }
}
