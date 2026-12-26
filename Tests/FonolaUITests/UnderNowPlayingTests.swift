import AppKit
import Testing
@testable import TestSupport
@testable import Fonola

/// Now Playing covers the page: the keys that move the page don't reach it there.
extension WindowTests {
    /// ⌘F closes it, and the cursor is in the search field: on Home, where one is on the page already, and elsewhere.
    @Test(arguments: ["home", "liked"], [false, true])
    func findLeavesNowPlaying(page: String, animates: Bool) async throws {
        try await TestWindow.with(Self.small, animates: animates) { fonola in
            try await fonola.press("Song 1", on: "songs")
            try await fonola.open(page)
            try await fonola.ask(["nowPlaying": true])
            #expect(try await fonola.elements.all.contains { $0.label == "Track Info" })
            try await fonola.pressFind()
            #expect(try await !fonola.elements.all.contains { $0.label == "Track Info" }, "Now Playing is closed")
            #expect(fonola.window.firstResponder is NSText, "ready to type")
            // Closed any other way, the page has the focus again: Space plays.
            try await fonola.ask(["nowPlaying": true])
            try await fonola.ask(["nowPlaying": false])
            #expect(!(fonola.window.firstResponder is NSText))
        }
    }

    @Test func backAndForwardStayPutUnderNowPlaying() async throws {
        try await TestWindow.with(Self.small) { fonola in
            for page in ["albums", "songs", "liked"] { try await fonola.open(page) }
            try await fonola.goBack()
            for go in [fonola.goBack, fonola.goForward] {
                try await fonola.ask(["nowPlaying": true])
                try await go()
                try await fonola.ask(["nowPlaying": false])
                #expect(try await fonola.title == "Songs")
            }
            try await fonola.goBack()
            #expect(try await fonola.title == "Albums")
        }
    }

    @Test(arguments: PlayerStyle.allCases) func upNextsKeyWaitsForNowPlaying(style: PlayerStyle) async throws {
        try await TestWindow.with(Self.small, player: style) { fonola in
            try await fonola.press("Song 1", on: "songs")
            @MainActor func press() async throws {
                let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .option],
                                           timestamp: 0, windowNumber: fonola.window.windowNumber, context: nil,
                                           characters: "u", charactersIgnoringModifiers: "u", isARepeat: false, keyCode: 32)
                _ = fonola.window.performKeyEquivalent(with: try #require(key))
                try await fonola.settle()
            }
            let isOpen = { try await fonola.elements.all.contains { $0.label == "Crossfade" } }
            try await fonola.ask(["nowPlaying": true])
            try await press()
            try await fonola.ask(["nowPlaying": false])
            #expect(try await !isOpen(), "not opened under Now Playing")
            try await press()
            #expect(try await isOpen())
        }
    }
}
