import SwiftUI

/// The floating player's row: the song at the left, what plays it in the middle, the rest at the right. In a narrow
/// one Shuffle, Repeat and Lyrics are gone (they're in ⋯) and the rest stands together at the right, so that the
/// song's name keeps its room.
///
/// While a panel narrows the player, everything goes straight from its place in the wide one to its place in the
/// narrow one. Laid out anew for each width between, Play went one way and then back: centred, then beside the
/// buttons at the right.
struct BarRow: Layout {
    enum Part { case song, shuffle, steps, repeats, lyrics, extras }

    /// The two rows it's between: how much wider than this one each is, and whether it's folded.
    struct End: Equatable {
        var wider: CGFloat = 0
        var isFolded: Bool
    }

    var from: End, to: End
    /// 0 at `from`, 1 at `to`.
    var share: CGFloat

    var animatableData: CGFloat {
        get { share }
        set { share = newValue }
    }

    private static let spacing: CGFloat = 14, stepSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.replacingUnspecifiedDimensions().width, height: height)
    }

    /// None: asked for, each would lay the whole row out once more in every frame.
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? { nil }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? { nil }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = subviews.map { $0[BarPart.self] == .song ? 0 : $0.sizeThatFits(.unspecified).width }
        let parts = subviews.map { $0[BarPart.self] }
        let start = Self.places(parts, widths, in: bounds.width + from.wider, isFolded: from.isFolded)
        let end = Self.places(parts, widths, in: bounds.width + to.wider, isFolded: to.isFolded)
        for (n, subview) in subviews.enumerated() {
            let x = start.x[n] + (end.x[n] - start.x[n]) * share
            let room = start.songWidth + (end.songWidth - start.songWidth) * share
            subview.place(at: CGPoint(x: bounds.minX + x, y: bounds.midY), anchor: .leading,
                          proposal: parts[n] == .song ? ProposedViewSize(width: room, height: bounds.height)
                                                      : .unspecified)
        }
    }

    /// Each part's left edge in a row of that width, and the room for the song's name.
    static func places(_ parts: [Part], _ widths: [CGFloat], in width: CGFloat,
                       isFolded: Bool) -> (x: [CGFloat], songWidth: CGFloat) {
        func total(_ part: Part) -> CGFloat { zip(parts, widths).filter { $0.0 == part }.map(\.1).reduce(0, +) }
        let gap: CGFloat = width < 976 ? 6 : 14
        var x = [CGFloat](repeating: 0, count: parts.count)
        var edge = width
        for n in parts.indices.reversed() where parts[n] == .extras {
            x[n] = edge - widths[n]
            edge = x[n] - gap
        }
        let extras = edge + gap, lyrics = extras - total(.lyrics)
        let steps = total(.steps), shuffle = total(.shuffle), repeats = total(.repeats)
        let shuffleRoom = shuffle > 0 ? shuffle + stepSpacing : 0, repeatRoom = repeats > 0 ? repeats + stepSpacing : 0
        let stepsX = isFolded
            ? extras - spacing - steps
            : min((width - steps) / 2, lyrics - spacing - repeatRoom - steps)
        for n in parts.indices {
            switch parts[n] {
            case .song, .extras: break
            case .shuffle: x[n] = stepsX - shuffleRoom
            case .steps: x[n] = stepsX
            case .repeats: x[n] = stepsX + steps + stepSpacing
            case .lyrics: x[n] = lyrics
            }
        }
        return (x, max(0, stepsX - (isFolded ? 0 : shuffleRoom) - spacing))
    }
}

/// Which part of the player's row a view is (`BarRow`).
struct BarPart: LayoutValueKey {
    static let defaultValue = BarRow.Part.song
}
