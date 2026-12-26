import Foundation
import Observation
import WidgetShared
import YTMKit

/// Library › Downloads: songs, albums and playlists kept on this Mac to play without a connection.
/// The index (Application Support/Echium/downloads.json) says what's where. Two songs download at a
/// time; a removed download's files go to the Trash, never straight out.
@MainActor @Observable
final class Downloads {
    private(set) var index = DownloadIndex() { didSet { saveSoon() } }
    /// Songs queued (0) or downloading, by video id: the share fetched.
    private(set) var progress: [String: Double] = [:]
    /// Why the last download failed, or what a removal left behind, for an alert.
    var problem: String?
    private(set) var problemTitle = ""
    /// A download failed for a reason that passes: none starts until the connection is back, or a while has gone by.
    private(set) var isWaiting = false

    /// For `.alert(isPresented:)`: dismissing the alert clears the problem.
    var showsProblem: Bool {
        get { problem != nil }
        set { if !newValue { problem = nil } }
    }

    private static let limit = 2
    private let indexURL: URL
    private let outside: Outside
    private let connection: Connection
    private let launch = Date.now
    /// The one write of the index that waits; it takes the index as it is by then.
    @ObservationIgnored private var saveWaiting: Task<Void, Never>?
    @ObservationIgnored private var saveFailed = false
    /// Index writes, in order, off the main thread.
    nonisolated static let saving = DispatchQueue(label: "fonola.downloads", qos: .utility)

    /// A song has been downloaded, or its file goes: it plays from somewhere else now.
    @ObservationIgnored var songChanged: (String) -> Void = { _ in }

    @ObservationIgnored private var queue: [String] = []
    @ObservationIgnored private var running: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var loaded = false
    /// Ends the wait; the waits since a song last came, and each song's tries.
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var waits = 0
    @ObservationIgnored private var tries: [String: Int] = [:]
    /// The downloaded playlists looked through for new songs, and what's left of that.
    @ObservationIgnored private var refreshed = Set<String>()
    @ObservationIgnored private var refresh = Refresh.notAsked
    @ObservationIgnored private var refreshWaits = 0
    private enum Refresh { case notAsked, running, incomplete, done }

    /// What a download needs from outside the app, which the tests stand in for.
    struct Outside: Sendable {
        var tracks: @Sendable (String) async throws -> [Track] = { try await Downloads.tracks(of: $0) }
        var temporary = URL.temporaryDirectory
        /// How long to wait after a failure that passes: the first time, the second, and from then on.
        var waits: [Duration] = [.seconds(30), .seconds(120), .seconds(600)]
        var song: @Sendable (SongDownload, @escaping @Sendable (Double) -> Void) async throws -> DownloadedSong = {
            try await $0.run(client: ytm, progress: $1)
        }
        var write: @Sendable (DownloadIndex, URL) throws -> Void = { try $0.write(to: $1) }
        var trash: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }

    init(indexURL: URL = URL.applicationSupportDirectory.appending(path: "Echium/downloads.json"),
         outside: Outside = Outside(), connection: Connection = .shared) {
        self.indexURL = indexURL
        self.connection = connection
        self.outside = outside
    }

    /// A downloaded song's file, to play offline. One deleted in Finder is forgotten; one on a drive that's away, or
    /// that macOS doesn't let the app read, isn't, and streams meanwhile.
    func localStream(_ videoID: String) -> ResolvedStream? {
        guard let song = index.songs[videoID], let file = song.file else { return nil }
        guard FileManager.default.isReadableFile(atPath: file.path(percentEncoded: false)) else {
            if DownloadIndex.isGone(file) { index.removeSongs([videoID]) }
            return nil
        }
        return .local(file, duration: song.duration, loudnessDb: song.loudnessDb)
    }
}

// MARK: - Downloading

extension Downloads {
    /// A song on its own: a row of its own.
    func download(_ track: Track) { download([track]) }

    /// Songs on their own, a row each. One that has its row already stays as it is.
    func download(_ tracks: [Track]) {
        var index = self.index
        let here = Set(index.items.filter { $0.kind == .song }.map(\.id))
        let new = tracks.uniqued(by: \.videoID).filter { !here.contains($0.videoID) }
        guard !new.isEmpty else { return }
        let rows = new.map { track in
            DownloadItem(id: track.videoID, kind: .song, title: track.title,
                         subtitle: track.artists.map(\.name).joined(separator: ", "),
                         artworkURL: track.thumbnails.url(atLeast: 120), videoIDs: [track.videoID])
        }
        index.items.insert(contentsOf: rows.reversed(), at: 0)   // the newest first
        enqueue(new, in: index)
    }

    /// An album or a playlist, whole: one row listing `tracks`, the ones not here yet queued.
    func download(_ item: DownloadItem, tracks: [Track]) {
        guard !contains(item: item.id) else { return }
        var item = item, index = self.index
        item.videoIDs = tracks.map(\.videoID).uniqued(by: \.self)
        index.items.insert(item, at: 0)
        enqueue(tracks, in: index)
    }

    /// Takes `index`, with the rows that list `tracks`, and queues those not here yet: one change, however many.
    private func enqueue(_ tracks: [Track], in index: DownloadIndex) {
        var index = index, progress = self.progress
        for track in tracks where index.songs[track.videoID] == nil {
            index.songs[track.videoID] = DownloadedSong(track)
            queue.append(track.videoID)
            progress[track.videoID] = 0
        }
        self.index = index
        self.progress = progress
        pump()
    }

    /// Starts queued songs while fewer than two are downloading.
    private func pump() {
        while !isWaiting, running.count < Self.limit, !queue.isEmpty {
            let id = queue.removeFirst()
            guard let song = index.songs[id], song.file == nil else {
                progress[id] = nil
                continue
            }
            let job = SongDownload(song: song, albumArtist: albumArtist(of: song), folder: DownloadFolder.current,
                                   lyrics: savesLyrics)
            let began = Date.now, download = outside.song
            running[id] = Task {
                do {
                    let done = try await download(job) { share in
                        Task { @MainActor in self.advance(id, to: share) }
                    }
                    let took = Date.now.timeIntervalSince(began)
                    devLog(String(format: "downloaded %@ in %.1fs, ", loggedSong(song.title, id), took)
                           + (done.size ?? 0).formatted(.byteCount(style: .file)))
                    self.finished(done)
                } catch {
                    self.failed(id, error)
                }
            }
        }
    }

    private func advance(_ id: String, to share: Double) {
        guard let old = progress[id] else { return }   // done, failed or removed meanwhile
        progress[id] = max(old, share)
    }

    private func finished(_ song: DownloadedSong) {
        guard !Task.isCancelled else { return trash([song]) }   // removed, and maybe asked for again since
        running[song.videoID] = nil
        progress[song.videoID] = nil
        tries[song.videoID] = nil
        waits = 0
        if index.songs[song.videoID] != nil {
            index.songs[song.videoID] = song
            songChanged(song.videoID)
        } else {
            trash([song])
        }
        goOn()
    }

    private func failed(_ id: String, _ error: any Error) {
        guard !Task.isCancelled else { return }   // removed: whatever downloads under this id now is another try
        running[id] = nil
        defer { goOn() }
        if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
            devLog("download of \(loggedSong(index.songs[id]?.title, id)) failed: \(loggedError(error))")
            if Self.isPassing(error), putBack(id, after: error) { return }
            sayFailed(id, error)
            // It stays listed, and downloads at the next launch.
            if Self.isFinal(error) { index.removeSongs([id]) }
        }
        progress[id] = nil
        tries[id] = nil
    }

    private func sayFailed(_ id: String, _ error: any Error) {
        guard let song = index.songs[id] else { return }
        tell("Couldn’t Download", "“\(song.title)” couldn’t download. \(error.localizedDescription)")
    }

    /// The song goes first once the wait is over; false when it has been tried often enough. A try without a connection
    /// doesn't count: however long that lasts, the song isn't to blame.
    private func putBack(_ id: String, after error: any Error) -> Bool {
        if connection.isOnline { tries[id, default: 0] += 1 }
        guard index.songs[id] != nil, tries[id, default: 0] <= outside.waits.count else { return false }
        queue.insert(id, at: 0)
        progress[id] = 0
        if Self.isOutOfSpace(error), waits == 0 { sayFailed(id, error) }   // only the person can make room
        guard !isWaiting else { return true }
        isWaiting = true
        let wait = outside.waits[min(waits, outside.waits.count - 1)]
        waits += 1
        retry = Task { [weak self] in
            try? await Task.sleep(for: wait)
            if !Task.isCancelled { self?.stopWaiting() }
        }
        return true
    }

    private func stopWaiting() {
        retry?.cancel()
        retry = nil
        if isWaiting { isWaiting = false }
        pump()
    }

    /// Whether a row's songs wait for the connection, or for YouTube, rather than for their turn.
    func isWaiting(_ item: DownloadItem) -> Bool {
        isWaiting && item.videoIDs.contains { progress[$0] != nil } && !item.videoIDs.contains { running[$0] != nil }
    }

    /// Each time the connection is lost and comes back, what failed without it is tried again at once.
    private func watchConnection() {
        Task { [connection, weak self] in
            await observeChanges({ connection.isOnline }, { isOnline in
                if !isOnline { await connection.whenBack { self?.connectionIsBack() }.value }
            })
        }
    }

    private func connectionIsBack() {
        (waits, refreshWaits, tries) = (0, 0, [:])
        stopWaiting()
        if refresh == .incomplete { Task { await refreshPlaylists() } }
    }

    /// After a song: the next one, or with none left, the index is saved without waiting.
    private func goOn() {
        pump()
        if running.isEmpty, queue.isEmpty { save() }
    }

    /// One alert at a time: the first stays until it's closed.
    private func tell(_ title: String, _ message: String) {
        guard problem == nil else { return }
        (problemTitle, problem) = (title, message)
    }
}

// MARK: - Removing

extension Downloads {
    /// A row: its songs go to the Trash, but for those another row holds too.
    func remove(_ item: DownloadItem) {
        var index = self.index
        index.items.removeAll { $0.id == item.id }
        let held = Set(index.items.flatMap(\.videoIDs))
        discard(Set(item.videoIDs).subtracting(held), from: index)
    }

    func remove(videoID: String) { remove(videoIDs: [videoID]) }

    /// A song with a row of its own loses that first, and stays while another row holds it. One without is removed from
    /// every collection.
    func remove(videoIDs: Set<String>) {
        var index = self.index
        let alone = Set(index.items.filter { $0.kind == .song && videoIDs.contains($0.id) }.map(\.id))
        index.items.removeAll { $0.kind == .song && alone.contains($0.id) }
        let held = Set(index.items.flatMap(\.videoIDs))
        discard(videoIDs.subtracting(alone.intersection(held)), from: index)
    }

    func removeAll() {
        for task in running.values { task.cancel() }
        running = [:]
        queue = []
        progress = [:]
        tries = [:]
        stopWaiting()
        let songs = index.songs.values.filter { $0.file != nil }
        trash(songs)
        index = DownloadIndex()
        for song in songs { songChanged(song.videoID) }
    }

    /// Takes `index`, with the rows already out, and the songs out of it: one change, and one pass, however many.
    private func discard(_ ids: Set<String>, from index: DownloadIndex) {
        var index = index, progress = self.progress
        let songs = ids.compactMap { index.songs[$0] }
        for id in ids {
            running.removeValue(forKey: id)?.cancel()
            progress[id] = nil
            tries[id] = nil
        }
        queue.removeAll(where: ids.contains)
        index.removeSongs(ids)
        self.index = index
        self.progress = progress
        for id in ids { songChanged(id) }
        trash(songs)
        if queue.isEmpty { stopWaiting() } else { pump() }
    }

    /// The songs' files are moved to the Trash, off the main thread; never deleted outright. One that can't be (its
    /// drive is away, or its folder locked) stays where it is, and Fonola says where.
    private func trash(_ songs: [DownloadedSong]) {
        guard songs.contains(where: { $0.file != nil }) else { return }
        let trash = outside.trash
        Task.detached(priority: .utility) {
            let left = songs.filter { song in
                guard let file = song.file, !DownloadIndex.isGone(file) else { return false }
                do { try trash(file) } catch { return true }
                return false
            }
            if let first = left.first, let file = first.file { await self.tellLeft(left.count, first.title, file) }
        }
    }

    private func tellLeft(_ count: Int, _ title: String, _ file: URL) {
        devLog("downloads: files that couldn't go to the Trash: \(count)")
        let folder = abbreviatedPath(file.deletingLastPathComponent().path(percentEncoded: false))
        let what = count == 1 ? "“\(title)” isn’t in Downloads any more, but its file couldn’t go to the Trash."
            : "\(count) songs aren’t in Downloads any more, but their files couldn’t go to the Trash."
        tell("Couldn’t Move to the Trash", what + (count == 1 ? " It’s still in \(folder)."
                                                   : " One of them, “\(title)”, is still in \(folder)."))
    }
}

// MARK: - Launch

extension Downloads {
    /// Reads the index, forgetting files deleted in Finder, and carries on with whatever was still
    /// downloading when Fonola quit. Once, at launch.
    func load() async {
        guard !loaded else { return }
        loaded = true
        Task(priority: .utility) { [launch, folder = outside.temporary] in
            await TemporaryLeftovers.remove(from: folder, olderThan: launch)
        }
        index = await Self.readIndex(from: indexURL)
        let pending = index.items.flatMap(\.videoIDs).filter { index.songs[$0]?.file == nil }.uniqued(by: \.self)
        queue += pending
        for id in pending { progress[id] = 0 }
        watchConnection()
        pump()
    }

    @concurrent nonisolated private static func readIndex(from indexURL: URL) async -> DownloadIndex {
        var index = DownloadIndex.read(from: indexURL)
        index.dropMissingFiles()
        return index
    }

    /// Settings › Playback › Downloads › Keep downloaded playlists up to date: songs added to a downloaded
    /// playlist since download too. Once, at launch, after signing in (for private playlists); those that couldn't be
    /// asked for are asked for again later, and when the connection is back.
    func refreshPlaylists() async {
        guard refresh == .notAsked || refresh == .incomplete,
              UserDefaults.standard.object(forKey: "keepPlaylistsDownloaded") as? Bool ?? true else { return }
        refresh = .running
        var isComplete = true, asksAgain = false
        for item in index.items where item.kind == .playlist && !refreshed.contains(item.id) {
            do {
                add(try await outside.tracks(item.id), to: item.id)
                refreshed.insert(item.id)
            } catch where !Self.isFinal(error) {
                isComplete = false
                asksAgain = asksAgain || Self.isPassing(error)
            } catch {}   // deleted on YouTube Music: its songs stay here
        }
        refresh = isComplete ? .done : .incomplete
        guard asksAgain, refreshWaits < outside.waits.count else { return }
        let wait = outside.waits[refreshWaits]
        refreshWaits += 1
        Task { [weak self] in
            try? await Task.sleep(for: wait)
            await self?.refreshPlaylists()
        }
    }

    /// The songs of `tracks` that a downloaded playlist doesn't have yet.
    private func add(_ tracks: [Track], to id: String) {
        var index = self.index
        guard let at = index.items.firstIndex(where: { $0.id == id }) else { return }   // removed meanwhile
        let had = Set(index.items[at].videoIDs)
        let added = tracks.filter { !had.contains($0.videoID) }
        guard !added.isEmpty else { return }
        index.items[at].videoIDs = (index.items[at].videoIDs + added.map(\.videoID)).uniqued(by: \.self)
        enqueue(added, in: index)
        devLog("downloads: \(added.count) new in \(id)")   // its ID, not its name
    }

    /// An album's or a playlist's songs, every page, as its page loads them.
    static func tracks(of browseID: String) async throws -> [Track] {
        let first = try await ytm.collection(browseID)
        var tracks = first.tracks, token = first.continuation
        for _ in 0..<50 {
            guard let next = token else { break }
            let more = try await ytm.collection(continuation: next)
            tracks += more.tracks
            token = more.continuation
        }
        return tracks
    }
}

// MARK: - Settings › Playback › Downloads

extension Downloads {
    private var savesLyrics: Bool { UserDefaults.standard.object(forKey: "downloadLyrics") as? Bool ?? true }

    /// An album's songs are filed under the album's artist, so they stay together.
    private func albumArtist(of song: DownloadedSong) -> String {
        let album = index.items.first { $0.kind == .album && $0.videoIDs.contains(song.videoID) }
        return album.map(\.subtitle).flatMap { $0.isEmpty ? nil : $0 } ?? song.artist
    }
}

// MARK: - Saving

extension Downloads {
    /// Songs come one after another and the index is written whole: at most one write waits, for the changes that come
    /// in the meantime too.
    private func saveSoon() {
        guard saveWaiting == nil else { return }
        saveWaiting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.save() }
        }
    }

    private func save() {
        saveWaiting?.cancel()
        (saveWaiting, saveFailed) = (nil, false)
        let index = self.index, url = indexURL, write = outside.write
        Self.saving.async { [weak self] in
            do { try write(index, url) } catch {
                Task { @MainActor in
                    devLog("downloads: couldn't save the index: \(loggedError(error))")
                    self?.saveFailed = true   // the next change writes it, or quitting
                }
            }
        }
    }

    /// At quit: what isn't written yet is, before this returns.
    func saveNow() {
        if saveWaiting != nil || saveFailed { save() }
        Self.saving.sync {}
    }
}

// Songs saved by Fonola 0.0.11 or older.
extension Downloads {
    /// Asks who songs saved with a wrong artist are by: once, a request for each row that has some. Their files keep
    /// the names they have. Only the names found are set on the main thread.
    func repairArtists() async {
        let rows = await Self.wrongArtists(in: index)
        guard !rows.isEmpty else { return }
        devLog("downloads: wrong artists, rows to repair: \(rows.count)")
        var repaired = 0, failed = 0
        for row in rows where row.songs.contains(where: { index.songs[$0]?.hasWrongArtist == true }) {
            guard let artists = await Self.artists(of: row.songs, in: row.item) else {
                failed += 1
                continue
            }
            if !artists.isEmpty { index.setArtists(artists) }
            repaired += artists.count
        }
        devLog("downloads: wrong artists, songs repaired: \(repaired), rows failed: \(failed)")
    }

    @concurrent nonisolated private static func wrongArtists(
        in index: DownloadIndex
    ) async -> [(item: DownloadItem, songs: Set<String>)] {
        index.wrongArtists
    }

    /// Who `songs` of a row are by; nil when YouTube Music can't be asked.
    @concurrent nonisolated private static func artists(of songs: Set<String>,
                                                        in item: DownloadItem) async -> [String: [BrowseLink]]? {
        let tracks = item.kind == .song ? try? await ytm.radio(videoID: item.id).tracks   // the song itself first
            : try? await tracks(of: item.id)
        return tracks.map { tracks in
            Dictionary(tracks.filter { songs.contains($0.videoID) && !$0.artists.isEmpty }
                .map { ($0.videoID, $0.artists) }, uniquingKeysWith: { first, _ in first })
        }
    }
}
