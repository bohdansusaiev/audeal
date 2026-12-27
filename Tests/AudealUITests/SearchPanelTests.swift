import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

/// The search panel under the field, on Home and Explore.
extension WindowTests {
    @Test func searchPanelStandsOnTheFieldsLines() async throws {
        try await TestWindow.with(Self.small) { audeal in
            for page in ["home", "explore"] {
                audeal.account.searches.removeAll()
                audeal.account.searches.add("queen live")
                try await audeal.open(page)
                try await audeal.type("queen")
                let elements = try await audeal.elements
                let clear = try elements.control("Clear Search").frame, remove = try elements.control("Remove queen live").frame
                #expect(abs(clear.midX - remove.midX) < 0.5, "\(page): the ×s are one above the other")
                #expect(clear.size == remove.size)
                // The text of the row starts after the panel's side, a cover and the gap: so does the field's.
                let row = try elements.control("queen live").frame, field = try #require(audeal.searchField)
                let text = audeal.window.convertToScreen(field.convert(field.bounds, to: nil)).minX + SearchField.textInset
                #expect(abs(row.minX - 8 + SearchPanel.inset + SearchPanel.picture + SearchPanel.gap - text) < 0.5, "\(page)")
                #expect(row.minY < clear.minY, "the list is under the field")
            }
        }
    }

    /// The first row is the best match, ↓ and Return open it, and Escape closes the list before it empties the field.
    @Test func searchPanelAnswersToTheKeys() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("home")
            try await audeal.type("marsh")
            let labels = try await audeal.elements.all.map(\.label)
            let best = try #require(labels.firstIndex(of: "Best match"))
            #expect(labels[best + 1].hasPrefix("Marsh,"))
            try await audeal.press(key: #selector(NSResponder.cancelOperation(_:)))
            #expect(try await !audeal.elements.all.contains { $0.label == "Best match" })
            #expect(audeal.searchField?.stringValue == "marsh")
            try await audeal.press(key: #selector(NSResponder.cancelOperation(_:)))
            #expect(audeal.searchField?.stringValue.isEmpty == true)

            try await audeal.type("marsh")
            try await audeal.press(key: #selector(NSResponder.moveDown(_:)))
            try await audeal.press(key: #selector(NSResponder.insertNewline(_:)))
            #expect(audeal.account.searches.all.first?.name == "Marsh", "opened, not searched for")
            #expect(try await !audeal.elements.all.contains { $0.label == "Best match" })
        }
    }

    /// Explore's field searches as Home's does, and the results are Home's.
    @Test func exploreSearchesToo() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("explore")
            try await audeal.pressFind()
            _ = try await audeal.pageElements.control("See all")   // Explore's, still there
            try await audeal.type("queen")
            (audeal.searchField?.target as? SearchField.Editor)?.submit(NSTextField())
            try await audeal.settle()
            _ = try await audeal.pageElements.control("Queen, Artist")
            #expect(audeal.searchField?.stringValue == "queen")
        }
    }

    /// A click anywhere else in the window closes the search, as in Music: only one on the page did. It does its own job too.
    @Test func aClickOutsideClosesTheSearch() async throws {
        try await TestWindow.with(Self.small) { audeal in
            audeal.looksLikeTheApp()
            looksActive()
            // On the screen, or SwiftUI passes clicks over; seen by nobody.
            audeal.window.alphaValue = 0
            audeal.window.orderBack(nil)
            try await audeal.press("Song 1", on: "songs")
            try await audeal.open("home")
            let window = audeal.window.frame
            @MainActor func middle(_ name: String) async throws -> NSPoint {
                let frame = try await audeal.elements.control(name).frame
                return NSPoint(x: frame.midX - window.minX, y: frame.midY - window.minY)
            }
            let account = try await middle("Account")
            // In a small bar, as on a small screen, there's no Shuffle.
            let hasShuffle = try await audeal.elements.all.contains { $0.label == "Shuffle" }
            let button = try await middle(hasShuffle ? "Shuffle" : "Previous")
            let places = [("the sidebar, under its rows", NSPoint(x: account.x, y: account.y + 60)),
                          ("the sidebar, above its rows", NSPoint(x: 160, y: window.height - 5)),
                          ("the player, between its buttons", NSPoint(x: button.x - (hasShuffle ? 40 : 24), y: button.y))]
            for (name, place) in places {
                try await audeal.type("song")
                #expect(try await isSearching(audeal), "\(name): it opened")
                try await audeal.clickHeardBySearch(place, sends: name != "the sidebar, above its rows")
                #expect(try await !isSearching(audeal), "\(name)")
                #expect(audeal.searchField?.currentEditor() == nil, "\(name): the cursor's still in the field")
            }
            try await audeal.type("song")
            try await audeal.clickHeardBySearch(try await middle("Explore"))
            #expect(try await audeal.pageElements.all.contains { $0.role == "Heading" && $0.label == "Explore" })
            #expect(try await !isSearching(audeal))
        }
    }

    /// One in it doesn't: the rows are there for a click.
    @Test func aClickInTheSearchKeepsIt() async throws {
        try await TestWindow.with(Self.small) { audeal in
            audeal.looksLikeTheApp()
            try await audeal.open("home")
            try await audeal.type("song")
            let field = try #require(audeal.searchField), frame = field.convert(field.bounds, to: nil)
            try await audeal.clickHeardBySearch(NSPoint(x: frame.midX, y: frame.minY - 24))   // the first heading
            #expect(try await isSearching(audeal))
        }
    }

    private func isSearching(_ audeal: TestWindow) async throws -> Bool {
        try await audeal.elements.all.contains { $0.label == "Search suggestions" }
    }
}
