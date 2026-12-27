import SwiftUI

/// Tabs on a cover, in every player: white words in a glassy capsule, the chosen one's on a lighter one. Not a
/// segmented control, whose dark words on a dim block are hard to read there.
struct CoverTabs<Tab: Hashable & Identifiable>: View {
    let tabs: [Tab]
    /// Nil while none of them shows.
    let chosen: Tab?
    var isSmall = false
    let title: (Tab) -> LocalizedStringKey
    let choose: (Tab) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { tab in
                let selected = tab == chosen
                Button { choose(tab) } label: {
                    // As wide chosen as not, or the others would move over each time.
                    Text(title(tab)).fontWeight(.semibold).hidden()
                        .overlay { Text(title(tab)).fontWeight(selected ? .semibold : .medium).fixedSize() }
                        .font(.system(size: isSmall ? 12 : 13))
                        .foregroundStyle(selected ? .white : .white.opacity(0.75))
                        .padding(.horizontal, isSmall ? 10 : 12)
                        .padding(.vertical, isSmall ? 4 : 6)
                        .background(selected ? .white.opacity(0.22) : .clear, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.fading)
                .pointingHand()
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .lineLimit(1)
        .padding(3)
        .background(.white.opacity(0.1), in: .capsule)
        .accessibilityElement(children: .contain)
        .geometryGroup()   // they move over for a panel as one: the word clicked went ahead of the others
    }
}
