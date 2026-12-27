import Foundation
import Synchronization
import Testing
@testable import YTMKit
@testable import Audeal

/// Songs found lately aren't asked for again; those nobody waits for any more aren't found.
/// One at a time: the player's other tests, at the same moment, are timed.
@MainActor @Suite(.serialized)
struct FoundStreamsTests {
    /// Next twice asked for the song after next a second time, and Previous for the one just heard.
    @Test func skippingBackAndForthAsksForEachSongOnce() async throws {
        let youTube = PretendStreams(), player = try await makePlayer(youTube)
        player.play(["a", "b", "c", "d"].map(song))
        try await isReady(player, for: "b", youTube)
        player.next()
        player.next()
        try await plays("c", player)
        try await isReady(player, for: "d", youTube)
        player.skipToPreviousTrack()
        try await plays("b", player)
        #expect(youTube.asked == ["a", "b", "c", "d"])
    }

    /// The deck held the next song already, and any change to the queue emptied it and asked for that song again.
    @Test func aQueueEditKeepsTheNextSongReady() async throws {
        let youTube = PretendStreams(), player = try await makePlayer(youTube)
        player.play(["a", "b", "c", "d"].map(song))
        try await isReady(player, for: "b", youTube)
        let item = player.decks[1].currentItem
        #expect(item != nil)
        player.move(fromOffsets: [3], toOffset: 2)
        player.remove(atOffsets: [2])
        player.insert(song("e"), at: 3)
        #expect(player.decks[1].currentItem === item && youTube.asked == ["a", "b"])
        player.move(fromOffsets: [1], toOffset: 3)   // c is next now, then back
        player.move(fromOffsets: [2], toOffset: 1)
        try await isReady(player, for: "b", youTube)
        player.next()
        try await plays("b", player)
        #expect(youTube.asked.filter { $0 == "b" }.count == 1)
    }

    /// Picking one song after another left all of them being looked for.
    @Test func aSongPassedByIsntLookedForAnyLonger() async throws {
        let youTube = PretendStreams(slow: ["a", "b"]), player = try await makePlayer(youTube)
        player.play(["a"].map(song))
        try await wait { youTube.asked == ["a"] }
        player.play(["x", "a"].map(song))   // it's next: still wanted
        try await plays("x", player)
        try await Task.sleep(for: .milliseconds(100))
        #expect(youTube.asked == ["a", "x"] && youTube.cancelled.isEmpty)
        player.play(["x"].map(song))
        try await wait { youTube.cancelled == ["a"] }
        #expect(youTube.cancelled == ["a"])
        player.expect("b")
        try await wait { youTube.asked.last == "b" }
        player.play(["x"].map(song))
        try await wait { youTube.cancelled == ["a", "b"] }
        #expect(youTube.cancelled == ["a", "b"])
    }

    @Test func aStreamThatNoLongerWorksIsAskedForAgain() async throws {
        let youTube = PretendStreams(), player = try await makePlayer(youTube)
        func again(_ why: String, _ change: () -> Void) async throws {
            let before = youTube.asked.count
            change()
            player.play([song("a")])
            try await plays("a", player)
            #expect(youTube.asked.count == before + 1, "\(why)")
        }
        try await again("the first time") {}
        player.play([song("a")])
        try await plays("a", player)
        #expect(youTube.asked == ["a"])
        try await again("a download came or went") { player.forgetStream("a") }
        youTube.expiry = .now.addingTimeInterval(20)
        try await again("asked for once more, for what's about to run out") { player.forgetStream("a") }
        youTube.expiry = .distantFuture
        try await again("it's about to run out") {}
    }

    /// An address that has stopped working since (another network, a file moved) isn't the song's fault.
    @Test func aStreamPlayedBeforeThatFailsIsFoundAnew() async throws {
        let youTube = PretendStreams(), player = try await makePlayer(youTube)
        let file = URL.temporaryDirectory.appending(path: "\(UUID()).mov")
        try FileManager.default.copyItem(at: try await silence(seconds: 9), to: file)
        youTube.files["a"] = file
        player.play([song("a")])
        try await plays("a", player)
        youTube.files["a"] = nil
        try FileManager.default.removeItem(at: file)
        player.play([song("a")])
        try await plays("a", player)
        #expect(youTube.asked == ["a", "a"] && player.lastError == nil)
    }

    /// Twice in a row in the queue, a song that won't play was found and loaded again and again without end.
    @Test func aSongThatWontPlayTwiceInARowStops() async throws {
        let youTube = PretendStreams(), player = try await makePlayer(youTube)
        youTube.files["a"] = URL(filePath: "/none.mov")
        player.play(["a", "a"].map(song))
        try await wait { player.lastError != nil }
        #expect(!player.isPlaying && player.lastError != nil && youTube.asked.count <= 3)
    }

    /// Six at most: they carry their songs' first seconds.
    @Test func onlyTheLastFewAreKept() async throws {
        let youTube = PretendStreams()
        youTube.file = try await silence(seconds: 9)
        let found = FoundStreams(resolve: youTube.resolve)
        for id in ["a", "b", "c", "d", "e", "f", "a", "g"] { _ = try await found.stream(id) }
        _ = try await found.stream("a")   // wanted lately, so b went
        #expect(youTube.asked == ["a", "b", "c", "d", "e", "f", "g"])
        _ = try await found.stream("b")
        #expect(youTube.asked.last == "b" && youTube.asked.count == 8)
    }

    private func makePlayer(_ youTube: PretendStreams) async throws -> Player {
        youTube.file = try await silence(seconds: 9)
        let player = Player(resolve: youTube.resolve)
        keepingDefaults { player.settings.enabled = false }
        return player
    }

    private func isReady(_ player: Player, for next: String, _ youTube: PretendStreams) async throws {
        try await wait { youTube.asked.contains(next) && player.decks.allSatisfy { $0.currentItem != nil } }
        #expect(player.upNext?.videoID == next)
    }

    private func plays(_ id: String, _ player: Player) async throws {
        try await wait { player.current?.videoID == id && player.isPlaying && player.position > 0 }
        #expect(player.current?.videoID == id && player.isPlaying && player.position > 0)
    }

    private func wait(for done: () -> Bool) async throws {
        for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(20)) }
    }
}

/// YouTube's side: which songs it was asked for, and which requests were called off.
private final class PretendStreams: Sendable {
    private struct State {
        var asked: [String] = [], cancelled: [String] = []
        var file: URL?, files: [String: URL] = [:], expiry: Date?
    }
    private let state = Mutex(State())
    /// Songs that take for ever to find.
    private let slow: Set<String>

    init(slow: Set<String> = []) { self.slow = slow }

    var asked: [String] { state.withLock(\.asked) }
    var cancelled: [String] { state.withLock(\.cancelled) }
    var file: URL? { get { state.withLock(\.file) } set { state.withLock { $0.file = newValue } } }
    var files: [String: URL] { get { state.withLock(\.files) } set { state.withLock { $0.files = newValue } } }
    var expiry: Date? { get { state.withLock(\.expiry) } set { state.withLock { $0.expiry = newValue } } }

    var resolve: Player.Resolver {
        { [self] id in
            let now = state.withLock { $0.asked.append(id); return $0 }
            if slow.contains(id) {
                do { try await Task.sleep(for: .seconds(60)) } catch {
                    state.withLock { $0.cancelled.append(id) }
                    throw error
                }
            }
            return ResolvedStream(url: now.files[id] ?? now.file!, isHLS: false, mimeType: "", bitrate: nil,
                                  contentLength: nil, duration: 9, loudnessDb: nil, expiresAt: now.expiry, hlsURL: nil)
        }
    }
}

private func song(_ id: String) -> QueueItem { QueueItem(videoID: id, title: id, artist: "") }
