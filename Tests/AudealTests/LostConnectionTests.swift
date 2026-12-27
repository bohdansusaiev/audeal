import AVFoundation
import Synchronization
import Testing
import YTMKit
@testable import Audeal

/// The connection goes while music plays, and comes back: pretend ones, the songs silent files. One at a
/// time: the player's other tests, at the same moment, are timed.
@MainActor @Suite(.serialized)
struct LostConnectionTests {
    private let connection = Connection(isOnline: true)
    private let line = Line()

    /// The next song was asked for once: no answer at that moment, and there was a pause at best between the two.
    @Test func theNextSongIsAskedForAgainWhileThisOnePlays() async throws {
        let player = try await makePlayer(retries: [.milliseconds(20), .milliseconds(20), .milliseconds(20)])
        line.fail(["b"], URLError(.networkConnectionLost), times: 3)
        player.play(["a", "b"].map(song))
        try await wait { player.decks.allSatisfy { $0.currentItem != nil } }
        #expect(player.decks.allSatisfy { $0.currentItem != nil } && player.current?.videoID == "a" && player.isPlaying)
        #expect(line.asked.filter { $0 == "b" }.count == 4)
    }

    /// Three more times and no more, and a refusal isn't asked about again.
    @Test(arguments: [true, false]) func theNextSongIsntAskedForForEver(isOffline: Bool) async throws {
        let player = try await makePlayer(retries: [.milliseconds(10), .milliseconds(10), .milliseconds(10)])
        line.fail(["b"], isOffline ? URLError(.timedOut) : YTMError.unplayable("removed"))
        player.play(["a", "b"].map(song))
        try await wait { line.asked.filter { $0 == "b" }.count == (isOffline ? 4 : 1) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(line.asked.filter { $0 == "b" }.count == (isOffline ? 4 : 1))
    }

    /// Partway through a song: AVPlayer gave up on it and nothing noticed, the player still saying it played.
    @Test func aSongThatBreaksOffGoesOnWhereItWas() async throws {
        let player = try await makePlayer()
        try await breakOff(player)
        #expect(player.current?.videoID == "a" && player.lastError != nil && player.position >= 3)
        #expect(player.decks.allSatisfy { $0.rate == 0 })
        connection.changed(to: true)
        try await plays("a", player)
        #expect(player.position >= 3 && player.lastError == nil)
    }

    /// Skipped to without a connection, a song plays once there is one.
    @Test func aSongThatCouldntStartStarts() async throws {
        let player = try await makePlayer()
        connection.changed(to: false)
        line.fail(["a"], URLError(.notConnectedToInternet), times: 1)
        player.play([song("a")])
        try await wait { player.lastError != nil }
        #expect(!player.isPlaying)
        connection.changed(to: true)
        try await plays("a", player)
    }

    /// The music doesn't come on by itself where someone has turned to something else, or a long while later.
    @Test(arguments: ["Pause", "the sleep timer", "a queue that's late", "too late", "refused"])
    func itStaysOff(_ why: String) async throws {
        let player = try await makePlayer(outage: why == "too late" ? 0 : 600)
        try await breakOff(player, by: why == "refused" ? YTMError.unplayable("gone") : URLError(.networkConnectionLost))
        switch why {
        case "Pause": player.pause()
        case "the sleep timer": SleepTimer(player: player).fire()
        case "a queue that's late": _ = player.newPick()
        default: break
        }
        let asked = line.asked.count
        connection.changed(to: true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(!player.isPlaying && line.asked.count == asked)
        player.togglePlay()
        try await plays("a", player)
        #expect(player.position >= 3)
    }

    /// Paused as the connection went: Play is still the person's to press.
    @Test func aPausedSongStaysPaused() async throws {
        let player = try await makePlayer()
        player.play([song("a")], at: 3)
        try await plays("a", player)
        player.togglePlay()
        connection.changed(to: false)
        failToEnd(player, URLError(.networkConnectionLost))
        connection.changed(to: true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(!player.isPlaying && line.asked == ["a"])
    }

    /// Something else picked meanwhile plays on.
    @Test func whatWasPickedMeanwhilePlaysOn() async throws {
        let player = try await makePlayer()
        try await breakOff(player)
        player.play([song("b")])
        try await plays("b", player)
        connection.changed(to: true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(player.current?.videoID == "b" && player.isPlaying && line.asked == ["a", "b"])
    }

    /// Back, but not really: one try, not one for each time the network comes and goes.
    @Test func itTriesOnce() async throws {
        let player = try await makePlayer()
        try await breakOff(player)
        line.fail(["a"], URLError(.cannotFindHost))
        connection.changed(to: true)
        try await wait { line.asked.count == 2 && !player.isPlaying }
        for isOnline in [false, true, false, true] {
            connection.changed(to: isOnline)
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!player.isPlaying && line.asked == ["a", "a"])
    }

    // MARK: - Helpers

    /// `a` plays from 3 s on, then the connection goes and the song with it.
    private func breakOff(_ player: Player, by error: any Error = URLError(.networkConnectionLost)) async throws {
        player.play([song("a")], at: 3)
        try await plays("a", player)
        connection.changed(to: false)
        failToEnd(player, error)
        #expect(!player.isPlaying)
    }

    private func failToEnd(_ player: Player, _ error: any Error) {
        let playing = player.decks.first { $0.currentItem != nil }?.currentItem
        #expect(playing != nil)
        NotificationCenter.default.post(name: AVPlayerItem.failedToPlayToEndTimeNotification, object: playing,
                                        userInfo: [AVPlayerItemFailedToPlayToEndTimeErrorKey: error])
    }

    private func makePlayer(retries: [Duration] = [], outage: TimeInterval = 600) async throws -> Player {
        let file = try await silence(seconds: 20)
        let player = Player(resolve: { [line] id in
            try line.ask(id)
            return .local(file, duration: 20, loudnessDb: nil)
        }, connection: connection, patience: .init(retries: retries, outage: outage))
        keepingDefaults { player.settings.enabled = false }
        return player
    }

    private func plays(_ id: String, _ player: Player) async throws {
        let from = player.position
        func isHeard() -> Bool {
            player.current?.videoID == id && player.isPlaying && player.position > from + 0.05
                && player.decks.contains { $0.rate > 0 }
        }
        try await wait(for: isHeard)
        #expect(isHeard())
    }

    private func wait(for done: () -> Bool) async throws {
        for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(20)) }
    }
}

/// What YouTube was asked for, and which songs it doesn't answer about.
private final class Line: Sendable {
    private let state = Mutex<(asked: [String], failing: Set<String>, error: any Error, times: Int)>(
        ([], [], CancellationError(), 0))

    var asked: [String] { state.withLock(\.asked) }

    func fail(_ songs: Set<String>, _ error: any Error, times: Int = .max) {
        state.withLock { ($0.failing, $0.error, $0.times) = (songs, error, times) }
    }

    func ask(_ id: String) throws {
        try state.withLock {
            $0.asked.append(id)
            guard $0.failing.contains(id), $0.times > 0 else { return }
            $0.times -= 1
            throw $0.error
        }
    }
}

private func song(_ id: String) -> QueueItem { QueueItem(videoID: id, title: id, artist: "") }
