import Foundation
import YTMKit

// MARK: - Rating songs

extension Account {
    /// Likes or unlikes a song: the button changes at once, and changes back if YouTube says no.
    func setLiked(_ isLiked: Bool, videoID: String, track: Track? = nil) async {
        await rate(videoID, isLiked ? .like : .indifferent, track: track)
    }

    /// Likes, unlikes or dislikes a song. Rating controls change at once, and revert if YouTube says no.
    /// Only this song's: others may be rated meanwhile, and another account come into use. The same song's go one after
    /// another, or YouTube could keep the older of two.
    func rate(_ videoID: String, _ rating: Rating, track: Track? = nil,
              send: @escaping @Sendable (String, Rating) async throws -> Void = { try await ytm.rate($0, $1) }) async {
        let owner = session, edit = ratings[videoID] ?? RatingEdit(kept: self.rating(of: videoID))
        ratings[videoID] = edit
        edit.count += 1
        let number = edit.count, before = edit.last
        show(rating, of: videoID)
        let sending = Task {
            _ = await before?.value
            do {
                try await send(videoID, rating)
                edit.kept = rating
                return nil as Error?
            } catch { return error }
        }
        edit.last = sending
        let error = await sending.value
        guard session === owner else { return }
        if error == nil { rated[videoID] = (rating, .now) }
        if edit.count == number {   // not rated again since
            ratings[videoID] = nil
            show(edit.kept, of: videoID)
            list(videoID, as: edit.kept, track: track ?? knownTrack(videoID))
        }
        if let error { fail("\(rating.rawValue) a song", error) }
    }

    func rating(of videoID: String) -> Rating {
        likedIDs.contains(videoID) ? .like : dislikedIDs.contains(videoID) ? .dislike : .indifferent
    }

    /// Liked Music as YouTube answered to a question asked at `asked`, with the ratings since, which may not be in it:
    /// fifty pages one after another take a while.
    func withRatings(since asked: Date, _ songs: [Track]) -> [Track] {
        var late = rated.filter { $0.value.at >= asked }.mapValues(\.rating)
        for id in ratings.keys { late[id] = rating(of: id) }
        guard !late.isEmpty else { return songs }
        var songs = songs.filter { late[$0.videoID] == nil || late[$0.videoID] == .like }
        let there = Set(songs.map(\.videoID))
        for (id, rating) in late where rating == .like && !there.contains(id) {
            guard let track = liked?.first(where: { $0.videoID == id }) ?? knownTrack(id) else { continue }
            songs.insert(track, at: 0)
        }
        return songs
    }}

/// A song's ratings on their way to YouTube, in turn.
@MainActor final class RatingEdit {
    /// What YouTube has, as far as is known.
    var kept: Rating
    var count = 0
    var last: Task<Error?, Never>?
    init(kept: Rating) { self.kept = kept }
}
