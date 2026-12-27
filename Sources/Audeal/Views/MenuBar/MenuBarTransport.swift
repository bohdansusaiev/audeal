import SwiftUI

/// Previous, Play or Pause, Next: centred under the song, Play the biggest.
struct MenuBarTransport: View {
    @Environment(Player.self) private var player

    var body: some View {
        HStack(spacing: 18) {
            StepButton(step: player.stepBack)
            PlayPauseButton(size: 22)
            StepButton(step: player.stepForward)
        }
        .font(.system(size: 16))
        .labelStyle(.iconOnly)
        .buttonStyle(GlyphButtonStyle(size: GlyphSize.large))
        .frame(maxWidth: .infinity)
        .disabled(player.current == nil)
    }
}
