import SwiftUI
import YTMKit

/// A playlist page's songs, in order. On the account's own playlist they're shaped here: moved and taken out,
/// each change shown at once and sent to YouTube Music, and taken back with Edit ▸ Undo (⌘Z) or, for a removal,
/// the banner's Undo. A change YouTube Music refuses goes back, and the page loads again.
@MainActor @Observable
final class PlaylistSongs {
    var tracks: [Track] = [] {
        didSet { rebuildDisplayed() }
    }
    /// The page's name for it; the sidebar's, renamed there or here, goes first.
    private var pageTitle = ""
    /// Its description, as changed here before YouTube Music has it.
    private(set) var about = ""
    /// Who sees it.
    private(set) var privacy: PlaylistPrivacy?
    /// YouTube Music's orders for the playlist, from its Sort menu.
    private(set) var sorts: [PlaylistSort] = []
    private var chosenSort: PlaylistSort?
    private(set) var isSorting = false
    private var sortReload: Int?
    /// Most liked: by likes on YouTube, here only. YouTube Music has no such order.
    private(set) var sortsByLikes = false
    /// Every count is in, as far as YouTube gives them. Only then do the songs go by them, all at once, so that no row
    /// moves while it's being read.
    private var likesSettled = false
    /// While they're being counted: how many songs have theirs, of how many.
    private(set) var likesProgress: (counted: Int, total: Int)?
    /// Some couldn't be asked for (no connection, say): they're asked for again on the next visit.
    private(set) var likesFailed = false
    /// Read when Most liked is picked, saved after each count.
    private(set) var likeCache = LikeCountCache()
    @ObservationIgnored private let likeCacheURL: URL
    /// The songs in the order shown. Kept, so the page doesn't sort them each time it draws.
    private(set) var displayedTracks: [Track] = []

    /// `page` and `tracks`: as they were last time, there from the first moment, laid out as they'll stay.
    init(page: CollectionPage? = nil, browseID: String = "", tracks: [Track] = [],
         likeCacheURL: URL = .applicationSupportDirectory.appending(path: "Echium/like-counts.json")) {
        self.likeCacheURL = likeCacheURL
        self.tracks = tracks
        displayedTracks = tracks
        if let page { describe(page, browseID: browseID) }
    }

    /// What the page says of itself, before its songs are all here.
    private func describe(_ page: CollectionPage, browseID: String) {
        sorts = page.sorts
        chosenSort = page.sorts.first(where: \.isSelected)
        pageTitle = page.title
        about = page.description ?? ""
        privacy = page.privacy
        card = page.isEditable ? PlaylistCard(browseID: browseID, title: page.title, subtitle: "",
                                              thumbnails: page.thumbnails, isEditable: true) : nil
    }

    /// Under Most liked, the highest count first; songs without one go last, in the page's order. Otherwise the page's
    /// own order.
    private func rebuildDisplayed() {
        guard sortsByLikes, likesSettled else { return displayedTracks = tracks }
        displayedTracks = tracks.enumerated()
            .map { (index: $0.offset, count: likeCache.entries[$0.element.videoID]?.count ?? -1) }
            .sorted { ($0.count, -$0.index) > ($1.count, -$1.index) }
            .map { tracks[$0.index] }
    }

    /// The songs to count, each once; none unless Most liked is picked.
    var likeLookupIDs: [String] {
        sortsByLikes && canShape ? tracks.map(\.videoID).uniqued(by: \.self) : []
    }

    /// The account's own playlist, every song with its entry id: its songs can be shaped. Nil on any other page.
    private(set) var playlist: PlaylistCard?
    /// The account's own playlist, even while its songs load: songs can be added to it.
    private(set) var card: PlaylistCard?
    /// Goes up when a change is refused: the page loads again, to show what YouTube Music has.
    private(set) var reloads = 0
    /// The page's songs were asked for after this: on opening it, or as it last loaded again.
    @ObservationIgnored private(set) var asked = ContinuousClock.now
    @ObservationIgnored private weak var account: Account?
    /// The changes on their way to YouTube Music, whichever page of the playlist they were made on.
    @ObservationIgnored private var edits: PlaylistEdits?

    var canShape: Bool { playlist != nil }

    /// The playlist on YouTube Music, to copy or share.
    var link: URL? { playlist?.link }

    var title: String {
        account?.playlists.first { $0.browseID == card?.browseID }?.title ?? pageTitle
    }

    /// Rows move only in Manual ordering: in any other, YouTube Music puts them in its order.
    var canMove: Bool { isManual && !sortsByLikes }
    /// In Manual ordering on YouTube Music. Under Most liked it can be too: there Undo still puts songs back in it.
    private var isManual: Bool { canShape && !isSorting && chosenSort?.isManual != false }

    /// How the playlist is ordered. Set, it's saved on YouTube Music, as its Sort menu does, and the songs load
    /// again in that order.
    var sort: PlaylistSort? {
        get { chosenSort }
        set {
            guard !isSorting, let playlist, let edits else { return }
            sortsByLikes = false
            rebuildDisplayed()
            guard let newValue, newValue != chosenSort else { return }
            isSorting = true
            let sorting = edits.send("sort \(playlist.browseID)", from: self) {
                try await edits.client.sortPlaylist(newValue)
                devLog("sorted \(playlist.browseID): \(newValue.title)")
            }
            Task {
                guard await sorting.value else { return isSorting = false }
                sortReload = reloads + 1
                reloads += 1
            }
        }
    }

    /// A sort is ready only after the refreshed rows have landed.
    func finishedLoading(revision: Int) {
        guard let sortReload, revision >= sortReload, edits?.isBusy != true else { return }
        self.sortReload = nil
        isSorting = false
    }

    /// The page as loaded so far. The account's own playlist can be shaped once all of it is here (`complete`):
    /// Move to Bottom goes past songs not loaded yet.
    func show(_ tracks: [Track], of page: CollectionPage, browseID: String, account: Account, complete: Bool) {
        describe(page, browseID: browseID)
        self.account = account
        edits = card == nil ? nil : account.saver.edits(of: browseID)
        let entries = tracks.compactMap(\.setVideoID), canShape = complete && entries.count == tracks.count
        guard edits?.show(self, entries: canShape ? entries : nil) != false else { return }
        if self.tracks != tracks { self.tracks = tracks }   // the same again draws nothing
        playlist = canShape ? card : nil
    }

    func loadAgain() {
        asked = .now
        reloads += 1
    }

    /// Offers to take a change back, on the playlist's page as it is then: this one may be closed by that time.
    private func offerUndo(named name: String? = nil, _ undo: @escaping @MainActor (PlaylistSongs) -> Void) {
        account?.saver.registerUndo(named: name) { [self] in
            if let shown = edits?.shown, shown.canShape { undo(shown) } else { undo(self) }
        }
    }

    /// The songs' entries as they are now: Undo, or a menu opened a while ago, can know them by older ids.
    private func entries(of songs: [Track]) -> Set<String> {
        Set(songs.compactMap(\.setVideoID).map { edits?.current($0) ?? $0 })
    }

    /// Edit Details' Save: whatever changed goes to YouTube Music, the name through the account, so the sidebar
    /// keeps up.
    func save(title: String, about: String, privacy: PlaylistPrivacy?) {
        rename(to: title)
        let newAbout = about != self.about ? about : nil, newPrivacy = privacy != self.privacy ? privacy : nil
        guard newAbout != nil || newPrivacy != nil else { return }
        if let newAbout { self.about = newAbout }
        if let newPrivacy { self.privacy = newPrivacy }
        edit(description: newAbout, privacy: newPrivacy)
    }

    private func rename(to title: String) {
        guard let playlist, let account, title != self.title else { return }
        let before = pageTitle
        pageTitle = title
        Task {
            if await !account.renamePlaylist(playlist.browseID, to: title) { pageTitle = before }
        }
    }

    /// Sends the change; then the page loads again, its header as YouTube Music has it.
    private func edit(description: String? = nil, privacy: PlaylistPrivacy? = nil) {
        guard let playlist else { return }
        Task {
            do {
                try await ytm.editPlaylist(playlist.browseID, description: description, privacy: privacy)
                devLog("edited \(playlist.browseID)")
            } catch {
                account?.fail("edit \(playlist.browseID)", error)
            }
            reloads += 1
        }
    }

    // MARK: Moving

    /// Moves the songs (rows of this playlist, in any order) to just before `successor`, or to the end, in the
    /// playlist's order.
    func move(_ songs: [Track], before successor: Track?, named name: String = String(localized: "Move")) {
        guard canMove else { return }
        let moving = entries(of: songs), next = successor.flatMap { entries(of: [$0]).first }
        guard next.map(moving.contains) != true else { return }
        var order = tracks.filter { !moving.contains($0.setVideoID ?? "") }
        let at = next.flatMap { next in order.firstIndex { $0.setVideoID == next } } ?? order.endIndex
        order.insert(contentsOf: tracks.filter { moving.contains($0.setVideoID ?? "") }, at: at)
        reorder(to: order, named: name)
    }

    /// Shows `order` (the same songs) and sends the moves that make it; Undo goes back the same way. Only the entries'
    /// ids are kept for that, not a copy of the list.
    private func reorder(to order: [Track], named name: String) {
        guard isManual, let playlist, let edits, order != tracks else { return }
        let before = tracks.compactMap(\.setVideoID)
        tracks = order
        offerUndo(named: name) { own in
            own.reorder(to: own.tracks.arranged(as: edits.current(before)), named: name)
        }
        edits.send("move in \(playlist.browseID)", from: self) { [self] in
            try await edits.arrange(playlist.browseID, as: tracks.compactMap(\.setVideoID))
        }
    }

    // MARK: Taking out

    /// Takes the songs out, those entries alone; the banner offers Undo, which puts them back where they were.
    func remove(_ songs: [Track]) {
        guard let playlist, let edits else { return }
        let going = entries(of: songs)
        let gone = tracks.filter { going.contains($0.setVideoID ?? "") }.uniqued(by: \.setVideoID)
        guard !gone.isEmpty else { return }
        let before = tracks.compactMap(\.setVideoID)
        tracks.removeAll { going.contains($0.setVideoID ?? "") }
        account?.saver.took(gone.map(QueueItem.init), outOf: playlist)
        offerUndo(named: String(localized: "Remove from Playlist")) { $0.putBack(gone, into: before) }
        edits.send("remove from \(playlist.browseID)", from: self) {
            // Put back just before, a song has its new entry only now.
            let leaving = gone.withEntries(edits.entry)
            try await edits.client.removePlaylistEntries(playlist.browseID, leaving)
            edits.removed(Set(leaving.compactMap(\.setVideoID)))
            devLog("removed \(gone.count) from \(playlist.browseID)")
        }
    }

    /// Songs put in from the page (dragged, or a suggestion's +): they show at once, just before `next` (nil: at
    /// the end), and YouTube Music catches up behind: in at its end, then moved there. Songs it already has stay
    /// out, as YouTube Music skips them. ⌘Z takes them out again.
    func add(_ songs: [Track], before next: Track?) {
        guard let playlist, let edits else { return }
        let here = Set(tracks.map(\.videoID))
        let coming = songs.uniqued(by: \.videoID).filter { !here.contains($0.videoID) }.map { song in
            var song = song
            song.setVideoID = nil   // until YouTube Music names the entry
            return song
        }
        guard !coming.isEmpty else { return }
        let wasManual = canMove
        let at = next.flatMap { next in tracks.firstIndex { $0.setVideoID == next.setVideoID } } ?? tracks.count
        tracks.insert(contentsOf: coming, at: at)
        account?.saver.put(coming.map(QueueItem.init), backInto: playlist)
        edits.send("put songs into \(playlist.browseID)", from: self) { [self] in
            let ids = coming.map(\.videoID)
            let entries = try await edits.client.addPlaylistEntries(playlist.browseID, videoIDs: ids)
            guard entries.count == ids.count else { throw PlaylistEdits.Unnamed() }
            edits.added(entries)
            let named = Dictionary(zip(ids, entries)) { first, _ in first }
            tracks = tracks.map { song in
                guard song.setVideoID == nil, let entry = named[song.videoID] else { return song }
                var song = song
                song.setVideoID = entry
                return song
            }
            // YouTube Music has them at its end; here they're wherever they were let go (or moved since).
            if wasManual, canMove {
                try await edits.arrange(playlist.browseID, as: tracks.compactMap(\.setVideoID))
            } else {
                edits.reloadWhenDone()
            }
            devLog("put \(entries.count) songs into \(playlist.browseID)")
            offerUndo { own in
                let added = Set(edits.current(entries))
                own.remove(own.tracks.filter { added.contains($0.setVideoID ?? "") })
            }
        }
    }

    /// Undo of a removal: the songs show at once where they were in `order`. YouTube Music gets them at its end, then
    /// there. If it doesn't say what their new entries are, or has an order of its own, the page loads again.
    private func putBack(_ songs: [Track], into order: [String]) {
        guard let playlist, let edits else { return }
        // Not what's here: a removal that was refused.
        let here = Set(tracks.compactMap(\.setVideoID))
        let coming = songs.withEntries(edits.current).filter { !here.contains($0.setVideoID ?? "") }
            .withEntries(edits.placeholder)
        guard !coming.isEmpty else { return }
        let wasManual = isManual
        tracks = (tracks + coming).arranged(as: edits.current(order))
        account?.saver.put(coming.map(QueueItem.init), backInto: playlist)
        offerUndo { $0.remove(coming) }
        edits.send("put back in \(playlist.browseID)", from: self) { [self] in
            let entries = try await edits.client.addPlaylistEntries(playlist.browseID, videoIDs: coming.map(\.videoID))
            guard entries.count == coming.count else { throw PlaylistEdits.Unnamed() }
            edits.added(entries)
            for (id, entry) in zip(coming.compactMap(\.setVideoID), entries) { edits.name(id, entry) }
            tracks = tracks.withEntries(edits.entry)
            guard wasManual else { return edits.reloadWhenDone() }
            try await edits.arrange(playlist.browseID, as: tracks.compactMap(\.setVideoID))
        }
    }
}

extension PlaylistSongs {
    /// One place up: just before the song above the first of them.
    func moveUp(_ songs: [Track]) {
        guard let first = firstIndex(of: songs), first > 0 else { return }
        move(songs, before: tracks[first - 1], named: String(localized: "Move Up"))
    }

    /// One place down: just after the song below the last of them.
    func moveDown(_ songs: [Track]) {
        guard let last = lastIndex(of: songs), last + 1 < tracks.count else { return }
        move(songs, before: last + 2 < tracks.count ? tracks[last + 2] : nil, named: String(localized: "Move Down"))
    }

    func moveToTop(_ songs: [Track]) {
        let moving = entries(of: songs)
        move(songs, before: tracks.first { !moving.contains($0.setVideoID ?? "") },
             named: String(localized: "Move to Top"))
    }

    func moveToBottom(_ songs: [Track]) { move(songs, before: nil, named: String(localized: "Move to Bottom")) }

    func canMoveUp(_ songs: [Track]) -> Bool { canMove && (firstIndex(of: songs) ?? 0) > 0 }

    func canMoveDown(_ songs: [Track]) -> Bool {
        canMove && (lastIndex(of: songs).map { $0 + 1 < tracks.count } ?? false)
    }

    private func firstIndex(of songs: [Track]) -> Int? {
        let ids = entries(of: songs)
        return tracks.firstIndex { ids.contains($0.setVideoID ?? "") }
    }

    private func lastIndex(of songs: [Track]) -> Int? {
        let ids = entries(of: songs)
        return tracks.lastIndex { ids.contains($0.setVideoID ?? "") }
    }

    enum SortChoice: Hashable {
        case server(PlaylistSort?)
        case mostLiked
    }

    var sortChoice: SortChoice {
        get { sortsByLikes ? .mostLiked : .server(sort) }
        set {
            switch newValue {
            case .server(let value):
                sort = value
                rebuildDisplayed()
            case .mostLiked:
                sortsByLikes = true
                likeCache = .read(from: likeCacheURL)
                likesSettled = likeLookupIDs.allSatisfy { likeCache.entries[$0] != nil }
                rebuildDisplayed()
            }
        }
    }

    private static let anonymousLikesClient = YTMClient()
    /// Like lookups in flight at once, however long the playlist.
    private static let likeLookupWindow = 4

    /// Beside the playlist's length: how far the counting is, or that some didn't come.
    var likesStatus: String? {
        guard sortsByLikes else { return nil }
        if let likesProgress {
            return String(localized: "Counting likes, \(likesProgress.counted) of \(likesProgress.total)")
        }
        return likesFailed ? String(localized: "Some likes couldn’t be counted") : nil
    }

    /// Asks for the counts the songs don't have yet, then puts the songs in order, once. Ones that fail are tried once
    /// more at the end. Leaving the page, or another sort, stops it, and what came is kept.
    func loadLikes(_ lookUp: @escaping @Sendable (String) async throws -> YTMClient.LikeLookup = {
        try await anonymousLikesClient.videoLikeLookup($0)
    }) async {
        let ids = likeLookupIDs
        var missing = ids.filter { likeCache.entries[$0] == nil }
        likesFailed = false
        likesProgress = missing.isEmpty ? nil : (ids.count - missing.count, ids.count)
        if !missing.isEmpty {
            // Saved once, however it ends: each one writing the whole file would take a long playlist far longer.
            defer { try? likeCache.write(to: likeCacheURL) }
            for _ in 0..<2 where !missing.isEmpty && !Task.isCancelled {
                await lookUpLikes(missing, lookUp) { id, lookup in
                    switch lookup {
                    case .count(let count): likeCache.entries[id] = .init(count: count, fetchedAt: .now)
                    case .unavailable: likeCache.entries[id] = .init(count: nil, fetchedAt: .now)
                    case .failed: return
                    }
                    likesProgress?.counted += 1
                }
                missing = missing.filter { likeCache.entries[$0] == nil }
            }
        }
        guard !Task.isCancelled else { return }   // the next one, or none, is in charge now
        likesFailed = !missing.isEmpty
        likesProgress = nil
        likesSettled = true
        rebuildDisplayed()
    }

    /// Looks up `ids` through the sliding window: up to `likeLookupWindow` requests in flight, the next id
    /// starting as each lands, whatever the result was. Cancellation stops new lookups and cancels the ones in
    /// flight, then drains them — the group always ends with every child finished. Breaking out of the iteration
    /// instead left children completing against a group being torn down, a use-after-free in the runtime's task
    /// completion (`__cxa_pure_virtual` in `AsyncTask::completeFuture`), which is what crashed the app under
    /// Most liked when the page's task was cancelled mid-load.
    private func lookUpLikes(_ ids: [String],
                             _ lookUp: @escaping @Sendable (String) async throws -> YTMClient.LikeLookup,
                             onResult: (String, YTMClient.LikeLookup) -> Void) async {
        var pending = ids
        await withTaskGroup(of: (String, YTMClient.LikeLookup).self) { group in
            var inFlight = 0
            var stopping = false
            func launch() {
                guard let id = pending.first else { return }
                pending.removeFirst()
                inFlight += 1
                group.addTask {
                    // A cancelled task's request is a failure too. The result is assigned in the do/catch and the
                    // tuple returned once: returning a tuple from both the `do` and the `catch` of a child that
                    // awaits an actor is miscompiled under -O (Swift 6.4.2), and the release app aborted in
                    // `AsyncTask::completeFuture` (`__cxa_pure_virtual`) as the lookups landed.
                    let lookup: YTMClient.LikeLookup
                    do { lookup = try await lookUp(id) } catch { lookup = .failed }
                    return (id, lookup)
                }
            }
            while inFlight < Self.likeLookupWindow, !pending.isEmpty { launch() }
            for await (id, lookup) in group {
                inFlight -= 1
                if stopping { continue }   // a cancelled lookup: drain it without touching the page
                onResult(id, lookup)
                if Task.isCancelled {
                    // Stop asking, cancel what's in flight, and let the group drain to empty.
                    stopping = true
                    group.cancelAll()
                    continue
                }
                // The landing frees a slot for the next id.
                launch()
            }
        }
    }
}
