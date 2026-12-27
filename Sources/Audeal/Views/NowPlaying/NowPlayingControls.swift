import AppKit
import SwiftUI
import YTMKit

/// Now Playing's transport: big Previous, Play/Pause on glass, Next; Shuffle and Repeat at the ends. In a podcast it
/// moves by seconds, with its speed and Next Episode at the ends.
struct NowPlayingTransport: View {
    var spacing: CGFloat = 22
    var scale: CGFloat = 1
    @Environment(Player.self) private var player
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        let smallBtn = (38 * scale).rounded()
        let skipBtn = (48 * scale).rounded()
        let playBtn = (62 * scale).rounded()
        HStack(spacing: spacing) {
            if player.isOnEpisode {
                SpeedButton(size: (15 * scale).rounded()).frame(width: smallBtn, height: smallBtn)
            } else {
                shuffle(smallBtn)
            }
            step(player.stepBack, skipBtn)
            PlayPauseButton(size: (28 * scale).rounded(), room: playBtn)
                .glassCircle()
            step(player.stepForward, skipBtn)
            if player.isOnEpisode {
                Button(action: player.next) {
                    Label("Next Episode", systemImage: "forward.end.fill")
                        .font(.system(size: (18 * scale).rounded()))
                        .frame(width: smallBtn, height: smallBtn)
                        .contentShape(.circle)
                }
                .help("Next Episode")
            } else {
                repeats(smallBtn)
            }
        }
        .toggleStyle(.button)
        .labelStyle(.iconOnly)
        .buttonStyle(.fading)
        .pointingHand()
    }

    private func step(_ step: PlayerStep, _ size: CGFloat) -> some View {
        Button(action: step.action) {
            Label(step.title, systemImage: step.symbol)
                .font(.system(size: (26 * scale).rounded()))
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
    }

    private func shuffle(_ smallBtn: CGFloat) -> some View {
        @Bindable var player = player
        return Toggle(isOn: $player.isShuffled) {
            Label("Shuffle", systemImage: "shuffle")
                .font(.system(size: (18 * scale).rounded()))
                .frame(width: smallBtn, height: smallBtn)
                .overlay(alignment: .bottom) {
                    if differentiateWithoutColor && player.isShuffled {
                        Circle().frame(width: 4, height: 4).offset(y: -3)
                    }
                }
                .contentShape(.circle)
        }
        .foregroundStyle(player.isShuffled ? AnyShapeStyle(.tint) : AnyShapeStyle(.white))
    }

    private func repeats(_ smallBtn: CGFloat) -> some View {
        Button { player.repeats = player.repeats.next } label: {
            Label("Repeat", systemImage: player.repeats.symbol)
                .font(.system(size: (18 * scale).rounded()))
                .frame(width: smallBtn, height: smallBtn)
                .overlay(alignment: .bottom) {
                    if differentiateWithoutColor && player.repeats != .off {
                        Circle().frame(width: 4, height: 4).offset(y: -3)
                    }
                }
                .contentShape(.circle)
        }
        .foregroundStyle(player.repeats == .off ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
        .repeatDescribed(player.repeats)
    }
}

/// Now Playing's song More menu.
struct NowPlayingMoreMenu: View {
    let item: QueueItem?
    var size: CGFloat = 36

    var body: some View {
        Menu {
            if let item {
                SongMenu(track: Track(item), showsPlayNext: false, showsAddToQueue: false)
                Divider()
                PlayingOptions()
            }
        } label: {
            Label("More", systemImage: "ellipsis")
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .labelStyle(.iconOnly)
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.fading)
        .pointingHand()
        .glassCircle()
        .opacity(item == nil ? 0.4 : 1)
        .disabled(item == nil)
    }
}
