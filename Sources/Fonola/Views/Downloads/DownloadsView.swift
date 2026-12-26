import AppKit
import SwiftUI
import YTMKit

/// Library › Downloads: full-width adaptive music collection with category filters, sorting,
/// storage overflow menu, and hierarchical drill-down (Playlist › Artist › Album › Tracks).
struct DownloadsView: View {
    @Environment(Downloads.self) private var downloads
    @Environment(Player.self) private var player
    @State private var filter: DownloadFilter = .all
    @State private var sort: DownloadSort = .recent
    @State private var path: [DownloadNode] = []
    @State private var confirmsRemoval = false
    @State private var items = KeptList<DownloadItem>()
    @State private var tracks = KeptList<Track>()
    @State private var albums = KeptList<DownloadedAlbumGroup>()
    @State private var artists = KeptList<DownloadedArtistGroup>()
    @State private var playlists = KeptList<DownloadItem>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let current = path.last {
                    breadcrumbs   // the way back; the level's own name is the title
                    DownloadsDetailView(node: current, push: { path.append($0) }, leave: { _ = path.popLast() })
                } else {
                    header
                    controls
                    rootContent
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.bottom, 24)
        }
        .keepsPlace()
        .pageStatus {
            if downloads.index.items.isEmpty && downloads.index.songs.isEmpty {
                ContentUnavailableView("No downloads yet", systemImage: "arrow.down.circle",
                                       description: Text("Download a song, an album or a playlist from its menu."))
            }
        }
        .confirmationDialog("Remove all downloads?", isPresented: $confirmsRemoval) {
            Button("Remove All", role: .destructive) {
                path.removeAll()
                downloads.removeAll()
            }
        } message: {
            Text("Their files go to the Trash. Songs still play when you’re online.")
        }
        .navigationTitle("Downloads")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Downloads")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if !downloads.index.songs.isEmpty {
                Text(DownloadHierarchy.summaryText(in: downloads.index))
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var breadcrumbs: some View {
        HStack(spacing: 6) {
            Button("Downloads") { path.removeAll() }
                .buttonStyle(.plain)
                .pointingHand()
                .foregroundStyle(.secondary)
            ForEach(Array(path.enumerated()), id: \.element.id) { index, node in
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                if index == path.count - 1 {
                    Text(node.title).fontWeight(.semibold)
                } else {
                    Button(node.title) { path = Array(path.prefix(index + 1)) }
                        .buttonStyle(.plain)
                        .pointingHand()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.callout)
        .lineLimit(1)
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                filters
                Spacer(minLength: 12)
                arranging
            }
            VStack(alignment: .leading, spacing: 12) {   // beside Up Next, in a small window
                HStack(spacing: 8) { filters }
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    arranging
                }
            }
        }
    }

    private var filters: some View {
        ForEach(DownloadFilter.allCases, id: \.self) { kind in
            Toggle(kind.label, isOn: Binding { filter == kind } set: { _ in filter = kind })
                .toggleStyle(ChipStyle())
                .fixedSize()
        }
    }

    @ViewBuilder private var arranging: some View {
        PageMenu(title: "Sort by", choices: DownloadSort.allCases.map(\.label),
                 picked: DownloadSort.allCases.firstIndex(of: sort)) { sort = DownloadSort.allCases[$0] }
        overflowMenu
    }

    private var overflowMenu: some View {
        Menu {
            Button("Show Downloads Folder in Finder", systemImage: "folder", action: revealFolder)
            Divider()
            Button("Remove All Downloads…", systemImage: "trash", role: .destructive) {
                confirmsRemoval = true
            }
            .disabled(downloads.index.items.isEmpty && downloads.index.songs.isEmpty)
        } label: {
            MoreLabel()
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .pointingHand()
        .buttonBorderShape(.circle)
        .menuIndicator(.hidden)
        .labelStyle(.iconOnly)
        .tint(.primary)
    }

    @ViewBuilder private var rootContent: some View {
        switch filter {
        case .all:
            let items = items.list(of: downloads.index, by: sort) { DownloadHierarchy.items(in: $0, sort: $1) }
            LazyVStack(spacing: 0) {
                ForEach(items) { item in
                    DownloadRow(item: item, onOpen: openAction(for: item))
                }
            }
        case .songs:
            let tracks = tracks.list(of: downloads.index, by: sort) {
                DownloadHierarchy.songs(in: $0, sort: $1).map(\.track)
            }
            LazyVStack(spacing: 0) {
                ForEach(tracks) { track in
                    Button {
                        TrackActions.play(tracks, from: track, on: player, source: "Downloads")
                    } label: {
                        TrackRow(track: track)
                    }
                    .buttonStyle(.plain)
                    .modifier(TrackActions(start: track))
                    Divider()
                }
            }
        case .albums:
            let albums = albums.list(of: downloads.index, by: sort) { DownloadHierarchy.albums(in: $0, sort: $1) }
            LazyVStack(spacing: 0) {
                ForEach(albums) { album in
                    DownloadsAlbumRow(album: album) {
                        path.append(.album(id: album.id, title: album.title, subtitle: album.subtitle,
                                           playlistID: nil, artistID: nil))
                    }
                }
            }
        case .artists:
            let artists = artists.list(of: downloads.index, by: sort) { DownloadHierarchy.artists(in: $0, sort: $1) }
            LazyVStack(spacing: 0) {
                ForEach(artists) { artist in
                    DownloadsArtistRow(artist: artist) {
                        path.append(.artist(id: artist.id, name: artist.name, playlistID: nil))
                    }
                }
            }
        case .playlists:
            let playlists = playlists.list(of: downloads.index, by: sort) {
                DownloadHierarchy.items(in: $0, kind: .playlist, sort: $1)
            }
            LazyVStack(spacing: 0) {
                ForEach(playlists) { item in
                    DownloadRow(item: item, onOpen: openAction(for: item))
                }
            }
        }
    }

    private func openAction(for item: DownloadItem) -> (() -> Void)? {
        switch item.kind {
        case .playlist:
            return { path.append(.playlist(id: item.id, title: item.title)) }
        case .topSongs:
            return { path.append(.topSongs(id: item.id, title: item.title)) }
        case .album:
            return { path.append(.album(id: item.id, title: item.title, subtitle: item.subtitle,
                                        playlistID: nil, artistID: nil)) }
        case .song:
            return nil
        }
    }

    private func revealFolder() { NSWorkspace.shared.open(DownloadFolder.current) }
}
