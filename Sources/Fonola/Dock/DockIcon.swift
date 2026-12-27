import AppKit
import SwiftUI

/// The Dock icon while a song plays, as picked in Settings › Appearance (`PlayingIcon`): nothing changes, or
/// its speaker breathes. Nothing moves with Reduce Motion or Low Power Mode on, or while the display sleeps.
/// The breaths get deeper as it starts, and shallower to a stop when paused, where the app's own icon takes over.
@MainActor
enum DockIcon {
    private static var isShowing = false

    /// Watches the player for as long as the app runs. Unbundled (`swift run`) there's no icon to change.
    static func watch(_ player: Player) {
        guard PlayingIcon.art(isDark: false) != nil else { return }
        Task {
            await observeChanges { player.isPlaying } _: { isPlaying in
                if isPlaying, !isShowing {
                    isShowing = true
                    Task { await show(while: player) }
                }
            }
        }
    }

    private static func showOwnIcon() {
        guard NSApp.dockTile.contentView != nil else { return }
        NSApp.dockTile.contentView = nil
        NSApp.dockTile.display()
    }

    /// Breathes until the player has paused and the speaker has come to rest. While it may not, it looks once a
    /// second for a new pick, or for leave to. The Dock only shows pictures it's handed, so every frame costs it work:
    /// see `DockRadio.frameCount`.
    private static func show(while player: Player) async {
        defer { isShowing = false }
        let tile = NSImageView()
        tile.imageScaling = .scaleProportionallyUpOrDown
        let frameTime = Duration.seconds(DockRadio.loopTime / Double(DockRadio.frameCount))
        var last = ContinuousClock.now
        var loop: Loop?
        var speed = 0.0, moment = 0.0
        while player.isPlaying || speed > 0 {
            let now = ContinuousClock.now
            let breathes = player.isPlaying && mayMove && PlayingIcon.chosen() == .moving
            speed = eased(speed, towards: breathes ? 1 : 0)
            guard speed > 0 else {
                loop = nil   // its frames are 10 MB
                showOwnIcon()
                if player.isPlaying { try? await Task.sleep(for: .seconds(1)) }
                last = .now
                continue
            }
            let isDark = PlayingIcon.isDark()
            if loop?.isDark != isDark { loop = Loop(isDark: isDark) }
            // By the clock, so that after a late frame the speaker is where it would have been.
            moment = (moment + (now - last) / frameTime * smooth(speed) / Double(DockRadio.frameCount))
                .truncatingRemainder(dividingBy: 1)
            last = now
            if let next = loop?.picture(moment, depth: smooth(speed)) {
                NSApp.dockTile.contentView = tile
                tile.image = next
                NSApp.dockTile.display()
            }
            try? await Task.sleep(until: now + frameTime, tolerance: .zero)
        }
    }

    /// One frame nearer: half a second to full speed, and a second to a stop.
    nonisolated static func eased(_ speed: Double, towards goal: Double) -> Double {
        goal > speed ? min(goal, speed + 1.0 / 12) : max(goal, speed - 1.0 / 25)
    }

    /// Slow to leave and slow to land.
    nonisolated static func smooth(_ speed: Double) -> Double { speed * speed * (3 - 2 * speed) }

    private static var mayMove: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && !ProcessInfo.processInfo.isLowPowerModeEnabled && CGDisplayIsAsleep(CGMainDisplayID()) == 0
    }

    /// The frames for one look of the Dock, drawn once. Easing in and out, they're drawn as they're needed.
    private struct Loop {
        let isDark: Bool
        private let art: DockRadio.Art
        private let frames: [NSImage]
        private static let size = 128.0

        @MainActor
        init?(isDark: Bool) {
            guard let art = PlayingIcon.art(isDark: isDark) else { return nil }
            self.isDark = isDark
            self.art = art
            frames = DockRadio.loop(art, size: Self.size).map(Self.image)
            guard !frames.isEmpty else { return nil }
        }

        @MainActor
        func picture(_ moment: Double, depth: Double) -> NSImage? {
            guard depth < 1 else { return frames[Int(moment * Double(frames.count)) % frames.count] }
            return DockRadio.frame(moment, depth: depth, art: art, size: Self.size).map(Self.image)
        }

        private static func image(_ picture: CGImage) -> NSImage {
            NSImage(cgImage: picture, size: NSSize(width: size, height: size))
        }
    }
}
