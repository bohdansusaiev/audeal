import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    /// At the window's side from its top, the player ending where it begins, wherever the player is.
    @Test(arguments: PlayerStyle.allCases) func upNextStandsAtTheWindowsEdge(style: PlayerStyle) async throws {
        try await TestWindow.with(Self.small, player: style) { audeal in
            audeal.looksLikeTheApp()
            try await audeal.open("liked")
            try await audeal.press("Song 5", on: "liked")
            try await audeal.ask(["upNext": true])
            let window = audeal.window.frame, inset = WindowChrome.sidebarInset
            let autoplay = try await audeal.elements.control("Autoplay").frame
            let crossfade = try await audeal.elements.control("Crossfade").frame
            #expect(abs(crossfade.maxX - (window.maxX - inset - 12)) < 1)
            #expect(abs(window.maxY - autoplay.midY - WindowChrome.buttonsLine) < 1, "in line with the window's buttons")
            #expect(abs(autoplay.width - crossfade.width) < 1 && autoplay.midY == crossfade.midY)
            #expect(try await audeal.elements.control("Volume").frame.maxX < autoplay.minX)
            // Every player has a button for it, which closes it too.
            try await audeal.press("Up Next")
            #expect(try await !audeal.elements.all.contains { $0.label == "Crossfade" })
        }
    }

    /// The search's scopes were wider than the page in a narrow window: they pushed the field's × under the panel.
    @Test func searchEndsAtUpNext() async throws {
        for width in [980.0, 1300] {
            try await TestWindow.with(Self.small, size: NSSize(width: width, height: 800), player: .sidebar) { audeal in
                try await audeal.open("liked")   // Liked Songs is a scope too then
                try await audeal.ask(["upNext": true])
                try await audeal.pressFind()
                try await audeal.ask(["query": "song"])
                let clear = try await audeal.elements.control("Clear Search").frame
                let autoplay = try await audeal.elements.control("Autoplay").frame
                #expect(clear.maxX < autoplay.minX, "\(width): \(clear), \(autoplay)")
            }
        }
    }

    /// What to look for and where are one row, the menu at its end, also where the kinds have no room and scroll.
    @Test func searchFiltersAreOneRow() async throws {
        for width in [980.0, 1300] {
            try await TestWindow.with(Self.small, size: NSSize(width: width, height: 800), player: .sidebar) { audeal in
                try await audeal.ask(["upNext": true])
                try await audeal.ask(["query": "song"])
                let menu = try await audeal.elements.control("Search in").frame
                let all = try await audeal.elements.control("All").frame
                let clear = try await audeal.elements.control("Clear Search").frame
                let autoplay = try await audeal.elements.control("Autoplay").frame
                #expect(abs(menu.midY - all.midY) < 2, "\(width): \(menu), \(all)")
                #expect(menu.minX > all.maxX && menu.maxX > clear.minX && menu.maxX < autoplay.minX, "\(width): \(menu)")
            }
        }
    }

    /// Its switches and Clear do what they say.
    @Test func upNextsSwitchesAndClear() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("liked")
            try await audeal.press("Song 5", on: "liked")
            try await audeal.ask(["upNext": true])
            let player = audeal.player, wasOn = player.autoplay
            #expect(!player.settings.enabled)
            try await audeal.press("Crossfade")
            #expect(player.settings.enabled)
            try await audeal.press("Autoplay")
            #expect(player.autoplay != wasOn)
            player.autoplay = false
            #expect(player.queue.count > (player.index ?? 0) + 1)
            try await audeal.press("Clear")
            #expect(player.queue.count == (player.index ?? 0) + 1)
        }
    }
}
