import Foundation
import YTMKit

/// The last few songs' streams, found or on their way: going back, skipping on or a change to the queue doesn't ask
/// YouTube for them again. Everyone who wants a song waits for the one request.
@MainActor
final class FoundStreams {
    private struct Found {
        let id: UUID
        let videoID: String
        /// Whom it was asked for as.
        let owner: AnyHashable?
        let request: Task<ResolvedStream, any Error>
        /// Once it's here.
        var stream: ResolvedStream?
        /// It was given out to be played.
        var isUsed = false
    }

    private static let most = 6
    private let resolve: Player.Resolver
    /// Whom YouTube is asked as: what was found as one account isn't for another, which may play other songs.
    var owner: () -> AnyHashable? = { nil }
    /// The one wanted last comes last.
    private var found: [Found] = []

    init(resolve: @escaping Player.Resolver) { self.resolve = resolve }

    /// The song's stream, to play. A request already on its way can fail for a reason that's gone by now (offline a
    /// moment ago): then it's asked for once more, unless YouTube refused the song. `isReused`: it was played before,
    /// so where it doesn't work any more, a new one may.
    func stream(_ videoID: String) async throws -> (stream: ResolvedStream, isReused: Bool) {
        if let early = usable(videoID) {
            do {
                let stream = try await early.request.value
                if !Self.isExpired(stream) { return use(stream, of: early.id) }
            } catch {
                if Task.isCancelled || Player.isRefusal(error) { throw error }
            }
        }
        try Task.checkCancellation()
        let asked = usable(videoID) ?? ask(videoID)
        return use(try await asked.request.value, of: asked.id)
    }

    /// Finds the song's stream for later, unless it's here or on its way.
    func expect(_ videoID: String) {
        if usable(videoID) == nil { _ = ask(videoID) }
    }

    /// Calls off the requests for other songs than these: nobody waits for them any more.
    func cancelRequests(except wanted: Set<String>) {
        found.removeAll { song in
            guard song.stream == nil, !wanted.contains(song.videoID) else { return false }
            song.request.cancel()
            return true
        }
    }

    /// The song has to be asked for again: its stream didn't play, or it's now on this Mac, or no longer.
    func forget(_ videoID: String) { found.removeAll { $0.videoID == videoID } }

    private func ask(_ videoID: String) -> Found {
        forget(videoID)
        let id = UUID()
        let song = Found(id: id, videoID: videoID, owner: owner(), request: Task { [weak self, resolve] in
            do {
                let stream = try await resolve(videoID)
                if let self, let i = found.firstIndex(where: { $0.id == id }) { found[i].stream = stream }
                return stream
            } catch {   // gone before anyone hears of it, so that they can ask again
                self?.found.removeAll { $0.id == id }
                throw error
            }
        })
        found.append(song)
        if found.count > Self.most { found.removeFirst() }
        return song
    }

    /// The song's request, unless what it brought no longer works or was for another account.
    private func usable(_ videoID: String) -> Found? {
        let owner = owner()
        return found.first {
            $0.videoID == videoID && $0.owner == owner && !($0.stream.map(Self.isExpired) ?? false)
        }
    }

    private func use(_ stream: ResolvedStream, of id: UUID) -> (stream: ResolvedStream, isReused: Bool) {
        guard let i = found.firstIndex(where: { $0.id == id }) else { return (stream, false) }   // forgotten meanwhile
        var song = found.remove(at: i)
        let isReused = song.isUsed
        song.isUsed = true
        found.append(song)
        return (stream, isReused)
    }

    static func isExpired(_ stream: ResolvedStream) -> Bool { isPast(stream.expiresAt) }

    /// Whether an address that works until `expiry` is too old to start on.
    static func isPast(_ expiry: Date?) -> Bool { expiry.map { $0 < .now.addingTimeInterval(30) } ?? false }
}
