import SwiftUI
import YTMKit

/// A song in an artist's Top songs: cover, title over its album, how often it was played, length. Where there's no
/// room for all of it, the plays go first, and a long title is cut short.
struct ArtistSongRow: View {
    let track: Track
    @Environment(Player.self) private var player

    var body: some View {
        let isCurrent = player.current?.videoID == track.videoID
        HStack(spacing: RowSize.spacing) {
            RowCover(url: track.thumbnails.url(atLeast: 80), isCurrent: isCurrent)
            ViewThatFits(in: .horizontal) {
                if let plays = track.plays {
                    HStack(spacing: 12) {
                        names(isCurrent).frame(minWidth: 170, idealWidth: 170, maxWidth: .infinity, alignment: .leading)
                        Text(plays).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                    }
                }
                names(isCurrent).frame(maxWidth: .infinity, alignment: .leading)
            }
            if track.isExplicit { ExplicitMark() }
            DownloadedBadge(videoID: track.videoID)
            RowEnd { Text(track.duration.map(timeText) ?? "") }
        }
        .rowLook(isPlaying: isCurrent)
    }

    private func names(_ isCurrent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(track.title)
                .fontWeight(.medium)
                .playingName(isCurrent)
            if let album = track.album?.name, !album.isEmpty {
                Text(album).font(.callout).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
    }
}
