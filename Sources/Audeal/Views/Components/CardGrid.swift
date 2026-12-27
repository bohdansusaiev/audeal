import SwiftUI

/// A panel at the window's side coming or going: the page's two widths, and how far it is between them.
struct PageGlide: Equatable {
    /// The page's column without the panel, and beside it.
    var wide: CGFloat, narrow: CGFloat
    /// 0 without the panel, 1 beside it.
    var share: CGFloat
    /// The page is on its way to the narrower.
    var narrows = true

    func between(_ wide: CGFloat, _ narrow: CGFloat) -> CGFloat { wide + (narrow - wide) * share }
}

extension EnvironmentValues {
    /// Set only while the panel moves.
    @Entry var pageGlide: PageGlide?
    /// What the panels take of the window at either side, at this moment (`PageRoom`).
    @Entry var pageRoom = EdgeInsets()
}

/// Gives the page the room between the panels, a little more or less each frame while one moves. The page itself
/// isn't animated: it's laid out for the room it has, so its words and covers stay together.
struct PageRoom: ViewModifier, @MainActor Animatable {
    /// The room taken at either side.
    var leading: CGFloat, trailing: CGFloat
    /// The two on their way: where the page ends up, and where it was.
    let target: [CGFloat], last: [CGFloat]
    let windowWidth: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(leading, trailing) }
        set { (leading, trailing) = (newValue.first, newValue.second) }
    }

    /// The page's own 4 pt each side, and its content's.
    private static let insets: CGFloat = 16

    static func glide(from last: [CGFloat], to target: [CGFloat], now: CGFloat, windowWidth: CGFloat) -> PageGlide? {
        let ends = [last, target].map { $0.reduce(0, +) }
        guard ends[0] != ends[1], abs(now - ends[1]) > 0.1 else { return nil }
        let least = min(ends[0], ends[1]), most = max(ends[0], ends[1])
        return PageGlide(wide: windowWidth - least - insets, narrow: windowWidth - most - insets,
                         share: min(1, max(0, (now - least) / (most - least))), narrows: ends[1] > ends[0])
    }

    func body(content: Content) -> some View {
        content
            .environment(\.pageGlide, Self.glide(from: last, to: target, now: leading + trailing,
                                                 windowWidth: windowWidth))
            .environment(\.pageRoom, EdgeInsets(top: 0, leading: leading, bottom: 0, trailing: trailing))
            .padding(.leading, leading)
            .padding(.trailing, trailing)
            .transaction(value: target) { $0.animation = nil }
    }
}

/// The page's scroll view runs on under the sidebar and Up Next to the window's edges, its content staying between
/// them (pageMargins): the blur macOS draws under the top bar spans a scroll view.
struct RunsUnderPanels: ViewModifier {
    @Environment(\.pageRoom) private var room

    func body(content: Content) -> some View {
        let start = 4 + room.leading, end = 4 + room.trailing
        content
            .contentMargins(.leading, start, for: .scrollContent)
            .contentMargins(.trailing, end, for: .scrollContent)
            .environment(\.pageMargins, EdgeInsets(top: 0, leading: start, bottom: 0, trailing: end))
            .padding(.leading, -start)
            .padding(.trailing, -end)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .holdsWhileZooming(sides: room.leading + room.trailing)
    }
}

/// Where a card goes while a panel moves. It keeps its place in its row and grows or shrinks a little; what no longer
/// fits a single row slides out under the panel, and in a grid a card with another place fades over to it.
struct CardGlide {
    /// Across the grid as it's laid out at this moment.
    let columns: Int, width: CGFloat
    private let glide: PageGlide, across: (wide: Int, narrow: Int), isOneRow: Bool

    init(_ glide: PageGlide, across count: (CGFloat) -> Int, isOneRow: Bool, spacing: CGFloat) {
        let wide = max(1, count(glide.wide)), narrow = max(1, count(glide.narrow))
        func card(_ room: CGFloat, _ n: Int) -> CGFloat { max(1, (room - spacing * CGFloat(n - 1)) / CGFloat(n)) }
        width = glide.between(card(glide.wide, wide), card(glide.narrow, narrow))
        columns = isOneRow ? max(wide, narrow) : glide.share < 0.5 ? wide : narrow
        (self.glide, across, self.isOneRow) = (glide, (wide, narrow), isOneRow)
    }

    private func movesOn(_ n: Int) -> Bool { across.wide != across.narrow && n >= min(across.wide, across.narrow) }

    func opacity(_ n: Int) -> Double {
        if isOneRow { return n < across.narrow ? 1 : min(1, 4 - 4 * glide.share) }
        return movesOn(n) ? abs(1 - 2 * glide.share) : 1
    }
}

/// Cards in rows across the page. All the pages' grids are this one, so that they move alike with Up Next and the
/// sidebar.
struct CardGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    /// Cards across; nil goes by the width, one per 160 pt.
    var columns: Int?
    /// Cards across a page this wide, where `columns` is given.
    var across: (CGFloat) -> Int = { ShelfView.columns(across: $0) }
    /// A shelf: only as many as go in one row.
    var isOneRow = false
    var spacing: CGFloat = 18
    var rowSpacing: CGFloat = 18
    @ViewBuilder let cell: (Item) -> Cell
    @Environment(\.pageGlide) private var pageGlide

    private static var least: CGFloat { 142 }

    var body: some View {
        let count = columns == nil ? { Int(($0 + spacing) / (Self.least + spacing)) } : across
        let glide = pageGlide.map { CardGlide($0, across: count, isOneRow: isOneRow, spacing: spacing) }
        let shown = isOneRow ? Array(items.prefix(glide?.columns ?? columns ?? items.count)) : items
        LazyVGrid(columns: gridItems(glide), alignment: .leading, spacing: rowSpacing) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { n, item in
                cell(item).opacity(glide?.opacity(n) ?? 1)
            }
        }
    }

    private func gridItems(_ glide: CardGlide?) -> [GridItem] {
        if let glide {
            return Array(repeating: GridItem(.fixed(glide.width), spacing: spacing, alignment: .top),
                         count: glide.columns)
        }
        guard let columns else { return [GridItem(.adaptive(minimum: Self.least), spacing: spacing, alignment: .top)] }
        return Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columns)
    }
}
