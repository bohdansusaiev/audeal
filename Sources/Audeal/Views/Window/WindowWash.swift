import SwiftUI

/// The window's ground: the playing song's cover, blurred into a wash of its colours across the
/// top, fading into the ground below. The sidebar's and the bar's glass pick it up. It reads the
/// song itself, so a new song redraws just this, not the window around it.
struct WindowWash: View {
    @Environment(Player.self) private var player
    /// The last song's stays until the next one's has come: grey between them, the window's colour went and came back.
    @State private var cover: Cover?
    /// The window's width in steps, so that one being resized doesn't blur the cover again for each point.
    @State private var steps = 12.0
    nonisolated private static let step = 120.0
    /// The picture reaches this far past the window on either side.
    private static let beyond = 120.0

    private struct Cover {
        let url: URL?
        let image: CGImage?
    }

    private struct Wanted: Hashable { let url: URL?, look: SoftLook }

    var body: some View {
        // 80 pt of blur.
        let look = SoftLook(blur: 80 / (steps * Self.step + 2 * Self.beyond), saturation: 1.3)
        let wanted = Wanted(url: player.current?.artworkURL?.unboxed, look: look)
        let cover = cover ?? Cover(url: wanted.url, image: wanted.url.flatMap { Covers.cached($0) }
            .flatMap(look.picture))
        Color.canvas
            .overlay(alignment: .top) {
                Color.clear
                    .overlay(alignment: .top) {
                        picture(cover.image)
                            .frame(height: 660)
                            .clipped()
                            .padding(.horizontal, -Self.beyond)
                            .offset(y: -240)
                            .opacity(0.45)
                            .id(cover.url)
                            .transition(.opacity)
                    }
                    .frame(height: 470)
                    .clipped()
                    .mask(LinearGradient(stops: Self.fade, startPoint: .top, endPoint: .bottom))
                    .animation(.easeInOut(duration: 0.8), value: cover.url)
            }
            .accessibilityHidden(true)
            .onGeometryChange(for: Double.self) { max(1, ($0.size.width / Self.step).rounded()) } action: { steps = $0 }
            .task(id: wanted) {
                let full = if let url = wanted.url { await Covers.image(for: url) } else { nil as CGImage? }
                let image = if let full { await SoftLook.make(wanted.look, full) } else { nil as CGImage? }
                if !Task.isCancelled { self.cover = Cover(url: wanted.url, image: image) }
            }
    }

    /// Even at first, then softly out, as a blurred picture's own edge goes.
    private static let fade = [(1, 0), (0.43, 0.51), (0.22, 0.68), (0.115, 0.77), (0.04, 0.85), (0, 0.92)]
        .map { Gradient.Stop(color: .black.opacity($0.0), location: $0.1) }

    @ViewBuilder private func picture(_ image: CGImage?) -> some View {
        if let image {
            Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill()
        } else {
            Rectangle().fill(.quaternary)
        }
    }
}
