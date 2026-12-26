import SwiftUI

/// "Sort by [Recently saved ⌃⌄]", at the end of a page's controls: its name, and macOS's pop-up button.
struct PageMenu: View {
    let title: LocalizedStringResource
    let choices: [String]
    let picked: Int?
    let pick: (Int) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .fixedSize()
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)   // the button's own label says it
            PopUpMenu(label: String(localized: title), choices: choices, picked: picked, pick: pick)
                .fixedSize()
        }
    }
}
