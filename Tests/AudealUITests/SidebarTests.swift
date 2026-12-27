import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    /// Too narrow for both, the window keeps the page; the sidebar is back with the room, unless it was hidden by hand.
    @Test func theSidebarComesAndGoesWithTheWindowsWidth() async throws {
        let narrow = NSSize(width: 900, height: 700), wide = NSSize(width: 1280, height: 800)
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("albums")
            for _ in 0..<2 {
                try await audeal.resize(narrow)
                _ = try await audeal.elements.control("Show Sidebar")
                try await audeal.resize(wide)
                _ = try await audeal.elements.control("Liked Songs")
                #expect(try await !audeal.elements.all.contains { $0.label == "Show Sidebar" })
            }
            try await audeal.ask(["sidebar": false])   // View › Hide Sidebar
            try await audeal.resize(narrow)
            try await audeal.resize(wide)
            _ = try await audeal.elements.control("Show Sidebar")
        }
    }

    /// ⌘F opens Home with the cursor in its field; what a search from there finds shows under the same field, and
    /// Home's row, or the field's ⓧ, goes back to Home itself. Back goes to what was found.
    @Test func searchIsOnHome() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("explore")
            try await audeal.pressFind()
            #expect(audeal.window.firstResponder is NSText, "ready to type")
            _ = try await audeal.pageElements.control("Energize")   // Home's, still there
            for leave in ["Home", "Clear Search"] {
                try await audeal.ask(["query": "queen"])
                _ = try await audeal.pageElements.control("Queen, Artist")
                #expect(audeal.searchField?.stringValue == "queen")
                try await audeal.press(leave)
                #expect(try await !audeal.pageElements.all.contains { $0.label.hasPrefix("Queen, Artist") }, "\(leave)")
                _ = try await audeal.pageElements.control("Energize")
                #expect(audeal.searchField?.stringValue.isEmpty == true)
            }
            try await audeal.goBack()
            _ = try await audeal.pageElements.control("Queen, Artist")
        }
    }

    /// The recent searches hang under the empty field while the cursor's in it: what was opened from a search is among
    /// them. ↑, ↓, Return and Escape go through them; each can go.
    @Test func recentSearchesHangUnderTheField() async throws {
        try await TestWindow.with(Self.small) { audeal in
            let list = { try await audeal.elements.all.contains { $0.label == "Clear Recent Searches" } }
            try await audeal.open("home")
            audeal.account.searches.add("daft punk")
            try await audeal.settle()
            #expect(try await !list(), "Home opens without the cursor in the field")
            try await audeal.ask(["query": "queen"])
            try await audeal.pageElements.control("Queen, Artist").press()
            try await audeal.settle()
            #expect(audeal.account.searches.all.map(\.name) == ["Queen", "daft punk"])
            try await audeal.pressFind()
            #expect(try await list())

            let field = try #require(audeal.searchField)
            @MainActor func press(_ key: Selector) async throws {
                (field.currentEditor() as? NSTextView)?.doCommand(by: key)
                try await audeal.settle()
            }
            try await press(#selector(NSResponder.moveDown(_:)))
            try await press(#selector(NSResponder.moveDown(_:)))
            try await press(#selector(NSResponder.insertNewline(_:)))
            #expect(field.stringValue == "daft punk", "searched for again")
            #expect(try await !list())
            try await audeal.press("Clear Search")
            #expect(try await list(), "the field's empty again")
            try await audeal.press("Remove Queen")
            #expect(audeal.account.searches.all.map(\.name) == ["daft punk"])
            try await press(#selector(NSResponder.cancelOperation(_:)))
            #expect(try await !list())
            #expect(field.currentEditor() == nil, "Escape leaves the field")
            try await audeal.pressFind()
            try await audeal.press("Clear Recent Searches")
            #expect(audeal.account.searches.all.isEmpty)
            #expect(try await !list())
        }
    }

    /// ⌘F on Liked Songs looks there, until Home is left.
    @Test func searchLooksWhereItWasPressed() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("liked")
            try await audeal.pressFind()
            #expect(audeal.searchField?.placeholderString == "Search Liked Songs")
            try await audeal.press("Albums")
            try await audeal.press("Home")
            #expect(audeal.searchField?.placeholderString == "Songs, albums, artists")
        }
    }

    /// Folded, the playlists are out of the sidebar, their heading isn't, and the next launch remembers.
    @Test func thePlaylistsFoldAway() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("albums")
            _ = try await audeal.elements.control("Playlist 1")
            try await audeal.press("Hide Playlists")
            let folded = try await audeal.elements
            #expect(!folded.outline().contains { $0.contains("Playlist 1") || $0.contains("All Playlists") })
            #expect(UserDefaults.standard.object(forKey: "sidebarShowsPlaylists") as? Bool == false)
            try await audeal.press("Show Playlists")
            _ = try await audeal.elements.control("Playlist 1")
        }
    }

    /// Dragged wide in a narrow window, the sidebar stays where it is: the floating bar didn't fit beside it, and
    /// pushed everything off the left edge.
    @Test func aWideSidebarStaysInANarrowWindow() async throws {
        let size = NSSize(width: 981, height: 652)
        try await TestWindow.with(Self.small, size: size, player: .bar) { audeal in
            try await audeal.open("albums")
            for (width, upNext) in [(420.0, false), (420, true), (244, true), (300, false)] {
                UserDefaults.standard.set(width, forKey: "sidebarWidth")
                try await audeal.ask(["upNext": upNext])
                let window = audeal.window.frame
                if upNext {   // no room for both, and the bar between them: the sidebar steps aside until it goes
                    _ = try await audeal.elements.control("Show Sidebar")
                    let more = try await audeal.elements.control("Volume").frame
                    #expect(try await audeal.elements.control("Autoplay").frame.minX > more.maxX, "sidebar \(width)")
                    continue
                }
                let row = try await audeal.elements.control("Liked Songs").frame
                #expect(row.minX == window.minX + (WindowChrome.sidebarFloats ? 18 : 10), "sidebar \(width), Up Next \(upNext)")
                let next = try await audeal.elements.control("Next").frame
                let more = try await audeal.elements.control("Volume").frame
                #expect(next.minX > row.maxX && more.maxX < window.maxX, "sidebar \(width), Up Next \(upNext)")
            }
        }
    }
}
