import SwiftUI
import YTMKit

/// The head of an artist's page: their round picture and name over a blur of their banner, out to
/// the page's edges and fading into it; their audience and subscribers, the start of their bio with More for all of
/// it; Play and Shuffle for every song of theirs, their Radio, Subscribe, and ⋯ to share their page.
struct ArtistHero: View {
    let artist: ArtistPage
    /// Their page (`UC…`), for its link.
    let browseID: String
    @Environment(Player.self) private var player
    @Environment(\.playOrigin) private var origin
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsAbout = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 22) {
            ArtworkView(url: artist.portrait.url(atLeast: 300) ?? artist.banner.url(atLeast: 300))
                .frame(width: 150, height: 150)
                .clipShape(.circle)
                .shadow(color: .black.opacity(0.45), radius: 20, y: 14)
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Artist").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                    Text(artist.name).font(.system(size: 44, weight: .bold)).lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                }
                if let stats {
                    Text(stats).foregroundStyle(.secondary).monospacedDigit()
                }
                if let bio = artist.bio {
                    Text(bio).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: 480, alignment: .leading)
                    Button("More about \(artist.name)", action: showAbout)
                        .buttonStyle(.plain)
                        .pointingHand()
                        .fontWeight(.semibold)
                        .popover(isPresented: $showsAbout) { ArtistAbout(artist: artist, bio: bio) }
                }
                // Beside Up Next in a small window there's no room for every word: Shuffle and Radio are icons then.
                ViewThatFits(in: .horizontal) {
                    buttons(wordy: true)
                    buttons(wordy: false)
                }
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .fontWeight(.semibold)
                .padding(.top, 6)
            }
        }
        .padding(EdgeInsets(top: 0, leading: 24, bottom: 22, trailing: 24))
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .bottomLeading)
        .heroPicture {
            GeometryReader { place in
                // 30 pt of blur, in steps, so that a window being resized doesn't blur it again for each point.
                let steps = max(1, (place.size.width * 1.2 / 120).rounded())
                Color.clear
                    .overlay {
                        SoftArtwork(url: artist.banner.url(atLeast: 1000), look: SoftLook(
                            blur: 30 / (steps * 120), saturation: 1.3, brightness: colorScheme == .dark ? -0.3 : 0,
                            // The text on it is dark in the light theme, and a banner is often nearly black.
                            white: colorScheme == .light ? 0.72 : 0))
                    }
                    .scaleEffect(1.2)
                    .clipped()
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0.3), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
    }

    private func buttons(wordy: Bool) -> some View {
        HStack(spacing: 8) {
            Button("Play", systemImage: "play.fill", action: playAll)
                .buttonStyle(.prominent)
            Group {
                Button("Shuffle", systemImage: "shuffle", action: shuffleAll)
                    .labelStyle(OptionalWords(shows: wordy))
                if artist.radio != nil {
                    Button("Radio", systemImage: "dot.radiowaves.left.and.right", action: startRadio)
                        .labelStyle(OptionalWords(shows: wordy))
                }
                if let channelID = artist.channelID {
                    SubscribeButton(artist: artist.card(browseID), channelID: channelID,
                                    isSubscribed: artist.isSubscribed)
                        .id(channelID)   // a fresh one for each artist, as the page is reused
                }
                ArtistLinkMenu(browseID: browseID)
            }
            .buttonStyle(.bordered)
            .pointingHand()
            .tint(.primary)   // plain pills, as in the design; the accent is Play's
        }
    }

    /// "1.39M monthly audience · 113K subscribers", from whichever of the two YouTube Music gives.
    private var stats: String? {
        let parts = [artist.audience, artist.subscribers.map { "\($0) subscribers" }].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func showAbout() { showsAbout = true }

    private func playAll() { play(shuffled: false) }

    private func shuffleAll() { play(shuffled: true) }

    /// Their mix, as YouTube Music's Radio plays it; Autoplay keeps it going. A song that's playing
    /// finishes first, with the mix as Up Next.
    private func startRadio() {
        guard let id = artist.radio else { return }
        let pick = player.newPick()
        Task {
            guard let tracks = try? await ytm.radio(playlistID: id), !tracks.isEmpty,
                  player.isLatest(pick) else { return }
            let mix = tracks.map(QueueItem.init), source = "\(artist.name) Radio"
            if player.isPlaying {
                player.playAfterCurrent(mix, from: source, recording: origin)
            } else {
                player.play(mix, from: source, recording: origin)
            }
        }
    }

    /// Every song of theirs (Top songs' "See all"), else just the top ones.
    private func play(shuffled: Bool) {
        let pick = player.newPick()
        Task {
            var tracks = artist.topSongs ?? []
            if let id = artist.songsPlaylist, let all = try? await ytm.collection(id).tracks, !all.isEmpty {
                tracks = all
            }
            guard !tracks.isEmpty, player.isLatest(pick) else { return }
            if shuffled { player.isShuffled = true }
            player.play(tracks.map(QueueItem.init), startingAt: shuffled ? Int.random(in: tracks.indices) : 0,
                        from: artist.name, recording: origin)
        }
    }
}

private struct OptionalWords: LabelStyle {
    let shows: Bool

    func makeBody(configuration: Configuration) -> some View {
        if shows {
            Label(configuration).labelStyle(.titleAndIcon)
        } else {
            Label(configuration).labelStyle(.iconOnly)   // VoiceOver still says the title
        }
    }
}
