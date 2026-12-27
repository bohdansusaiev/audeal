import Foundation
import os
import Testing
@testable import YTMKit

/// The channel a search names, which YouTube Music's search leaves out: read from the links on the videos it finds.
struct ChannelSearchTests {
    private let id = "UCbDgBFAketcO26wz-pR6OKA"
    private let channel = ArtistCard(browseID: "UCbDgBFAketcO26wz-pR6OKA", name: "Anjunadeep",
                                     subtitle: "Channel • 1.13M subscribers", thumbnails: [])
    private let album = ShelfItem.album(AlbumCard(browseID: "MPREb", title: "Anjunadeep The Yearbook 2025",
                                                  subtitle: "Album", artists: [], thumbnails: [], isExplicit: false))

    /// Three of the five videos are Anjunadeep's.
    @Test func theChannelMostVideosAreBy() throws {
        let videos = try fixture("search_videos")
        for query in ["anjunadeep", "ANJUNA ", "Anjunadéep"] {
            #expect(Pages.channel(named: query, in: videos) == id, "\(query)")
        }
        #expect(Pages.channel(named: "anjunadeep edition", in: videos) == nil, "not its name")
        #expect(Pages.channel(named: "above", in: videos) == nil, "two videos of a channel's aren't enough")
        #expect(Pages.channel(named: "anjunadeep", in: .null) == nil)
    }

    @Test func itLeadsWhereItsWholeNameWasSearched() {
        let found = SearchResults(topResult: album, sections: [Shelf(title: nil, items: [])], continuation: nil)
        let named = found.adding(channel, searched: "anjunadeep ", filtered: false)
        #expect(named.topResult == .artist(channel))
        #expect(named.sections.flatMap(\.items) == [album], "the top result it took the place of isn't lost")

        let partly = found.adding(channel, searched: "anjuna", filtered: false)
        #expect(partly.topResult == album)
        #expect(partly.sections.flatMap(\.items) == [.artist(channel)])
    }

    /// Among Artists there's no top result; and an artist of the same name stays first.
    @Test func itTakesNoOneElsesPlace() {
        let artists = SearchResults(topResult: nil, sections: [], continuation: "more")
            .adding(channel, searched: "anjunadeep", filtered: true)
        #expect(artists.topResult == nil)
        #expect(artists.sections.flatMap(\.items) == [.artist(channel)])
        #expect(artists.continuation == "more")

        let artist = ShelfItem.artist(ArtistCard(browseID: "UCartist", name: "Anjunadeep", subtitle: "Artist",
                                                 thumbnails: []))
        let found = SearchResults(topResult: artist, sections: [], continuation: nil)
            .adding(channel, searched: "anjunadeep", filtered: false)
        #expect(found.topResult == artist)
        #expect(found.sections.flatMap(\.items) == [.artist(channel)])
    }

    /// Every search waited for the channel's two requests, up to 15 seconds each where one got stuck.
    @Test(.timeLimit(.minutes(1))) func resultsDontWaitForTheChannel() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StuckVideos.self]
        let client = YTMClient(session: URLSession(configuration: configuration),
                               visitors: VisitorStore(load: { nil }, save: { _ in }))
        var updates = client.searching("anjunadeep", grace: .milliseconds(10)).makeAsyncIterator()
        #expect(try await updates.next() != nil)
        // Not timed: a busy Mac takes seconds for this.
        #expect(!StuckVideos.gaveUp.withLock { $0 }, "they came while the channel's request was still stuck")
    }

    /// Where the results show already, what's about to be clicked isn't moved.
    @Test func aLateChannelIsntTheTopResult() {
        let found = SearchResults(topResult: album, sections: [], continuation: nil)
            .adding(channel, searched: "anjunadeep", filtered: false, isLate: true)
        #expect(found.topResult == album)
        #expect(found.sections.flatMap(\.items) == [.artist(channel)])
    }
}

/// Answers all but the search for videos, which never ends.
private final class StuckVideos: URLProtocol, @unchecked Sendable {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    /// The search for videos was let go of, once its time was up.
    static let gaveUp = OSAllocatedUnfairLock(initialState: false)
    private var isStuck = false

    override func stopLoading() { if isStuck { Self.gaveUp.withLock { $0 = true } } }

    override func startLoading() {
        guard let url = request.url else { return }
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let read = stream.read(&buffer, maxLength: buffer.count), read > 0 { body.append(contentsOf: buffer[..<read]) }
        }
        if String(bytes: body, encoding: .utf8)?.contains("\"params\"") == true {
            isStuck = true
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
