import SwiftUI

/// The Controls menu, and View › Show Sidebar and Refresh Playlists.
extension FocusedValues {
    @Entry var nowPlaying: Binding<Bool>?
    @Entry var showsSidebar: Binding<Bool>?
}

struct PlayerCommands: Commands {
    let player: Player
    let account: Account
    let sleepTimer: SleepTimer
    @FocusedValue(\.nowPlaying) private var nowPlaying
    @FocusedValue(\.showsSidebar) private var showsSidebar
    @FocusedValue(\.newPlaylist) private var newPlaylist
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Controls") {
            @Bindable var player = player
            Button(player.isPlaying ? "Pause" : "Play", action: player.togglePlay)
            Button("Next", action: player.next).keyboardShortcut(.rightArrow)
            Button("Previous", action: player.previous).keyboardShortcut(.leftArrow)
            Divider()
            Toggle("Shuffle", isOn: $player.isShuffled)
            RepeatPicker(player: player).labelStyle(.titleOnly)
            SpeedPicker(player: player).labelStyle(.titleOnly)
            SleepTimerPicker(timer: sleepTimer).labelStyle(.titleOnly).pickerStyle(.menu)
            Divider()
            Button(nowPlaying?.wrappedValue == true ? "Close Now Playing" : "Now Playing") {
                nowPlaying?.wrappedValue.toggle()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(nowPlaying == nil)
            Divider()
            Button("Save Queue as Playlist…") {
                newPlaylist?.wrappedValue = .queue(player.queue, source: player.source)
            }
            .disabled(newPlaylist == nil || player.queue.isEmpty || !account.isSignedIn)
        }
        CommandGroup(replacing: .sidebar) {
            Button(showsSidebar?.wrappedValue == false ? "Show Sidebar" : "Hide Sidebar") {
                showsSidebar?.wrappedValue.toggle()
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            .disabled(showsSidebar == nil)
            Divider()
            Button("Refresh Playlists") { Task { await account.refreshPlaylists() } }
                .keyboardShortcut("r")
                .disabled(!account.isSignedIn)
        }
        CommandGroup(before: .windowList) {
            Button(MainWindow.title) { MainWindow.show(openWindow) }
                .keyboardShortcut("0")
            Button("Switch to Mini Player") { MiniPlayer.show(openWindow) }
                .keyboardShortcut("m", modifiers: [.command, .option])
            // Its ⋯ menu, for keyboard and Voice Control: the controls on the cover only show on hover.
            Menu("Mini Player") { MiniPlayerMenu() }
            Divider()
        }
    }
}
