import SwiftUI
import YTMKit

/// Now Playing's cover artwork that flips 180° in place to reveal Track copyright/credits,
/// Album details, and Artist details in a card respecting the system Light/Dark appearance.
struct FlippableArtwork: View {
    let art: URL?
    let cover: Namespace.ID
    let size: CGSize
    let extras: SongExtras
    let systemColorScheme: ColorScheme
    @Environment(Player.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.arrival) private var arrival
    @State private var flipped = false
    @State private var hovering = false

    var body: some View {
        front
            .opacity(flipped ? 0 : 1)
            .allowsHitTesting(!flipped)
            .accessibilityHidden(flipped)
            .rotation3DEffect(.degrees(reduceMotion || !flipped ? 0 : 180), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
            // Before the frame, so the cover takes the size it's flying through.
            .matchedGeometryEffect(id: "cover", in: cover, properties: reduceMotion ? [] : .frame)
            .frame(width: size.width, height: size.height)
            // After the frame: the cover flies to the player without it, and it fades here with the rest of the page.
            .overlay {
                ArtworkInfoSheet(extras: extras, systemColorScheme: systemColorScheme, isPresented: flipped) {
                    flipped = false
                }
                .rotation3DEffect(.degrees(reduceMotion || flipped ? 0 : -180), axis: (x: 0, y: 1, z: 0),
                                  perspective: 0.45)
                .opacity(flipped ? arrival : 0)
                .allowsHitTesting(flipped)
                .accessibilityHidden(!flipped)
            }
        .shadow(color: .black.opacity(0.5 * arrival), radius: 30, y: 24)
        // Full size to leave with: the bar's cover, which takes its place on the way, is.
        .scaleEffect(reduceMotion || player.isPlaying || flipped || arrival < 1 ? 1 : 0.94)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.55, bounce: 0.22), value: flipped)
        .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.3), value: player.isPlaying)
        .onHover { hovering = $0 }
        .onChange(of: player.current?.albumID) { _, _ in flipped = false }
    }

    /// Track Info's: with the pointer on the cover, and fading with the rest of Now Playing. Solid, it rode down to the
    /// player on the cover.
    static func infoOpacity(isAsked: Bool, arrival: Double) -> Double { isAsked ? arrival : 0 }

    private var front: some View {
        Color.clear   // bounds the filled picture, whatever size it flies through
            .overlay { ArtworkView(url: art, fallback: player.current?.artworkURL) }
            .clipShape(.rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
            .pointingHand()
            .songDrag { player.current.map { [Track($0)] } ?? [] }   // onto a playlist
            .onTapGesture {
                if player.current != nil { flipped = true }
            }
            .overlay(alignment: .topTrailing) {
                if player.current != nil {
                    Button("Track Info", systemImage: "info") { flipped = true }
                        .labelStyle(.iconOnly)
                        .buttonStyle(GlyphButtonStyle(size: 32, onGlass: true))
                        .padding(10)
                        .opacity(Self.infoOpacity(isAsked: hovering || voiceOver || switchControl, arrival: arrival))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovering)
                        .help("Show track, album, and artist details")
                }
            }
    }
}
