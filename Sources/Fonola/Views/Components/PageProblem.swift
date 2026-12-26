import SwiftUI

/// A page that couldn't load: what went wrong, and Try Again.
struct PageProblem: View {
    let title: LocalizedStringKey
    var symbol = "wifi.exclamationmark"
    let detail: String
    let retry: () async -> Void
    @State private var isTrying = false

    init(_ title: LocalizedStringKey, symbol: String = "wifi.exclamationmark", detail: String,
         retry: @escaping () async -> Void) {
        (self.title, self.symbol, self.detail, self.retry) = (title, symbol, detail, retry)
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(detail)
        } actions: {
            Button("Try Again") { Task { await tryAgain() } }
                .buttonStyle(.prominent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(isTrying)
        }
    }

    private func tryAgain() async {
        guard !isTrying else { return }
        isTrying = true
        await retry()
        isTrying = false
    }
}

/// A page of the account's own, while signed out: the way in is right here.
struct SignInNeeded: View {
    let detail: LocalizedStringKey
    var symbol = "person.crop.circle"
    @Environment(\.signIn) private var signIn

    init(_ detail: LocalizedStringKey, symbol: String = "person.crop.circle") {
        (self.detail, self.symbol) = (detail, symbol)
    }

    var body: some View {
        ContentUnavailableView {
            Label("Your library is waiting", systemImage: symbol)
        } description: {
            Text(detail)
        } actions: {
            Button("Sign In…") { signIn?.wrappedValue = .before }
                .buttonStyle(.prominent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
        }
    }
}
