import SwiftUI

/// Where Up Next is scrolled to, for whether it goes along with the music: only from where it opened, the next song at
/// its top, never from where someone has scrolled to read. Not observed: scrolling draws nothing again.
@MainActor final class ListAnchor {
    /// How far down the list what plays next begins.
    var top: CGFloat = 0
    var scroll = Scroll(offset: 0, end: 0)
    /// Where it was left because a row was being dragged: from there it goes along with the next song.
    private var held: CGFloat?
    private var followed: ContinuousClock.Instant?

    /// How far it's scrolled down, and how far it can be.
    struct Scroll: Equatable {
        let offset: CGFloat
        let end: CGFloat

        init(offset: CGFloat, end: CGFloat) { (self.offset, self.end) = (offset, end) }

        init(_ list: ScrollGeometry) {
            let above = list.contentInsets.top
            offset = list.contentOffset.y + above
            end = list.contentSize.height + above + list.contentInsets.bottom - list.containerSize.height
        }
    }

    /// How long it takes to go along.
    static let motion = Animation.smooth(duration: 0.4)

    /// At the end, a list too short to bring its next song to the top is as near to it as it gets.
    var isThere: Bool { abs(scroll.offset - top) < 2 || (top > scroll.offset && scroll.offset > scroll.end - 2) }

    /// Asked as the song changes, before the list shows it: whether to bring the next one to the top.
    func follows(isDragging: Bool, isNewQueue: Bool = false, now: ContinuousClock.Instant = .now) -> Bool {
        // Skipping on, it's still on its way there.
        let isOnItsWay = followed.map { now - $0 < .milliseconds(700) } ?? false
        guard isThere || isOnItsWay || isNewQueue || held.map({ abs($0 - scroll.offset) < 2 }) == true else {
            held = nil
            return false
        }
        held = isDragging ? scroll.offset : nil
        if !isDragging { followed = now }
        return !isDragging
    }
}
