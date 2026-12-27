import SwiftUI
import YTMKit

/// One song as a row: cover (with bars while it plays), title, artist and album, length.
struct TrackRow: View {
    let track: Track
    @Environment(Player.self) private var player

    var body: some View {
        let isCurrent = player.current?.videoID == track.videoID
        HStack(spacing: RowSize.spacing) {
            RowCover(url: track.thumbnails.url(atLeast: 80), isCurrent: isCurrent)
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title).fontWeight(.medium).playingName(isCurrent)
                Text(([track.artists.map(\.name).joined(separator: ", ")] + [track.album?.name].compactMap { $0 })
                        .joined(separator: " · "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            if track.isExplicit { ExplicitMark() }
            DownloadedBadge(videoID: track.videoID)
            RowEnd { Text(track.duration.map(timeText) ?? "") }
        }
        .rowLook(isPlaying: isCurrent)
    }
}
