import SwiftUI

/// A soft filled chip that brightens under the pointer and dips a little when pressed.
struct ChipButtonStyle: ButtonStyle {
    let cornerRadius: CGFloat
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(hovering ? AnyShapeStyle(.fill.secondary) : AnyShapeStyle(.fill.tertiary),
                        in: .rect(cornerRadius: cornerRadius))
            .contentShape(.rect(cornerRadius: cornerRadius))
            .pointingHand()
            .scaleEffect(configuration.isPressed ? Press.shrink : 1)
            .animation(.click, value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}
