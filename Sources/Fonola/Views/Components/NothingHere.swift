import SwiftUI

/// A page with nothing in it yet: the resting capybara, what's missing, and how it gets here.
struct NothingHere<Actions: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey?
    let actions: Actions

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, @ViewBuilder actions: () -> Actions) {
        (self.title, self.detail, self.actions) = (title, detail, actions())
    }

    var body: some View {
        ContentUnavailableView {
            Label { Text(title) } icon: { RestingCapybara().frame(width: 168, height: 126) }
        } description: {
            if let detail { Text(detail) }
        } actions: {
            actions
        }
    }
}

extension NothingHere where Actions == EmptyView {
    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil) {
        self.init(title, detail: detail) { EmptyView() }
    }
}
