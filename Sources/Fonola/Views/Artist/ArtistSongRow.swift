import SwiftUI
import YTMKit

/// A song in an artist's Top songs: cover, title over its album, how often it was played, length. Where there's no
/// room for all of it, the plays go first, and a long title is cut short.
struct ArtistSongRow: View {
    let track: Track
    @Environment(Player.self) private var player
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("accent") private var accent = AccentChoice.standard

    var body: some View {
        let isCurrent = player.current?.videoID == track.videoID
        HStack(spacing: 12) {
            ArtworkView(url: track.thumbnails.url(atLeast: 68), size: .row)
                .frame(width: 34, height: 34)
                .playingBars(isCurrent, isPlaying: player.isPlaying)
                .clipShape(.rect(cornerRadius: 5))
            ViewThatFits(in: .horizontal) {
                if let plays = track.plays {
                    HStack(spacing: 12) {
                        names(isCurrent).frame(minWidth: 170, idealWidth: 170, maxWidth: .infinity, alignment: .leading)
                        Text(plays).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                    }
                }
                names(isCurrent).frame(maxWidth: .infinity, alignment: .leading)
            }
            DownloadedBadge(videoID: track.videoID)
            if let duration = track.duration {
                Text(timeText(duration)).monospacedDigit().foregroundStyle(.secondary)
                    .frame(minWidth: 34, alignment: .trailing)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 46)
        .contentShape(.rect)
        .modifier(RowHighlight(isPlaying: isCurrent))
    }

    private func names(_ isCurrent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(track.title)
                .fontWeight(.medium)
                .foregroundStyle(isCurrent ? AnyShapeStyle(accent.accessibleText(for: colorScheme))
                                           : AnyShapeStyle(.primary))
            if let album = track.album?.name, !album.isEmpty {
                Text(album).font(.callout).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
    }
}
