import AppKit
import SwiftUI
import Testing
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    private func hide(_ entries: [SidebarEntry], and others: String = "") {
        let names = entries.map(\.rawValue) + (others.isEmpty ? [] : [others])
        UserDefaults.standard.set(names.joined(separator: ","), forKey: HiddenSidebarEntries.key)
    }

    /// The sidebar's rows and headings, top to bottom.
    private func sidebar(_ audeal: TestWindow) async throws -> [String] {
        _ = try await audeal.elements
        return Element(object: try #require(audeal.sidebar)).all
            .filter { ["Button", "Heading"].contains($0.role) }.map(\.label)
    }

    /// What's hidden goes, and a section's heading with the last thing in it; Home and Explore always stay.
    @Test func hiddenEntriesLeaveTheSidebar() async throws {
        try await TestWindow.with(Self.small) { audeal in
            hide([])
            try await audeal.open("songs")
            let everything = try await sidebar(audeal)
            hide([.podcasts, .albums], and: "audiobooks")
            try await audeal.settle()
            #expect(try await sidebar(audeal) == everything.filter { !["Podcasts", "Albums"].contains($0) })
            hide(SidebarEntry.library)
            try await audeal.settle()
            let withoutLibrary = try await sidebar(audeal)
            #expect(Array(withoutLibrary.prefix(3)) == ["Home", "Explore", "Playlists"])
            hide([.playlists])
            try await audeal.settle()
            let withoutPlaylists = try await sidebar(audeal)
            #expect(withoutPlaylists.contains("All Playlists") && !withoutPlaylists.contains("Playlist 1"))
            hide(SidebarEntry.allCases)
            try await audeal.settle()
            #expect(try await sidebar(audeal) == ["Home", "Explore"])
            hide([])
            try await audeal.settle()
            #expect(try await sidebar(audeal) == everything)
        }
    }

    /// Until it's changed: the most used first, and what's used least left out.
    @Test func theLibraryStartsShort() async throws {
        try await TestWindow.with(Self.small) { audeal in
            let start = ["Home", "Explore", "Library", "Liked Songs", "Songs", "Albums", "Artists", "Downloads"]
            #expect(try await Array(sidebar(audeal).prefix(8)) == start)
            let rows = try await sidebar(audeal)
            #expect(!rows.contains("History") && !rows.contains("Podcasts"))
        }
    }

    /// The page that's open stays when its row is hidden, still opens, and Back comes back to it.
    @Test func aHiddenPageStillOpens() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("albums")
            hide([.albums, .podcasts])
            try await audeal.settle()
            #expect(try await audeal.title == "Albums")
            _ = try await audeal.pageElements.control("Album 1")
            try await audeal.open("podcasts")
            #expect(try await audeal.title == "Podcasts")
            try await audeal.goBack()
            #expect(try await audeal.title == "Albums")
        }
    }

    /// Hiding asks YouTube Music for nothing.
    @Test func hidingAsksForNothing() async throws {
        try await TestWindow.with(Self.small) { audeal in
            try await audeal.open("songs")
            let asked = FakeYouTube.asked.count
            hide(SidebarEntry.allCases)
            try await audeal.settle()
            hide([])
            try await audeal.settle()
            #expect(FakeYouTube.asked.count == asked)
        }
    }

    /// A right-click hides that row, and anywhere in the sidebar leads to the settings that bring it back.
    @Test func aRightClickHidesARow() async throws {
        try await TestWindow.with(Self.small) { audeal in
            let hidden = { UserDefaults.standard.string(forKey: HiddenSidebarEntries.key) }
            let menu = try #require(try await audeal.menu(on: "Albums"))
            #expect(menu.items.map(\.title) == ["Hide from Sidebar", "", "Sidebar Settings…"])
            menu.performActionForItem(at: 0)
            try await audeal.settle()
            #expect(hidden() == "history,podcasts,albums")
            #expect(try await !sidebar(audeal).contains("Albums"))
            #expect(try await audeal.menu(on: "Home")?.items.map(\.title) == ["Sidebar Settings…"])
            #expect(try await audeal.menu(on: "Playlist 1")?.items.contains { $0.title == "Sidebar Settings…" } == false)
        }
    }

    /// Downloading works signed out, so what's downloaded is in the sidebar then too, unless it's hidden.
    @Test func downloadsAreThereSignedOut() async throws {
        try await TestWindow.with(Self.small, signedIn: false) { audeal in
            #expect(try await !sidebar(audeal).contains("Downloads"))
            try await audeal.hasDownloaded(["Kept Song"])
            #expect(try await Array(sidebar(audeal).prefix(4)) == ["Home", "Explore", "Library", "Downloads"])
            try await audeal.press("Downloads")
            #expect(try await audeal.title == "Downloads")
            #expect(try await audeal.pageElements.all.contains { $0.label.contains("Kept Song") || $0.value == "Kept Song" })
            hide([.downloads])
            try await audeal.settle()
            #expect(try await !sidebar(audeal).contains { ["Library", "Downloads"].contains($0) })
            #expect(try await audeal.title == "Downloads")
        }
    }

    /// Settings › Appearance › Sidebar: a checkbox for each.
    @Test func theSettingsHideAndBringBack() async throws {
        try await TestWindow.with(Self.small) { audeal in
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 900), styleMask: [.titled],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.contentView = NSHostingView(rootView: AppearancePane())
            @MainActor func checkbox(_ name: String) async throws -> Element {
                _ = try await audeal.elements
                window.layoutIfNeeded()
                let all = Element(object: window.contentView!).all
                return try #require(all.first { $0.role == "CheckBox" && $0.label == name }, "\(all.map(\.label))")
            }
            for (name, isOn) in [("Albums", true), ("Podcasts", false)] {   // Podcasts are hidden to begin with
                #expect(try await checkbox(name).value == (isOn ? "1" : "0"))
                #expect(try await sidebar(audeal).contains(name) == isOn)
                try await checkbox(name).press()
                #expect(try await sidebar(audeal).contains(name) != isOn)
                #expect(try await checkbox(name).value == (isOn ? "0" : "1"))
                try await checkbox(name).press()
                #expect(try await sidebar(audeal).contains(name) == isOn)
            }
        }
    }
}

private extension TestWindow {
    /// The menu a right-click on a row would open.
    func menu(on name: String) async throws -> NSMenu? {
        let row = try await elements.control(name).frame
        let point = window.convertPoint(fromScreen: NSPoint(x: row.midX, y: row.midY))
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [], timestamp: 0,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                                    clickCount: 1, pressure: 1))
        let content = try #require(window.contentView)
        var view = content.hitTest(content.superview?.convert(point, from: nil) ?? point)
        while let next = view {
            if let menu = next.menu(for: event) {
                menu.delegate?.menuNeedsUpdate?(menu)
                return menu
            }
            view = next.superview
        }
        return nil
    }
}
