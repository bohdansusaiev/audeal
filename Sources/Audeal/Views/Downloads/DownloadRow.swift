import AppKit
import SwiftUI
import YTMKit

/// A download row: cover, title, summary, and size or download progress.
/// Collections open their Downloads hierarchy view when `onOpen` is provided; songs play directly.
struct DownloadRow: View {
    let item: DownloadItem
    var onOpen: (() -> Void)?
    @Environment(Downloads.self) private var downloads
    @Environment(Player.self) private var player

    /// The song it is; nil for a collection.
    private var song: Track? {
        item.kind == .song ? downloads.index.songs[item.id]?.track : nil
    }

    var body: some View {
        let isCurrent = item.kind == .song && player.current?.videoID == item.id
        Button(action: primaryAction) {
            HStack(spacing: RowSize.spacing) {
                RowCover(url: item.artworkURL, isCurrent: isCurrent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).fontWeight(.medium).playingName(isCurrent)
                    Text(item.summary).font(.callout).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                let size = downloads.size(of: item)
                let isWaiting = downloads.isWaiting(item)
                let share = isWaiting ? nil : downloads.progress(of: item)
                if let share { ProgressView(value: share).controlSize(.small).frame(width: 120) }
                RowEnd {
                    HStack(spacing: 8) {
                        if let share {
                            Text(share, format: .percent.precision(.fractionLength(0)))
                        } else if !isWaiting, size > 0 {
                            Text(size, format: .byteCount(style: .file))
                        } else {
                            Text("Waiting")
                        }
                        if onOpen != nil && item.kind != .song { RowChevron() }
                    }
                    .font(.callout)
                }
            }
            .rowLook(isPlaying: isCurrent)
        }
        .buttonStyle(.fading)
        .modifier(DragsSong(song: song))
        .contextMenu { menu }
        .modifier(RowMore { menu })
    }

    @ViewBuilder private var menu: some View {
        if let song {
            SongMenu(track: song)
        } else {
            Button("Play", systemImage: "play.fill", action: play)
            Divider()
            if item.kind == .album {
                LibraryMenu(item: .downloadedAlbum(item.id, item.title, item.subtitle, item.artworkURL))
            }
            Button("Remove Download", systemImage: "trash", action: remove)
        }
        Button("Show in Finder", systemImage: "folder", action: showInFinder)
    }

    private func primaryAction() {
        if let onOpen, item.kind != .song {
            onOpen()
        } else {
            play()
        }
    }

    /// Clicking the song that's playing pauses or resumes it, as on every page.
    private func play() {
        if item.kind == .song, player.current?.videoID == item.id { return player.togglePlay() }
        player.play(downloads.queueItems(item), from: item.title, recording: item.card)
    }

    private func remove() { downloads.remove(item) }

    private func showInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting(downloads.files(item))
    }
}

/// A song drags, onto a playlist; a collection doesn't.
private struct DragsSong: ViewModifier {
    let song: Track?

    func body(content: Content) -> some View {
        if let song { content.songDrag { [song] } } else { content }
    }
}
