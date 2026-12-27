import AppKit
import SwiftUI
import Testing
import YTMKit
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    /// Only the cover opened Now Playing in the floating bar and the sidebar's player: the name and the singer did nothing.
    @Test(arguments: PlayerStyle.allCases) func theSongsNameOpensNowPlaying(style: PlayerStyle) async throws {
        try await TestWindow.with(Self.small, player: style) { audeal in
            try await audeal.press("Song 1", on: "songs")
            let buttons = try await audeal.elements.all.filter { $0.role == "Button" }
            let name = try #require(buttons.last { $0.label.hasPrefix("Song 1, Artist 1") })
            name.press()
            try await audeal.settle()
            let shown = try await audeal.elements.all.map { $0.label }
            #expect(!shown.contains("Liked Songs"), "Now Playing covers the sidebar")
        }
    }

    /// A session that ended says so on a page of its own, with a way on, not in an alert.
    @Test func aSessionThatEndedAsksToSignInAgain() async throws {
        try await TestWindow.with(FakeYouTube.Library()) { audeal in
            audeal.account.fail("like a", YTMError.signedOut)
            let sheet = try await self.sheet(of: audeal)
            #expect(sheet.contains("Please sign in again"))
            #expect(sheet.contains("Not Now"))
        }
    }

    /// Any other problem still has its alert, and no sign-in sheet.
    @Test func anotherProblemDoesntAskToSignIn() async throws {
        try await TestWindow.with(FakeYouTube.Library()) { audeal in
            audeal.account.fail("like a", YTMError.http(status: 500, message: ""))
            let sheet = try await self.sheet(of: audeal)
            #expect(!sheet.contains("Please sign in again"))
        }
    }

    /// Opened for the first time with nobody signed in, Audeal says no account is needed; never again after that.
    @Test func theWelcomeShowsOnce() async throws {
        try await TestWindow.with(FakeYouTube.Library(), signedIn: false) { audeal in
            await audeal.account.restore()
            try await self.expect("Welcome to Audeal", in: audeal)
            #expect(UserDefaults.standard.bool(forKey: "welcomed"))
        }
        try await TestWindow.with(FakeYouTube.Library(), signedIn: false) { audeal in
            UserDefaults.standard.set(true, forKey: "welcomed")
            await audeal.account.restore()
            try await audeal.settle()
            #expect(audeal.window.attachedSheet == nil)
        }
    }

    /// ⌘Q did nothing while the tour was up: macOS doesn't quit an app with a sheet over its window, unless told to.
    @Test func theWelcomeLetsAudealQuit() async throws {
        try await TestWindow.with(FakeYouTube.Library(), signedIn: false) { audeal in
            await audeal.account.restore()
            try await self.expect("Welcome to Audeal", in: audeal)
            #expect(audeal.window.attachedSheet?.preventsApplicationTerminationWhenModal == false)
        }
    }

    /// The tour goes on to its last page and back; what's picked in it is Settings' own, and it leads to signing in.
    @Test func theTourLeadsToSigningIn() async throws {
        try await TestWindow.with(FakeYouTube.Library(), signedIn: false) { audeal in
            await audeal.account.restore()
            try await self.expect("YouTube Music on your Mac", in: audeal)
            try await self.press("Continue", in: audeal)
            try await self.expect("Find anything", in: audeal)
            try await self.press("Continue", in: audeal)
            try await self.expect("Keep it playing", in: audeal)
            try await self.press("Back", in: audeal)
            try await self.expect("Find anything", in: audeal)
            try await self.press("Continue", in: audeal)
            try await self.expect("Keep it playing", in: audeal)
            try await self.press("Continue", in: audeal)
            try await self.expect("Make it yours", in: audeal)
            try await self.press("Player in the sidebar", in: audeal)
            #expect(UserDefaults.standard.string(forKey: "playerStyle") == "sidebar")
            try await self.press("Continue", in: audeal)
            try await self.expect("Your password goes only to Google, and your sign-in stays on this Mac", in: audeal)
            try await self.press("Sign In…", in: audeal)
            try await self.expect("Our promise", in: audeal)
        }
    }

    /// The page before Google's leads to everything Audeal connects to, and back.
    @Test func thePromiseLeadsToTheList() async throws {
        try await TestWindow.with(FakeYouTube.Library(), signedIn: false) { audeal in
            try await audeal.press("Sign In")
            try await self.expect("Our promise", in: audeal)
            try await self.press("What Audeal Connects To", in: audeal)
            try await self.expect("LRCLib", in: audeal)
            try await self.press("Back", in: audeal)
            try await self.expect("Our promise", in: audeal)
        }
    }

    private func expect(_ words: String, in audeal: TestWindow) async throws {
        var said = try await sheet(of: audeal)
        for _ in 0..<100 where !said.contains(words) {   // a page of the tour turns
            try await Task.sleep(for: .milliseconds(20))
            said = try await sheet(of: audeal)
        }
        #expect(said.contains(words))
    }

    /// What the sheet over the window says; it comes in on its own time.
    func sheet(of audeal: TestWindow) async throws -> String {
        // SwiftUI brings a sheet in only on a window that's shown: behind everything, and off the screen.
        if !audeal.window.isVisible {
            audeal.window.setFrameOrigin(NSPoint(x: -9000, y: -9000))
            audeal.window.orderBack(nil)
        }
        for _ in 0..<100 where audeal.window.attachedSheet == nil { try await Task.sleep(for: .milliseconds(20)) }
        try await audeal.settle()
        _ = try await audeal.elements   // SwiftUI makes a sheet's elements once something has asked for the window's
        let sheet = try #require(audeal.window.attachedSheet)
        return Element(object: sheet.contentView!).outline().joined(separator: "\n")
    }

    private func press(_ name: String, in audeal: TestWindow) async throws {
        let sheet = try #require(audeal.window.attachedSheet?.contentView)
        try Element(object: sheet).control(name).press()
        try await audeal.settle()
    }
}
