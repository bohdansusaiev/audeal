import SwiftUI
import YTMKit

/// What a row of a page's list measures, a song's most of all: the same on every page. Up Next's are smaller.
enum RowSize {
    static let cover: CGFloat = 40
    static let height: CGFloat = 52
    /// From the row's edge to its cover.
    static let inset: CGFloat = 8
    static let spacing: CGFloat = 12
}

extension View {
    /// A list's row: its height, and what's behind it under the pointer or while its song plays.
    func rowLook(isPlaying: Bool = false) -> some View {
        padding(.horizontal, RowSize.inset)
            .frame(height: RowSize.height)
            .contentShape(.rect)
            .modifier(RowHighlight(isPlaying: isPlaying))
    }

    /// A song's name: in the accent while it's the one playing, dark or light enough to read on its row.
    func playingName(_ isCurrent: Bool, else style: some ShapeStyle = .primary) -> some View {
        modifier(PlayingName(isCurrent: isCurrent, style: AnyShapeStyle(style)))
    }
}

private struct PlayingName: ViewModifier {
    let isCurrent: Bool
    let style: AnyShapeStyle
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("accent") private var accent = AccentChoice.standard

    func body(content: Content) -> some View {
        content.foregroundStyle(isCurrent ? AnyShapeStyle(accent.accessibleText(for: colorScheme)) : style)
    }
}

/// A song's cover in a row, with the bars over it while it plays.
struct RowCover: View {
    let url: URL?
    var isCurrent = false
    @Environment(Player.self) private var player

    var body: some View {
        ArtworkView(url: url, size: .row)
            .frame(width: RowSize.cover, height: RowSize.cover)
            .playingBars(isCurrent, isPlaying: player.isPlaying)
            .clipShape(.rect(cornerRadius: Corner.small))
    }
}

struct ExplicitMark: View {
    var body: some View {
        Image(systemName: "e.square.fill").foregroundStyle(.secondary).accessibilityLabel("Explicit")
    }
}

extension EnvironmentValues {
    /// The row's "…" shows at its end.
    @Entry var showsRowMore = false
}

/// What a row says at its end, its length most often. It gives way to the "…" under the pointer.
struct RowEnd<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.showsRowMore) private var showsMore

    var body: some View {
        content
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .opacity(showsMore ? 0 : 1)
            .frame(minWidth: 34, alignment: .trailing)
    }
}

/// A row that opens a page says so at its end.
struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
    }
}

/// A song's menu behind a "…" at its row's end, under the pointer.
struct RowMore<Items: View>: ViewModifier {
    @ViewBuilder let menu: Items
    @State private var hovering = false
    /// It stays once shown: its menu can be open with the pointer gone from the row.
    @State private var wasHovered = false

    func body(content: Content) -> some View {
        content
            .environment(\.showsRowMore, hovering)
            .overlay(alignment: .trailing) {
                if wasHovered {
                    MoreMenu { menu }
                        .opacity(hovering ? 1 : 0)
                        .padding(.trailing, RowSize.inset)
                }
            }
            .onRestingHover {
                hovering = $0
                if $0 { wasHovered = true }
            }
    }
}

/// The "…" itself, as in a playlist's rows.
struct MoreMenu<Items: View>: View {
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: { Label("More", systemImage: "ellipsis") }
            .labelStyle(.iconOnly)
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .pointingHand()
            .menuIndicator(.hidden)
            .foregroundStyle(.secondary)
            .frame(width: 24)
    }
}
