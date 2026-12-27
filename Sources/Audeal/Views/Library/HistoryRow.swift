import SwiftUI
import YTMKit

/// A song in History: cover (with bars while it plays), title, artist and album, length. Clicking
/// plays it with the rest of its group; right-click gives the song menu and Remove from History.
struct HistoryRow: View {
    let item: HistoryItem
    /// Its group's songs: the queue it plays in.
    let group: [HistoryItem]
    let remove: (HistoryItem) -> Void
    @Environment(Player.self) private var player

    var body: some View {
        let track = item.track
        let isCurrent = player.current?.videoID == track.videoID
        Button(action: play) {
            HStack(spacing: RowSize.spacing) {
                RowCover(url: track.thumbnails.url(atLeast: 80), isCurrent: isCurrent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title)
                        .fontWeight(.medium)
                        .playingName(isCurrent)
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
        .buttonStyle(.fading)
        .songDrag { [track] }
        .contextMenu { menu }
        .modifier(RowMore { menu })
    }

    @ViewBuilder private var menu: some View {
        SongMenu(track: item.track)
        if item.feedbackToken != nil {
            Divider()
            Button("Remove from History", systemImage: "clock.badge.xmark", action: removeFromHistory)
        }
    }

    /// Clicking the song that's playing pauses or resumes it.
    private func play() {
        TrackActions.play(group.map(\.track), from: item.track, on: player, source: "History")
    }

    private func removeFromHistory() { remove(item) }
}
