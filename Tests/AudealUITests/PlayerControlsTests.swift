import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    private func playing(_ style: PlayerStyle = .bar, animates: Bool = false,
                         _ body: (TestWindow) async throws -> Void) async throws {
        try await TestWindow.with(Self.small, scrollBars: .overlay, animates: animates, player: style) { audeal in
            let songs = (1...3).map { QueueItem(videoID: "song\($0)", title: "Song \($0)", artist: "Artist") }
            audeal.player.restore(SavedQueue(items: songs, index: 0, position: 10, source: nil))
            try await audeal.settle()
            try await body(audeal)
        }
    }

    /// A thumbs down says what's thought of a song, not to stop it.
    @Test func aDislikedSongPlaysOn() async throws {
        try await playing { audeal in
            try await audeal.press("Dislike")
            #expect(audeal.account.dislikedIDs == ["song1"])
            #expect(audeal.player.current?.videoID == "song1")
        }
    }

    /// In every player: the button opens the slider over itself, and the slider's own speaker closes it.
    @Test(arguments: PlayerStyle.allCases) func theVolumeOpensOverItsButton(style: PlayerStyle) async throws {
        try await playing(style) { audeal in
            try await volumeOpensOverItsButton(audeal)
        }
    }

    private func volumeOpensOverItsButton(_ audeal: TestWindow) async throws {
        let button = try await audeal.elements.control("Volume").frame
        try await audeal.press("Volume")
        let speaker = try await audeal.elements.control("Close Volume").frame
        #expect(abs(speaker.midX - button.midX) < 1 && abs(speaker.midY - button.midY) < 1, "\(speaker) over \(button)")
        try await audeal.press("Close Volume")
        #expect(try await !audeal.elements.all.contains { $0.label == "Close Volume" })
    }

    /// The player at the top of the window is gone. Whoever had it, or never chose, has the floating bar; their other
    /// settings are as they left them, and what's saved stays for an older Audeal.
    @Test func theToolbarPlayerIsTheFloatingBarNow() async throws {
        try await playing(.sidebar) { audeal in
            let defaults = UserDefaults.standard
            defaults.set("green", forKey: "accent")
            for saved in ["toolbar", nil, "a newer one"] {
                defaults.set("sidebar", forKey: "playerStyle")
                try await audeal.settle()
                #expect(try await !hasFloatingBar(audeal))
                defaults.set(saved, forKey: "playerStyle")
                try await audeal.settle()
                #expect(try await hasFloatingBar(audeal), "\(saved ?? "nothing saved")")
                #expect(defaults.string(forKey: "playerStyle") == saved)
                #expect(defaults.string(forKey: "accent") == "green")
            }
        }
    }

    /// The sidebar's player has the essentials, the rest by a switch in Settings.
    @Test func theSidebarPlayersDetailsAreASetting() async throws {
        try await playing(.sidebar) { audeal in
            for detailed in [false, true, false] {
                UserDefaults.standard.set(detailed, forKey: SidebarPlayerCard.detailedKey)
                try await audeal.settle()
                let labels = try await audeal.elements.all.map(\.label)
                #expect(labels.count { $0 == "Volume" } == 1)
                #expect(labels.count { $0 == "Up Next" } == 1)
                for name in ["Lyrics", "Dislike"] { #expect(labels.contains(name) == detailed, "\(name)") }
            }
        }
    }

    /// The sidebar's player goes with the sidebar, hidden or for want of room. The floating bar has it meanwhile, its
    /// volume too, and there is never more than one.
    @Test(arguments: [false, true]) func aHiddenSidebarLeavesThePlayer(animates: Bool) async throws {
        try await playing(.sidebar, animates: animates) { audeal in
            #expect(try await !hasFloatingBar(audeal))
            try await audeal.ask(["sidebar": false])
            #expect(try await hasFloatingBar(audeal))
            try await volumeOpensOverItsButton(audeal)
            try await audeal.press("Show Sidebar")
            #expect(try await !hasFloatingBar(audeal))
            try await volumeOpensOverItsButton(audeal)
            try await audeal.resize(NSSize(width: 900, height: 800))
            #expect(try await hasFloatingBar(audeal))
        }
    }

    /// Whether the one player there is runs along the bottom, to the window's right half.
    private func hasFloatingBar(_ audeal: TestWindow) async throws -> Bool {
        let volumes = try await audeal.elements.all.filter { $0.role == "Button" && $0.label == "Volume" }
        #expect(volumes.count == 1)
        return try #require(volumes.first).frame.midX > audeal.window.frame.midX
    }
}
