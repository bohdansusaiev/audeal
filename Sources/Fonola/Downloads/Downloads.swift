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

    /// For `.alert(isPresented:)`: dismissing the alert clears the problem.
    var showsProblem: Bool {
        get { problem != nil }
        set { if !newValue { problem = nil } }
    }

    private static let limit = 2
    private let indexURL: URL
    private let outside: Outside
    private let launch = Date.now
    /// The one write of the index that waits; it takes the index as it is by then.
    @ObservationIgnored private var saveWaiting: Task<Void, Never>?
    @ObservationIgnored private var saveFailed = false
    /// Index writes, in order, off the main thread.
    nonisolated static let saving = DispatchQueue(label: "fonola.downloads", qos: .utility)

    @ObservationIgnored private var queue: [String] = []
    @ObservationIgnored private var running: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var refreshed = false

    /// What a download needs from outside the app, which the tests stand in for.
    struct Outside: Sendable {
        typealias Progress = @Sendable (Double) -> Void
        var temporary = URL.temporaryDirectory
        var song: @Sendable (SongDownload, @escaping Progress) async throws -> DownloadedSong = {
            try await $0.run(client: ytm, progress: $1)
        }
        var write: @Sendable (DownloadIndex, URL) throws -> Void = { try $0.write(to: $1) }
        var trash: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    }

    init(indexURL: URL = URL.applicationSupportDirectory.appending(path: "Echium/downloads.json"),
         outside: Outside = Outside()) {
        self.indexURL = indexURL
        self.outside = outside
    }

    // MARK: - What's here

    /// Downloaded or on its way.
    func contains(_ videoID: String) -> Bool { index.songs[videoID] != nil }

    /// On disk and ready to play offline.
    func isDownloaded(_ videoID: String) -> Bool { index.songs[videoID]?.file != nil }

    func contains(item id: String) -> Bool { index.items.contains { $0.id == id } }

    /// Bytes on disk.
    func size(of item: DownloadItem) -> Int64 {
        item.videoIDs.reduce(0) { $0 + (index.songs[$1]?.size ?? 0) }
    }

    /// The share downloaded, while any of the item's songs are queued or downloading; nil otherwise.
    func progress(of item: DownloadItem) -> Double? {
        guard item.videoIDs.contains(where: { progress[$0] != nil }) else { return nil }
        let shares = item.videoIDs.map { progress[$0] ?? (index.songs[$0]?.file == nil ? 0 : 1) }
        return shares.reduce(0, +) / Double(shares.count)
    }

    /// Items that currently have at least one song queued or downloading.
    var activeItems: [DownloadItem] {
        index.items.filter { progress(of: $0) != nil }
    }

    /// Overall share (0...1) across all currently active downloads; nil when idle.
    var overallProgress: Double? {
        let active = activeItems
        guard !active.isEmpty else { return nil }
        let ids = Self.unique(active.flatMap(\.videoIDs))
        guard !ids.isEmpty else { return nil }
        let sum = ids.reduce(0.0) { total, id in
            total + (progress[id] ?? (index.songs[id]?.file == nil ? 0 : 1))
        }
        return sum / Double(ids.count)
    }

    /// The item's songs, in order, to play.
    func queueItems(_ item: DownloadItem) -> [QueueItem] {
        item.videoIDs.compactMap { index.songs[$0] }.map { song in
            QueueItem(videoID: song.videoID, title: song.title, artist: song.artist,
                      albumID: item.kind == .album ? item.id : nil, artworkURL: song.artworkURL,
                      duration: song.duration)
        }
    }

    func files(_ item: DownloadItem) -> [URL] { item.videoIDs.compactMap { index.songs[$0]?.file } }

    /// A downloaded song's file, to play offline. One deleted in Finder is forgotten; one on a drive that's away, or that
    /// macOS doesn't let the app read, isn't, and streams meanwhile.
    func localStream(_ videoID: String) -> ResolvedStream? {
        guard let song = index.songs[videoID], let file = song.file else { return nil }
        guard FileManager.default.isReadableFile(atPath: file.path(percentEncoded: false)) else {
            if DownloadIndex.isGone(file) { index.removeSongs([videoID]) }
            return nil
        }
        return .local(file, duration: song.duration, loudnessDb: song.loudnessDb)
    }

    // MARK: - Downloading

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
        item.videoIDs = Self.unique(tracks.map(\.videoID))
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
        while running.count < Self.limit, !queue.isEmpty {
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
        running[song.videoID] = nil
        progress[song.videoID] = nil
        if index.songs[song.videoID] != nil {
            index.songs[song.videoID] = song
        } else {
            trash([song])   // removed while it downloaded
        }
        goOn()
    }

    private func failed(_ id: String, _ error: any Error) {
        running[id] = nil
        progress[id] = nil
        defer { goOn() }
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
        devLog("download of \(loggedSong(index.songs[id]?.title, id)) failed: \(error)")
        if let song = index.songs[id] {
            tell("Couldn't Download", "“\(song.title)” couldn't download. \(error.localizedDescription)")
        }
        // Mostly it passes (offline, a server error, a full disk): it stays listed, and downloads at the next launch.
        if Self.isFinal(error) { index.removeSongs([id]) }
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

    /// Whether YouTube won't ever give the song, so there's no use in asking again.
    nonisolated static func isFinal(_ error: any Error) -> Bool {
        switch error {
        case DownloadError.streamOnly, YTMError.unplayable, YTMError.ageRestricted, YTMError.premiumOnly,
             YTMError.gone: true
        default: false
        }
    }

    // MARK: - Removing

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
        trash(Array(index.songs.values))
        index = DownloadIndex()
    }

    /// Takes `index`, with the rows already out, and the songs out of it: one change, and one pass, however many.
    private func discard(_ ids: Set<String>, from index: DownloadIndex) {
        var index = index, progress = self.progress
        let songs = ids.compactMap { index.songs[$0] }
        for id in ids {
            running.removeValue(forKey: id)?.cancel()
            progress[id] = nil
        }
        queue.removeAll(where: ids.contains)
        index.removeSongs(ids)
        self.index = index
        self.progress = progress
        trash(songs)
        pump()
    }

    /// The songs' files are moved to the Trash, off the main thread; never deleted outright. One that can't be (its drive
    /// is away, or its folder locked) stays where it is, and Fonola says where.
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
        let what = count == 1 ? "“\(title)” isn't in Downloads any more, but its file couldn't go to the Trash."
            : "\(count) songs aren't in Downloads any more, but their files couldn't go to the Trash."
        tell("Couldn't Move to the Trash", what + (count == 1 ? " It's still in \(folder)."
                                                   : " One of them, “\(title)”, is still in \(folder)."))
    }

    // MARK: - Launch

    /// Reads the index, forgetting files deleted in Finder, and carries on with whatever was still
    /// downloading when Fonola quit. Once, at launch.
    func load() async {
        guard !loaded else { return }
        loaded = true
        Task(priority: .utility) { [launch, folder = outside.temporary] in
            await TemporaryLeftovers.remove(from: folder, olderThan: launch)
        }
        index = await Self.readIndex(from: indexURL)
        let pending = Self.unique(index.items.flatMap(\.videoIDs).filter { index.songs[$0]?.file == nil })
        queue += pending
        for id in pending { progress[id] = 0 }
        pump()
    }

    @concurrent nonisolated private static func readIndex(from indexURL: URL) async -> DownloadIndex {
        var index = DownloadIndex.read(from: indexURL)
        index.dropMissingFiles()
        return index
    }

    /// Settings › Playback › Downloads › Keep downloaded playlists up to date: songs added to a downloaded
    /// playlist since download too. Once, at launch, after signing in (for private playlists).
    func refreshPlaylists() async {
        guard !refreshed, UserDefaults.standard.object(forKey: "keepPlaylistsDownloaded") as? Bool ?? true else {
            return
        }
        refreshed = true
        for item in index.items where item.kind == .playlist {
            guard let tracks = try? await Self.tracks(of: item.id),
                  let at = index.items.firstIndex(where: { $0.id == item.id }) else { continue }
            var index = self.index
            let had = Set(index.items[at].videoIDs)
            let added = tracks.filter { !had.contains($0.videoID) }
            guard !added.isEmpty else { continue }
            index.items[at].videoIDs = Self.unique(index.items[at].videoIDs + added.map(\.videoID))
            enqueue(added, in: index)
            devLog("downloads: \(added.count) new in \(item.id)")   // its ID, not its name
        }
    }

    /// An album's or a playlist's songs, every page, as its page loads them.
    private static func tracks(of browseID: String) async throws -> [Track] {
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

    // MARK: - Settings › Playback › Downloads

    private var savesLyrics: Bool { UserDefaults.standard.object(forKey: "downloadLyrics") as? Bool ?? true }

    /// An album's songs are filed under the album's artist, so they stay together.
    private func albumArtist(of song: DownloadedSong) -> String {
        let album = index.items.first { $0.kind == .album && $0.videoIDs.contains(song.videoID) }
        return album.map(\.subtitle).flatMap { $0.isEmpty ? nil : $0 } ?? song.artist
    }

    // MARK: - Saving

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
                    devLog("downloads: couldn't save the index: \(error.localizedDescription)")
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

    private static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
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
