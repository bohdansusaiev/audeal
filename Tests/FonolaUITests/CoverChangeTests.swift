import AppKit
import os
import SwiftUI
import Testing
@testable import TestSupport
@testable import Fonola

/// The picture at an address of its own, which comes only when told.
private final class LateCover: URLProtocol, @unchecked Sendable {
    static let url = URL(string: "https://late.test/cover")!
    private static let state = OSAllocatedUnfairLock(initialState: (isLate: true, waiting: [LateCover]()))

    static func come() {
        let waiting = state.withLock { state in
            state.isLate = false
            return state.waiting
        }
        waiting.forEach { $0.send() }
    }

    override static func canInit(with request: URLRequest) -> Bool { request.url == url }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let isLate = Self.state.withLock { state in
            if state.isLate { state.waiting.append(self) }
            return state.isLate
        }
        if !isLate { send() }
    }

    private func send() {
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: Self.url, statusCode: 200, httpVersion: nil,
                                                              headerFields: ["Content-Type": "image/png"])!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: solid(.blue))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private func solid(_ color: NSColor) -> Data {
    let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)
    color.setFill()
    NSRect(x: 0, y: 0, width: 64, height: 64).fill()
    NSGraphicsContext.current = nil
    return picture.representation(using: .png, properties: [:])!
}

extension WindowTests {
    /// The window keeps the last song's colour until the next cover is there.
    @Test func theWindowsColorWaitsForTheNextCover() async throws {
        try await TestWindow.with(Self.small) { fonola in
            URLProtocol.registerClass(LateCover.self)
            defer { URLProtocol.unregisterClass(LateCover.self) }
            FakeYouTube.covers.withLock { $0["red"] = solid(.red) }
            var songs = (1...2).map { QueueItem(videoID: "song\($0)", title: "Song \($0)", artist: "Artist") }
            songs[0].artworkURL = URL(string: "https://lh3.googleusercontent.com/red")
            songs[1].artworkURL = LateCover.url
            fonola.player.restore(SavedQueue(items: songs, index: 0, position: 0, source: nil))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = NSHostingView(rootView: WindowWash().environment(fonola.player))
            /// Red less blue at the top.
            @MainActor func warmth() async throws -> CGFloat {
                try await Task.sleep(for: .milliseconds(1200))   // its own fade
                let view = window.contentView!
                let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: picture)
                let color = try #require(picture.colorAt(x: picture.pixelsWide / 2, y: 4)?.usingColorSpace(.deviceRGB))
                return color.redComponent - color.blueComponent
            }
            let red = try await warmth()
            #expect(red > 0.1)
            fonola.player.next()
            let between = try await warmth()
            #expect(abs(between - red) < 0.05, "the last song's until the next one's has come")
            LateCover.come()
            let blue = try await warmth()
            #expect(blue < -0.1)
        }
    }

    /// The next song's cover is there before it plays, whether or not a window shows it.
    @Test func theNextCoverIsFetchedAhead() async throws {
        try await TestWindow.with(Self.small) { fonola in
            let urls = (1...3).map { URL(string: "https://lh3.googleusercontent.com/ahead\($0)")! }
            let songs = urls.enumerated().map { n, url in
                var song = QueueItem(videoID: "song\(n)", title: "Song \(n)", artist: "Artist")
                song.artworkURL = url
                return song
            }
            let watch = Task { await NextCover.keepUp(with: fonola.player) }
            defer { watch.cancel() }
            fonola.player.restore(SavedQueue(items: songs, index: 0, position: 0, source: nil))
            /// It's fetched behind everything else, so on a busy Mac it takes its time.
            @MainActor func comes(_ url: URL) async -> Bool {
                let limit = Date.now.addingTimeInterval(8)
                while Covers.cached(url) == nil, Date.now < limit { try? await Task.sleep(for: .milliseconds(20)) }
                return Covers.cached(url) != nil
            }
            #expect(await comes(urls[1]))
            #expect(Covers.cached(urls[2]) == nil)
            fonola.player.next()
            #expect(await comes(urls[2]))
        }
    }

    /// The round button on Now Playing's cover fades with the page as the cover flies down to the player.
    @Test func trackInfoFadesWithNowPlaying() {
        #expect([1, 0.5, 0].map { FlippableArtwork.infoOpacity(isAsked: true, arrival: $0) } == [1, 0.5, 0])
        #expect(FlippableArtwork.infoOpacity(isAsked: false, arrival: 1) == 0)
    }
}
