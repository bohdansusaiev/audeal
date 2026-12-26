import Foundation
import Testing
@testable import Fonola

/// The volume, Shuffle and Repeat, from one launch to the next.
@MainActor
struct PlayerMemoryTests {
    @Test func theNextLaunchFindsThemAsTheyWere() {
        let memory = MemoryDefaults()
        let player = makePlayer(memory)
        #expect(player.volume == 1 && !player.isShuffled && player.repeats == .off, "as on the first launch")
        player.volume = 0.25
        player.isShuffled = true
        player.repeats = .one
        player.saveVolume()   // at quit

        let next = makePlayer(memory)
        #expect(next.volume == 0.25 && next.isShuffled && next.repeats == .one)
        let queue = ["a", "b", "c", "d", "e", "f", "g", "h"].map(song)
        next.restore(SavedQueue(items: queue, index: 1, position: 0, source: nil))
        #expect(next.queue == queue && next.index == 1, "the queue it left isn't shuffled again")
    }

    /// Dragged along the slider, it's written once.
    @Test func theVolumeIsSavedOnceItRests() async throws {
        let memory = CountingDefaults()
        let player = makePlayer(memory)
        for step in 1...50 { player.volume = Float(step) / 100 }
        #expect(memory.object(forKey: "volume") == nil)
        for _ in 0..<500 where memory.object(forKey: "volume") == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(memory.double(forKey: "volume") == 0.5 && memory.writes == 1)
    }

    @Test(arguments: [(-3, 0), (7, 1), (.infinity, 1), (.nan, 1)] as [(Double, Float)])
    func theVolumeStaysOnItsScale(given: Double, kept: Float) {
        let memory = MemoryDefaults()
        memory.set(given, forKey: "volume")
        #expect(makePlayer(memory).volume == kept)
        let player = makePlayer(MemoryDefaults())
        player.volume = Float(given)
        #expect(player.volume == kept && player.decks.allSatisfy { $0.volume <= 1 })
    }

    /// A newer Fonola may have saved a kind this one doesn't know.
    @Test func whatItCantReadIsLeftOff() {
        let memory = MemoryDefaults()
        memory.set("backwards", forKey: "repeat")
        memory.set("loud", forKey: "volume")
        let player = makePlayer(memory)
        #expect(player.repeats == .off && player.volume == 1)
        #expect(memory.string(forKey: "repeat") == "backwards")
    }

    private func makePlayer(_ memory: UserDefaults) -> Player {
        Player(resolve: { _ in throw CancellationError() }, memory: memory)
    }
}

private final class CountingDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]
    private(set) var writes = 0

    init() { super.init(suiteName: nil)! }
    override func object(forKey key: String) -> Any? { values[key] }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func double(forKey key: String) -> Double { values[key] as? Double ?? 0 }
    override func set(_ value: Any?, forKey key: String) {
        values[key] = value
        writes += 1
    }
    override func set(_ value: Double, forKey key: String) { set(value as Any?, forKey: key) }
}

private func song(_ id: String) -> QueueItem { QueueItem(videoID: id, title: id, artist: "") }
