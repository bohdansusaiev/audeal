import SwiftUI

/// Play or Pause, in every player. While a song that was asked for is still on its way, a quiet ring takes the sign's
/// place after a second: sooner, it would flash at each skip.
struct PlayPauseButton: View {
    let size: CGFloat
    /// How wide and high it is to click, where its button style doesn't say.
    var room: CGFloat?
    @Environment(Player.self) private var player
    @State private var isWaiting = false

    var body: some View {
        Button(action: player.togglePlay) {
            Label {
                Text(player.isPlaying ? "Pause" : "Play")
            } icon: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .contentTransition(.symbolEffect(.replace))
                    .opacity(isWaiting ? 0 : 1)
                    .overlay { if isWaiting { WaitingRing(size: size) } }
            }
            .labelStyle(.iconOnly)
            .frame(width: room, height: room)
            .contentShape(.circle)
        }
        .font(.system(size: size))
        .accessibilityValue(isWaiting ? "Loading" : "")
        .animation(.easeOut(duration: 0.2), value: isWaiting)
        .task(id: player.isStarting) { await wait() }
    }

    private func wait() async {
        guard player.isStarting else { return isWaiting = false }
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        isWaiting = true
    }
}

/// An open ring going round, in the colour of the sign it stands in for. It stands still with Reduce Motion.
struct WaitingRing: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTurning = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.72)
            .stroke(style: StrokeStyle(lineWidth: max(1.5, size * 0.11), lineCap: .round))
            .opacity(0.7)
            .frame(width: size, height: size)
            .rotationEffect(.degrees(isTurning ? 270 : -90))
            .animation(reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false), value: isTurning)
            .onAppear { isTurning = true }
            .transition(.opacity)
            .accessibilityHidden(true)
    }
}
