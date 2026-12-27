import AppKit
import SwiftUI
import Testing
import YTMKit
@testable import Audeal

/// What's on its way says so, and what failed for want of a connection comes by itself.
@MainActor @Suite(.serialized)
struct WaitingTests {
    /// From Play until the song is heard, and not while it's paused.
    @Test func aSongOnItsWayIsStarting() async throws {
        let file = try await silence(seconds: 10)
        let (answer, comes) = AsyncStream.makeStream(of: Void.self)
        let player = Player(resolve: { _ in
            for await _ in answer { break }
            return .local(file, duration: 10, loudnessDb: nil)
        })
        #expect(!player.isStarting)
        player.play([QueueItem(videoID: "a", title: "a", artist: "")])
        #expect(player.isStarting)
        player.togglePlay()
        #expect(!player.isStarting)
        player.togglePlay()
        #expect(player.isStarting)
        comes.yield()
        for _ in 0..<500 where player.isStarting { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!player.isStarting && player.isPlaying && player.position > 0)
    }

    /// Once for each time the connection comes back, and not before.
    @Test func aPageTriesAgainWhenTheConnectionIsBack() async throws {
        let connection = Connection(isOnline: true)
        var tries = 0
        var problem = PageProblem("Couldn’t load this page", detail: "Offline") { tries += 1 }
        problem.connection = connection
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: problem)
        window.contentView = host
        func settle() async throws {
            for _ in 0..<10 {
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        try await settle()
        connection.changed(to: false)
        try await settle()
        #expect(tries == 0)
        connection.changed(to: true)
        try await settle()
        #expect(tries == 1)
    }
}
