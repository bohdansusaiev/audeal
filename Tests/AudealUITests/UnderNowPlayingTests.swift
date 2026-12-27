import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

/// Now Playing covers the page: the keys that move the page don't reach it there.
extension WindowTests {
    /// ⌘F closes it, and the cursor is in the search field: on Home, where one is on the page already, and elsewhere.
    @Test(arguments: ["home", "liked"], [false, true])
    func findLeavesNowPlaying(page: String, animates: Bool) async throws {
        try await TestWindow.with(Self.small, animates: animates) { audeal in
            try await audeal.press("Song 1", on: "songs")
            try await audeal.open(page)
            try await audeal.ask(["nowPlaying": true])
            #expect(try await audeal.elements.all.contains { $0.label == "Song Info" })
            try await audeal.pressFind()
            #expect(try await !audeal.elements.all.contains { $0.label == "Song Info" }, "Now Playing is closed")
            #expect(audeal.window.firstResponder is NSText, "ready to type")
            // Closed any other way, the page has the focus again: Space plays.
            try await audeal.ask(["nowPlaying": true])
            try await audeal.ask(["nowPlaying": false])
            #expect(!(audeal.window.firstResponder is NSText))
        }
    }

    @Test func backAndForwardStayPutUnderNowPlaying() async throws {
        try await TestWindow.with(Self.small) { audeal in
            for page in ["albums", "songs", "liked"] { try await audeal.open(page) }
            try await audeal.goBack()
            for go in [audeal.goBack, audeal.goForward] {
                try await audeal.ask(["nowPlaying": true])
                try await go()
                try await audeal.ask(["nowPlaying": false])
                #expect(try await audeal.title == "Songs")
            }
            try await audeal.goBack()
            #expect(try await audeal.title == "Albums")
        }
    }

    @Test(arguments: PlayerStyle.allCases) func upNextsKeyWaitsForNowPlaying(style: PlayerStyle) async throws {
        try await TestWindow.with(Self.small, player: style) { audeal in
            try await audeal.press("Song 1", on: "songs")
            @MainActor func press() async throws {
                let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .option],
                                           timestamp: 0, windowNumber: audeal.window.windowNumber, context: nil,
                                           characters: "u", charactersIgnoringModifiers: "u", isARepeat: false, keyCode: 32)
                _ = audeal.window.performKeyEquivalent(with: try #require(key))
                try await audeal.settle()
            }
            let isOpen = { try await audeal.elements.all.contains { $0.label == "Crossfade" } }
            try await audeal.ask(["nowPlaying": true])
            try await press()
            try await audeal.ask(["nowPlaying": false])
            #expect(try await !isOpen(), "not opened under Now Playing")
            try await press()
            #expect(try await isOpen())
        }
    }
}
