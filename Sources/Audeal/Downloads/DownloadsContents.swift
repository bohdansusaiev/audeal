import Foundation
import YTMKit

/// What's here, and how far the rest is.
extension Downloads {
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
        let ids = active.flatMap(\.videoIDs).uniqued(by: \.self)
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
}
