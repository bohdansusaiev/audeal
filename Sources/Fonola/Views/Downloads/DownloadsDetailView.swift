import SwiftUI
import YTMKit

/// Detail view for a drilled-in Downloads hierarchy node:
/// Playlist -> (All tracks | By Artist -> Album -> Tracks)
/// Artist   -> (All tracks | Albums -> Tracks)
/// Album    -> Tracks
struct DownloadsDetailView: View {
    let node: DownloadNode
    let push: (DownloadNode) -> Void
    @Environment(Downloads.self) private var downloads
    @Environment(Player.self) private var player

    var body: some View {
        let page = DownloadsDetail(node, in: downloads.index)   // once: every row goes by its songs
        VStack(alignment: .leading, spacing: 20) {
            header(page)
            nestedSections(page)
            tracksSection(page.tracks)
        }
    }

    private func header(_ page: DownloadsDetail) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(node.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Text(page.subtitle).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Play", systemImage: "play.fill") { playAll(page.tracks) }
                .buttonStyle(.prominent)
                .buttonBorderShape(.capsule)
                .disabled(page.tracks.isEmpty)
            Button("Shuffle", systemImage: "shuffle") { shuffleAll(page.tracks) }
                .buttonStyle(.bordered)
                .pointingHand()
                .buttonBorderShape(.capsule)
                .disabled(page.tracks.isEmpty)
        }
        .controlSize(.large)
        .fontWeight(.semibold)
    }

    @ViewBuilder private func nestedSections(_ page: DownloadsDetail) -> some View {
        switch node {
        case .playlist(let playlistID, _):
            let artists = DownloadHierarchy.artists(in: downloads.index, within: page.videoIDs, sort: .title)
            if artists.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Artists").font(.title.bold()).accessibilityAddTraits(.isHeader)
                    LazyVStack(spacing: 0) {
                        ForEach(artists) { artist in
                            DownloadsArtistRow(artist: artist) {
                                push(.artist(id: artist.id, name: artist.name, playlistID: playlistID))
                            }
                        }
                    }
                }
            }
        case .artist(let artistID, _, let playlistID):
            let albums = DownloadHierarchy.albums(in: downloads.index, within: page.videoIDs, sort: .title)
            if !albums.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Albums").font(.title.bold()).accessibilityAddTraits(.isHeader)
                    LazyVStack(spacing: 0) {
                        ForEach(albums) { album in
                            DownloadsAlbumRow(album: album) {
                                push(.album(id: album.id, title: album.title, subtitle: album.subtitle,
                                            playlistID: playlistID, artistID: artistID))
                            }
                        }
                    }
                }
            }
        case .album, .topSongs:
            EmptyView()
        }
    }

    private func tracksSection(_ tracks: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Songs").font(.title.bold()).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(tracks) { track in
                    Button {
                        TrackActions.play(tracks, from: track, on: player, source: node.title)
                    } label: {
                        TrackRow(track: track)
                    }
                    .buttonStyle(.plain)
                    .modifier(TrackActions(start: track))
                    Divider()
                }
            }
        }
    }

    private func playAll(_ tracks: [Track]) {
        guard let first = tracks.first else { return }
        TrackActions.play(tracks, from: first, on: player, source: node.title)
    }

    private func shuffleAll(_ tracks: [Track]) {
        guard let start = tracks.indices.randomElement() else { return }
        player.isShuffled = true
        player.play(tracks.map(QueueItem.init), startingAt: start, from: node.title,
                    recording: .track(tracks[start]))
    }
}

/// What a level of Downloads shows, worked out of the index in one go.
struct DownloadsDetail {
    let videoIDs: [String]
    let tracks: [Track]
    let subtitle: String

    init(_ node: DownloadNode, in index: DownloadIndex) {
        videoIDs = DownloadHierarchy.videoIDs(for: node, in: index)
        let songs = DownloadHierarchy.songs(in: index, videoIDs: videoIDs, sort: .recent)
        tracks = songs.map(\.track)
        let bytes = songs.compactMap(\.size).reduce(0, +)
        let count = songs.count == 1 ? String(localized: "1 song") : String(localized: "\(songs.count) songs")
        subtitle = bytes > 0 ? "\(count) · \(bytes.formatted(.byteCount(style: .file)))" : count
    }
}

struct DownloadsArtistRow: View {
    let artist: DownloadedArtistGroup
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                ArtworkView(url: artist.artworkURL)
                    .frame(width: 38, height: 38)
                    .clipShape(.circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text(artist.name).fontWeight(.medium)
                    let count = artist.videoIDs.count
                    Text(count == 1 ? "1 song" : "\(count) songs")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if artist.totalSize > 0 {
                    Text(artist.totalSize, format: .byteCount(style: .file))
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .frame(height: 50)
            .contentShape(.rect)
            .modifier(RowHighlight(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .contextMenu {
            LibraryMenu(item: .artist(ArtistCard(browseID: artist.id, name: artist.name, subtitle: "", thumbnails: [])))
        }
    }
}

struct DownloadsAlbumRow: View {
    let album: DownloadedAlbumGroup
    let open: () -> Void
    @Environment(Downloads.self) private var downloads

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                ArtworkView(url: album.artworkURL)
                    .frame(width: 38, height: 38)
                    .clipShape(.rect(cornerRadius: 5))
                VStack(alignment: .leading, spacing: 1) {
                    Text(album.title).fontWeight(.medium)
                    let count = album.videoIDs.count
                    let songs = count == 1 ? "1 song" : "\(count) songs"
                    Text([album.subtitle.dotted, songs].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if album.totalSize > 0 {
                    Text(album.totalSize, format: .byteCount(style: .file))
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .frame(height: 50)
            .contentShape(.rect)
            .modifier(RowHighlight(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .contextMenu {
            LibraryMenu(item: .downloadedAlbum(album.id, album.title, album.subtitle, album.artworkURL))
            if let explicit = album.explicitItem {
                Button("Remove Download", systemImage: "trash") { downloads.remove(explicit) }
            }
        }
    }
}
