import Foundation

/// Fetches the next song's cover while this one plays, whichever windows are open: the player, and the window's wash of
/// its colours, have it the moment the song changes.
@MainActor
enum NextCover {
    static func watch(_ player: Player) {
        Task { await keepUp(with: player) }
    }

    /// Until the task is cancelled.
    static func keepUp(with player: Player) async {
        await observeChanges { player.upNext?.artworkURL?.unboxed } _: { url in
            // On its own: a slow one doesn't hold up the one after it.
            if let url { Task(priority: .utility) { _ = await Covers.image(for: url) } }
        }
    }
}
