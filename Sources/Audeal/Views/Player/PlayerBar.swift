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
    @State private var scrub = BarScrub()
    @State private var isCompact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageGlide) private var glide

    var body: some View {
        VStack(spacing: 0) {
            BarRow(from: ends.from, to: ends.to, share: glide?.share ?? (isCompact ? 1 : 0)) { row }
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
        // Beside a panel on its way, as it'll be at the end.
        .onGeometryChange(for: CGFloat.self) { [end] in end ?? $0.size.width } action: { fit($0) }
        .modifier(PlayerSurface(cornerRadius: Corner.bar))
        .contextMenu { PlayingSongMenu() }
        .padding(12)
    }

    /// While a panel moves: how wide it'll be after it.
    private var end: CGFloat? { glide.map { ($0.narrows ? $0.narrow : $0.wide) - Self.besidePage } }
    /// The bar's own margins, but for the page's.
    private static let besidePage: CGFloat = 8

    private func fit(_ width: CGFloat) {
        let folds = Self.folds(width)
        guard folds != isCompact else { return }
        withAnimation(reduceMotion || glide != nil ? nil : .hover) { isCompact = folds }
    }

    private static func folds(_ width: CGFloat) -> Bool { width < 770 }

    /// The rows it's between: beside the panel and without it, while one moves; else unfolded and folded.
    private var ends: (from: BarRow.End, to: BarRow.End) {
        guard let glide else { return (.init(isFolded: false), .init(isFolded: true)) }
        let now = glide.between(glide.wide, glide.narrow)
        return (.init(wider: glide.wide - now, isFolded: Self.folds(glide.wide - Self.besidePage)),
                .init(wider: glide.narrow - now, isFolded: Self.folds(glide.narrow - Self.besidePage)))
    }

    /// 0 with everything in it, 1 with Shuffle, Repeat and Lyrics gone: they fade in the way's first third.
    private var folded: CGFloat {
        guard let glide else { return isCompact ? 1 : 0 }
        return glide.between(ends.from.isFolded ? 1 : 0, ends.to.isFolded ? 1 : 0)
    }

    @ViewBuilder private var row: some View {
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
        let folds = !player.isOnEpisode && folded < 1, shows = 1 - 3 * folded
        if folds { ShuffleToggle().opacity(shows).layoutValue(key: BarPart.self, value: .shuffle) }
        HStack(spacing: 4) { StepButtons(playSize: 23) }.layoutValue(key: BarPart.self, value: .steps)
        if folds { RepeatButton().opacity(shows).layoutValue(key: BarPart.self, value: .repeats) }
        // In pairs: to read, to rate, and the sound with the rest.
        if folds { LyricsButton().opacity(shows).layoutValue(key: BarPart.self, value: .lyrics) }
        HStack(spacing: 0) {
            if player.isOnEpisode { SpeedButton() }
            UpNextToggle(showsUpNext: $showsUpNext)
        }
        .layoutValue(key: BarPart.self, value: .extras)
        if !player.isOnEpisode {
            HStack(spacing: 0) {
                LikeButton(videoID: player.current?.videoID, onColor: true)
                DislikeToggle(videoID: player.current?.videoID)
            }
            .layoutValue(key: BarPart.self, value: .extras)
        }
        HStack(spacing: 0) {
            VolumeButton()
            PlayerMoreMenu(folded: isCompact, saves: player.current,
                           answersShortcut: showsNowPlaying?.wrappedValue != true)
        }
        .layoutValue(key: BarPart.self, value: .extras)
    }

    private func openNowPlaying() { showsNowPlaying?.wrappedValue = true }
}
