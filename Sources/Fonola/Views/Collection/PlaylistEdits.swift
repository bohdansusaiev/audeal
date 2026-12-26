import Foundation
import YTMKit

/// How YouTube Music shapes a playlist. Tests have a pretend one.
protocol PlaylistEditing: Sendable {
    func movePlaylistEntries(_ playlistID: String, _ moves: [PlaylistMove]) async throws
    func addPlaylistEntries(_ playlistID: String, videoIDs: [String]) async throws -> [String]
    func removePlaylistEntries(_ playlistID: String, _ songs: [Track]) async throws
    func sortPlaylist(_ sort: PlaylistSort) async throws
}

extension YTMClient: PlaylistEditing {}

/// The changes to one of the account's playlists on their way to YouTube Music, one after another: sent side by side
/// they'd land in any order. Outlives the playlist's page (`PlaylistSaver` keeps it), as Undo does.
@MainActor
final class PlaylistEdits {
    /// YouTube Music didn't say what the entries it added are: only the page, loaded again, does.
    struct Unnamed: Error {}

    let client: any PlaylistEditing
    /// The playlist's page shown last: Undo works on it, not on one left earlier.
    private(set) weak var shown: PlaylistSongs?
    /// The entries as YouTube Music has them, in Manual ordering: moves are worked out from here.
    private var order: [String] = []
    /// A song put back is a new entry: its old id leads to the new one, for Undo steps made before that.
    private var renamed: [String: String] = [:]
    /// The entries of songs put back, by the ids they had here until YouTube Music named them.
    private var named: [String: String] = [:]
    private var placeholders = 0
    private var last: Task<Bool, Never>?
    private var waiting = 0
    /// Goes up with each refusal: what was waiting then isn't sent.
    private var round = 0
    private var needsReload = false
    /// When the last one was done: a page read before that may not have it.
    private var ended: ContinuousClock.Instant?
    /// Whose edit is being sent.
    private var owner: Identity?
    private weak var account: Account?

    init(account: Account, client: any PlaylistEditing) {
        self.account = account
        self.client = client
    }

    var isBusy: Bool { waiting > 0 }

    /// Sends `edit` once those before it are done; whether it was sent and taken. After a refusal the ones waiting are
    /// left out and the page loads again, to show what YouTube Music has. So they are once another account is in use.
    @discardableResult
    func send(_ what: String, from songs: PlaylistSongs,
              _ edit: @escaping @MainActor () async throws -> Void) -> Task<Bool, Never> {
        let before = last, round = round, owner = account?.identity
        waiting += 1
        let task = Task {
            _ = await before?.value
            let isDone = round == self.round ? await make(what, as: owner, edit) : false
            waiting -= 1
            ended = .now
            if !isDone || songs !== shown { needsReload = true }
            if waiting == 0, needsReload {
                needsReload = false
                if account?.identity == owner { shown?.loadAgain() }
            }
            return isDone
        }
        last = task
        return task
    }

    private func make(_ what: String, as owner: Identity?, _ edit: @MainActor () async throws -> Void) async -> Bool {
        self.owner = owner
        do {
            try checkOwner()
            try await edit()
            return true
        } catch {
            round += 1
            if !(error is Unnamed), account?.identity == owner { account?.fail(what, error) }
            return false
        }
    }

    /// Between the requests of one edit: the rest isn't for the account that's in use now.
    private func checkOwner() throws {
        guard let account, account.identity == owner else { throw CancellationError() }
    }

    /// Once those on their way are done, the page loads again.
    func reloadWhenDone() { needsReload = true }

    /// `songs` is the playlist's page now, with every song in `entries`, or nil while they load. Answers whether it
    /// shows them: not while changes made on it are on their way, which the list just read may not have.
    func show(_ songs: PlaylistSongs, entries: [String]?) -> Bool {
        let isNew = shown !== songs
        shown = songs
        if isBusy {
            needsReload = true
            return isNew
        }
        if let entries {
            order = entries
            // It's there: what came in its place was refused.
            if !renamed.isEmpty { entries.forEach { renamed[$0] = nil } }
        }
        if isNew, let ended, ended > songs.asked { songs.loadAgain() }
        return true
    }

    // MARK: Entries

    /// The id for a song put back in the place of `entry`, until YouTube Music names it. A new one each time: taken out
    /// again and put back before the answer, it's another entry.
    func placeholder(for entry: String) -> String {
        placeholders += 1
        let id = "put back \(placeholders)"
        renamed[entry] = id
        return id
    }

    func name(_ placeholder: String, _ entry: String) {
        named[placeholder] = entry
        if renamed[placeholder] == nil { renamed[placeholder] = entry }
        renamed[entry] = nil
    }

    /// YouTube Music's id for that very entry, not for one put back in its place since.
    func entry(_ id: String) -> String { named[id] ?? id }

    /// The id now of the entry, or of the one in its place.
    func current(_ entry: String) -> String {
        var entry = entry
        while let next = renamed[entry] { entry = next }
        return entry
    }

    func current(_ entries: [String]) -> [String] { renamed.isEmpty ? entries : entries.map(current) }

    func added(_ entries: [String]) { order += entries }

    func removed(_ entries: Set<String>) { order.removeAll(where: entries.contains) }

    /// Moves the entries YouTube Music has into the order of `wanted`. One it doesn't have yet is left for its own
    /// edit, and so is one it still has.
    func arrange(_ playlistID: String, as wanted: [String]) async throws {
        let had = Set(order), wants = Set(wanted)
        let new = wanted.filter(had.contains)
        let moves = YTMClient.moves(from: order.filter(wants.contains), to: new)
        guard !moves.isEmpty else { return }
        try checkOwner()
        try await client.movePlaylistEntries(playlistID, moves)
        order = new + order.filter { !wants.contains($0) }
        devLog("moved \(moves.count) in \(playlistID)")
    }
}

extension [Track] {
    /// With other ids for their entries.
    func withEntries(_ id: (String) -> String) -> [Track] {
        map { song in
            guard let entry = song.setVideoID else { return song }
            var song = song
            song.setVideoID = id(entry)
            return song
        }
    }

    /// These songs in the order of `entries`. One that isn't among those stays under the song it's under now, and
    /// none is left out.
    func arranged(as entries: [String]) -> [Track] {
        let known = Set(entries)
        var first: [Track] = [], groups: [String: [Track]] = [:], under: String?
        for song in self {
            if let entry = song.setVideoID, known.contains(entry) { under = entry }
            if let under { groups[under, default: []].append(song) } else { first.append(song) }
        }
        return entries.reduce(into: first) { $0 += groups.removeValue(forKey: $1) ?? [] }
    }
}
