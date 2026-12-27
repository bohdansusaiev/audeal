import AppKit
import Testing
import WebKit
@testable import TestSupport
@testable import Audeal

/// Space plays and pauses, but not from under whatever else it's for.
extension WindowTests {
    private func window(_ name: String?) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.identifier = name.map { NSUserInterfaceItemIdentifier($0) }
        return window
    }

    @Test func spacePlaysOnlyInThePlayersWindows() {
        for (name, plays) in [("main-AppWindow-1", true), ("mini", true), ("com_apple_SwiftUI_Settings_window", false),
                              (nil, false)] {
            #expect(SpaceToPlay.plays(in: window(name), reachesControls: false) == plays, "\(name ?? "no name")")
        }
        #expect(!SpaceToPlay.plays(in: nil, reachesControls: false))
    }

    @Test func spaceIsForTheControlWithTheFocus() {
        let main = window("main-AppWindow-1"), content = main.contentView!
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 50, height: 50)), inPage = Focusable(frame: .zero)
        page.addSubview(inPage)
        let button = NSButton(title: "Next", target: nil, action: nil)
        let check = NSButton(checkboxWithTitle: "Remember", target: nil, action: nil)
        let plain = Focusable(frame: .zero)
        for view in [page, button, check, plain] { content.addSubview(view) }
        let views: [(NSView, Bool)] = [(page, false), (inPage, false), (button, false), (check, false), (plain, true)]
        for (view, plays) in views {
            // As the keyboard's own navigation would: without it, a button takes no focus.
            Responder.current = view
            #expect(SpaceToPlay.plays(in: Responder.window(main), reachesControls: false) == plays, "\(type(of: view))")
        }
        // SwiftUI's, which look like any other view: with keyboard navigation on, only the page itself plays.
        // In the mini player's window, as no test has one: other tests' main windows may still say it's their page.
        Responder.current = plain
        #expect(!SpaceToPlay.plays(in: Responder.window(window("mini")), reachesControls: true))
    }

    @Test func spaceWaitsForASheet() {
        let main = window("main-AppWindow-1"), sheet = window(nil)
        main.beginSheet(sheet)
        #expect(!SpaceToPlay.plays(in: main, reachesControls: false))
        #expect(!SpaceToPlay.plays(in: sheet, reachesControls: false))
        main.endSheet(sheet)
        #expect(SpaceToPlay.plays(in: main, reachesControls: false))
    }

    /// With keyboard navigation on or off: on the page, a table of songs and Now Playing, not in the search field.
    @Test func spacePlaysFromThePage() async throws {
        try await TestWindow.with(Self.small) { audeal in
            audeal.window.identifier = NSUserInterfaceItemIdentifier("main-AppWindow-1")
            @MainActor func plays() -> [Bool] {
                [false, true].map { SpaceToPlay.plays(in: audeal.window, reachesControls: $0) }
            }
            for page in ["home", "liked", "albums"] {
                try await audeal.open(page)
                #expect(plays() == [true, true], "\(page)")
            }
            try await audeal.press("Song 5", on: "liked")
            #expect(plays() == [true, true], "a song just clicked")
            try await audeal.ask(["nowPlaying": true])
            #expect(plays() == [true, true], "Now Playing")
            try await audeal.pressFind()
            #expect(plays() == [false, false], "the search field")
        }
    }

    /// ⌘← and ⌘→ move the cursor in a field, and skip songs anywhere else.
    @Test func commandArrowsMoveTheCursor() async throws {
        try await TestWindow.with(Self.small) { audeal in
            @MainActor func arrow(_ key: UInt16, _ flags: NSEvent.ModifierFlags = .command) throws -> NSEvent {
                let character = String(UnicodeScalar(key == 123 ? NSLeftArrowFunctionKey : NSRightArrowFunctionKey)!)
                return try #require(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags.union([.numericPad, .function]), timestamp: 0,
                    windowNumber: audeal.window.windowNumber, context: nil, characters: character,
                    charactersIgnoringModifiers: character, isARepeat: false, keyCode: key))
            }
            try await audeal.open("home")
            #expect(try SpaceToPlay.field(for: arrow(123)) == nil)
            try await audeal.type("queen")
            let field = try #require(try SpaceToPlay.field(for: arrow(123)))
            field.selectedRange = NSRange(location: 5, length: 0)
            field.keyDown(with: try arrow(123))
            #expect(field.selectedRange == NSRange(location: 0, length: 0))
            field.keyDown(with: try arrow(124))
            #expect(field.selectedRange == NSRange(location: 5, length: 0))
            #expect(try SpaceToPlay.field(for: arrow(123, [.command, .option])) == nil)
        }
    }
}

private final class Focusable: NSView {
    override var acceptsFirstResponder: Bool { true }
}

/// A window that says `current` has the focus.
private final class Responder: NSWindow {
    static var current: NSResponder?
    override var firstResponder: NSResponder? { Self.current }

    static func window(_ like: NSWindow) -> NSWindow {
        let window = Responder(contentRect: like.frame, styleMask: like.styleMask, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.identifier = like.identifier
        return window
    }
}
