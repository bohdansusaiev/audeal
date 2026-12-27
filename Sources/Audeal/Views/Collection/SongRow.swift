import YTMKit

/// A song table's row. A playlist's row is its entry, which stays with the song as it moves; any other list's is
/// its place and the song, as a list can hold a song twice. A row chosen stays chosen as more of the list loads
/// below it.
struct SongRow: Identifiable {
    struct Place: Hashable {
        let key: String
    }

    let index: Int
    let track: Track
    let id: Place

    init(index: Int, track: Track) {
        self.index = index
        self.track = track
        id = Place(key: track.setVideoID ?? "\(index) \(track.videoID)")
    }
}

/// A song table's rows, kept until its songs or dates change: a click or the keyboard coming and going draws the table
/// again, and making thousands of rows anew each time showed. Not observed: only the table's own drawing asks.
@MainActor
final class SongRows {
    private(set) var rows: [SongRow] = []
    /// What's on each line down the table: a row, or nil for a date.
    private(set) var lines: [SongRow?] = []
    /// Whether there's an Album column.
    private(set) var showsAlbums = false
    private var tracks: [Track] = []
    private var headings: [String: String] = [:]

    @discardableResult
    func showing(_ tracks: [Track], headings: [String: String]) -> SongRows {
        let isSame = tracks == self.tracks   // at once for the same array, as it is for a click
        guard !isSame || headings != self.headings else { return self }
        if !isSame {
            rows = tracks.enumerated().map { SongRow(index: $0.offset, track: $0.element) }
            showsAlbums = SongTable.showsAlbums(tracks)
        }
        lines = headings.isEmpty ? rows : rows.flatMap { headings[$0.track.videoID] == nil ? [$0] : [nil, $0] }
        (self.tracks, self.headings) = (tracks, headings)
        return self
    }
}
