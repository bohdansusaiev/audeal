import SwiftUI

/// The app's rounded corners. A new shape takes one of these; capsules and circles need none.
enum Corner {
    /// A small cover, a mark on a picture, a little field.
    static let small: CGFloat = 5
    /// A cover on a card, and a box of its size.
    static let card: CGFloat = 8
    /// What's behind a row under the pointer, chosen or playing.
    static let row: CGFloat = 10
    /// A big picture, and a panel over the page.
    static let large: CGFloat = 14
    /// The floating player.
    static let bar: CGFloat = 20
}

/// Round buttons (`GlyphButtonStyle`).
enum GlyphSize {
    /// Inside a row or on a small cover.
    static let small: CGFloat = 24
    /// On a page, in a heading.
    static let medium: CGFloat = 28
    /// In the players and the title bar.
    static let large: CGFloat = 36
}

/// The four ways things move. What a person drags, a film (the tour) and what goes on by itself (lyrics, a wash of
/// colour) have times of their own.
extension Animation {
    /// Something shows or fades under the pointer.
    static let hover = Animation.easeOut(duration: 0.15)
    /// The answer to a click.
    static let click = Animation.snappy(duration: 0.25)
    /// A panel or a page opens or closes: no bounce.
    static let opening = Animation.smooth(duration: 0.4)
    /// Something turns over or pops out, as the volume does.
    static let pop = Animation.spring(duration: 0.38, bounce: 0.24)
}

/// What a click does to what it's on.
enum Press {
    /// A row, a card, a name or a heading fades to this.
    static let fade = 0.7
    /// A round button or a chip shrinks to this.
    static let shrink = 0.95
}

/// A row, a card or a name that's a button: as it is, faded while pressed.
struct FadingButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? Press.fade : isEnabled ? 1 : 0.5)
    }
}

extension ButtonStyle where Self == FadingButtonStyle {
    static var fading: FadingButtonStyle { FadingButtonStyle() }
}

extension View {
    /// Under a big picture on a page.
    func coverShadow() -> some View { shadow(color: .black.opacity(0.3), radius: 20, y: 16) }
}
