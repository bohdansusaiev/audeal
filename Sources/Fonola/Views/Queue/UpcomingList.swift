import SwiftUI
import YTMKit

/// The songs after the playing one. Offsets here start after it; the queue's start at its top. A row drags to a new
/// place among them, or out onto a sidebar playlist. (A List's rows wouldn't lift off with a drag of their own.)
struct UpcomingList: View {
    /// A QueueRow's: its 34 pt cover and padding. One height, so the pointer's height says which gap it's over.
    static let rowHeight: CGFloat = 48
    /// Whether something is above what shows, for the line under what's over the list.
    @Binding var isScrolled: Bool
    @Environment(Player.self) private var player
    /// The gap a dragged row is over.
    @State private var gap: Int?
    @State private var anchor = ListAnchor()
    @State private var position = ScrollPosition()
    nonisolated private static let space = "up-next"

    private struct Playing: Equatable {
        let index: Int?
        /// Another one is another queue: it opens at its start, wherever the last one was read.
        let first: QueueItem.ID?
    }

    init(isScrolled: Binding<Bool> = .constant(false)) { _isScrolled = isScrolled }

    var body: some View {
        let currentIndex = player.index ?? 0
        // ponytail: the last 50 played, as below; more if anyone scrolls back for them.
        let previous = Array(player.queue.enumerated().prefix(currentIndex).suffix(50))
        let base = (player.index ?? -1) + 1
        // ponytail: the next 200, so a whole library played as one queue stays quick to show and
        // reorder; more if anyone wants to reorder further down.
        let upcoming = Array(player.queue.enumerated().dropFirst(base).prefix(200))
        let more = player.queue.count - base - upcoming.count
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !previous.isEmpty {
                        Text("History")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(EdgeInsets(top: 6, leading: 8, bottom: 2, trailing: 8))
                        LazyVStack(spacing: 0) {
                            ForEach(previous, id: \.element.id) { i, item in
                                Button { player.start(i) } label: {
                                    QueueRow(item: item, showsHandle: false)
                                        .opacity(0.6)
                                }
                                .buttonStyle(.fading)
                                .focusEffectDisabled()
                                .contextMenu { SongMenu(track: Track(item)) }
                            }
                        }
                    }
                    if !upcoming.isEmpty {
                        if !previous.isEmpty {   // seen by scrolling back: the list opens under it
                            Text("Next")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(EdgeInsets(top: 12, leading: 8, bottom: 4, trailing: 8))
                                .accessibilityAddTraits(.isHeader)
                        }
                        Color.clear.frame(height: 4).id("up-next-anchor")
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).minY } action: {
                                anchor.top = $0
                            }
                    }
                    LazyVStack(spacing: 0) {
                        ForEach(upcoming, id: \.element.id) { i, item in
                            Button { player.start(i) } label: {
                                QueueRow(item: item, showsHandle: true)
                            }
                            .buttonStyle(.fading)
                            .focusEffectDisabled()
                            .songDrag(queued: item.id) { [Track(item)] }
                            .contextMenu {
                                Button("Remove from Queue", role: .destructive) { player.remove(atOffsets: [i]) }
                                Divider()
                                SongMenu(track: Track(item), showsAddToQueue: false, showsRating: false)
                            }
                        }
                    }
                    .contentShape(.rect)
                    .onDrop(of: [SongDrag.type], delegate: QueueRowDrop(
                        rowHeight: Self.rowHeight, rows: upcoming.count, gap: $gap
                    ) { id, gap in
                        guard let from = player.queue.firstIndex(where: { $0.id == id }) else { return }
                        player.move(fromOffsets: [from], toOffset: base + gap)
                    })
                    .overlay(alignment: .topLeading) {
                        if let gap {
                            Capsule()
                                .fill(.tint)
                                .frame(height: 3)
                                .offset(y: CGFloat(gap) * Self.rowHeight - 1.5)
                                .allowsHitTesting(false)
                        }
                    }
                    if more > 0 {
                        Text("and \(more) more")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .coordinateSpace(.named(Self.space))
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentOffset.y + $0.contentInsets.top > 1
            } action: { isScrolled = $1 }
            .onScrollGeometryChange(for: ListAnchor.Scroll.self, of: { ListAnchor.Scroll($0) }) { anchor.scroll = $1 }
            .overlay {
                if upcoming.isEmpty, previous.isEmpty, !player.queue.isEmpty {
                    ContentUnavailableView("Nothing next", systemImage: "list.bullet",
                                           description: Text("Songs you queue show up here."))
                }
            }
            .onAppear {
                if !upcoming.isEmpty { scroller.scrollTo("up-next-anchor", anchor: .top) }
            }
            .onChange(of: Playing(index: player.index, first: player.queue.first?.id)) { old, new in
                let follows = anchor.follows(isDragging: SongDrag.isMovingInQueue, isNewQueue: old.first != new.first)
                guard follows, !upcoming.isEmpty else {
                    // Said, or it goes up a row: SwiftUI makes up for the song that left this stack, not for its
                    // coming into the one above.
                    return position.scrollTo(y: anchor.scroll.offset)
                }
                withMotion(ListAnchor.motion) { scroller.scrollTo("up-next-anchor", anchor: .top) }
            }
        }
    }
}
