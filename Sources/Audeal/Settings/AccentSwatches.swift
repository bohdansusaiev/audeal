import SwiftUI

/// The accent colors as System Settings shows them: dots, System first as a rainbow.
struct AccentSwatches: View {
    @Binding var selection: AccentChoice

    var body: some View {
        HStack(spacing: 8) {
            ForEach(AccentChoice.allCases) { choice in
                Button { selection = choice } label: {
                    Circle()
                        .fill(choice.color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(AngularGradient(
                            colors: [.red, .orange, .yellow, .green, .blue, .purple, .red], center: .center)))
                        .frame(width: 16, height: 16)
                        .overlay {
                            if selection == choice { Circle().fill(OnAccent()).frame(width: 6, height: 6) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.name)
                .accessibilityAddTraits(selection == choice ? .isSelected : [])
            }
        }
    }
}
