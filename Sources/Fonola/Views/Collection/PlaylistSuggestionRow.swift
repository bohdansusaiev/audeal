import SwiftUI
import YTMKit

/// A song that could go in the playlist, under Add songs: a click or Preview plays it, + adds it, and once it's
/// in, the ✓ takes it out again.
struct PlaylistSuggestionRow: View {
    let track: Track
    let isAdded: Bool
    let toggle: () -> Void
    @Environment(Player.self) private var player

    var body: some View {
        let isCurrent = player.current?.videoID == track.videoID
        HStack(spacing: RowSize.spacing) {
            RowCover(url: track.thumbnails.url(atLeast: 80), isCurrent: isCurrent)
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title).fontWeight(.medium).playingName(isCurrent)
                Text(track.artists.map(\.name).formatted()).font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(track.album?.name ?? "")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(track.duration.map(timeText) ?? "")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, alignment: .trailing)
            Button("Preview \(track.title)", systemImage: "play.fill", action: play)
            .help("Preview")
            Button(isAdded ? "Remove \(track.title)" : "Add \(track.title)",
                   systemImage: isAdded ? "checkmark" : "plus", action: toggle)
                .help(isAdded ? "Saved" : "Save to Playlist")
                .contentTransition(.symbolEffect(.replace))
        }
        .lineLimit(1)
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .pointingHand()
        .buttonBorderShape(.circle)
        .rowLook(isPlaying: isCurrent)
        .onTapGesture(perform: play)
        .contextMenu { SongMenu(track: track) }
        .songDrag { [track] }
    }

    private func play() { TrackActions.play([track], from: track, on: player) }
}
