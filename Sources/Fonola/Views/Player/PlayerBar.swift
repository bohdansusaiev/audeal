import SwiftUI

/// Style B, as drawn: a floating bar along the bottom of the content, filling with the cover's colors as the song goes
/// on. The song on the left, what plays it in the middle, and on the right Lyrics, Up Next, Like, Dislike, the volume
/// and ⋯; under all of it the progress line. The color only shows the way: a click on it does nothing, the line is
/// what seeks. In a narrow window Shuffle, Repeat and Lyrics fold into ⋯, so that the song's name keeps its room.
struct PlayerBar: View {
    @Binding var showsUpNext: Bool
    let cover: Namespace.ID
    @Environment(Player.self) private var player
    @Environment(\.showsNowPlaying) private var showsNowPlaying
    @State private var barWidth: CGFloat = 0
    @State private var scrub = BarScrub()
    @State private var isCompact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageGlide) private var glide

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                HStack(spacing: 10) {
                    Button(action: openNowPlaying) {
                        FlyingCover(cover: cover, cornerRadius: Corner.small)
                    }
                    .frame(width: 44, height: 44)
                    .buttonStyle(.fading)
                    .pointingHand()
                    .accessibilityLabel("Open Now Playing")
                    PlayingSongButton(spacing: 1, onColor: true)
                        .help(player.lastError ?? "")   // cut short in a narrow window
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) { TransportButtons(playSize: 23, compact: isCompact) }
                    .fixedSize()
                    .geometryGroup()   // Shuffle and Repeat come in at their places while it moves
                extras
                    .fixedSize()
                    .geometryGroup()
                    .frame(maxWidth: isCompact ? nil : .infinity, alignment: .trailing)
            }
            .frame(height: 54)
            BarTimeline(scrub: scrub).frame(height: 16)
        }
        .font(.system(size: 17))   // big enough to hit without aiming
        .buttonStyle(GlyphButtonStyle(size: GlyphSize.large))
        .toggleStyle(GlyphToggleStyle())
        .labelStyle(.iconOnly)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        .frame(minWidth: 0, maxWidth: .infinity)   // the room there is, not what's in it
        .background { BarFill(scrub: scrub).clipShape(.rect(cornerRadius: Corner.bar)) }
        // The page scrolls on under the bar, and through glass alone its words could be read between the bar's own.
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.72), in: .rect(cornerRadius: Corner.bar))
        .coordinateSpace(.named(BarScrub.space))
        // It folds before a panel narrows it, and unfolds once it's wide enough again.
        .onGeometryChange(for: CGFloat.self) { [room = glide?.narrows == true ? glide?.narrow : nil] in
            min($0.size.width, room ?? .infinity)
        } action: { fit($0) }
        .modifier(PlayerSurface(cornerRadius: Corner.bar))
        .contextMenu { PlayingSongMenu() }
        .padding(12)
    }

    private func fit(_ width: CGFloat) {
        barWidth = width
        let folds = width < 770
        guard folds != isCompact else { return }
        withAnimation(reduceMotion ? nil : .hover) { isCompact = folds }
    }

    /// In pairs: to read, to rate, and the sound with the rest.
    private var extras: some View {
        HStack(spacing: barWidth < 1000 ? 6 : 14) {
            HStack(spacing: 0) {
                if player.isOnEpisode { SpeedButton() } else if !isCompact { LyricsButton().transition(.folds) }
                UpNextToggle(showsUpNext: $showsUpNext)
            }
            if !player.isOnEpisode {
                HStack(spacing: 0) {
                    LikeButton(videoID: player.current?.videoID, onColor: true)
                    DislikeToggle(videoID: player.current?.videoID)
                }
            }
            HStack(spacing: 0) {
                VolumeButton()
                PlayerMoreMenu(folded: isCompact, saves: player.current,
                               answersShortcut: showsNowPlaying?.wrappedValue != true)
            }
        }
    }

    private func openNowPlaying() { showsNowPlaying?.wrappedValue = true }
}
