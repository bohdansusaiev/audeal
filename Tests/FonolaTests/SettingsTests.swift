import Foundation
import SwiftUI
import Testing
@testable import Fonola

@MainActor
struct SettingsTests {
    /// Open on › Where I left off: every page, associated values and all, comes back as it was left.
    @Test func lastPageRoundTrips() {
        let defaults = MemoryDefaults()
        let pages: [SidebarItem] = [.explore, .playlists, .liked, .collection("VLPL123"), .artist("UC123"),
                                    .browse("FEmusic_moods_and_genres_category", params: "ggMPOg1"), .browse("FEx", params: nil)]
        defaults.set(LaunchPage.lastPage.rawValue, forKey: LaunchPage.key)
        for page in pages {
            page.remember(in: defaults)
            #expect(SidebarItem.atLaunch(defaults) == page)
        }

        SidebarItem.search.remember(in: defaults)
        #expect(SidebarItem.atLaunch(defaults) == pages.last, "Search isn't kept: its query isn't")

        defaults.set(LaunchPage.home.rawValue, forKey: LaunchPage.key)
        #expect(SidebarItem.atLaunch(defaults) == .home)
    }

    /// Hidden from the sidebar: nothing at first, then saved by name; a name from a newer version stays as it was.
    @Test func hiddenSidebarEntriesRoundTrip() {
        var hidden = HiddenSidebarEntries()
        #expect(hidden.shown(of: SidebarEntry.allCases) == SidebarEntry.allCases)
        hidden[shows: .podcasts] = false
        hidden[shows: .albums] = false
        hidden[shows: .albums] = false
        #expect(hidden.rawValue == "podcasts,albums")
        #expect(HiddenSidebarEntries(rawValue: hidden.rawValue) == hidden)

        var newer = HiddenSidebarEntries(rawValue: "audiobooks,podcasts,,radio")
        #expect(newer.shown(of: SidebarEntry.allCases) == SidebarEntry.allCases.filter { $0 != .podcasts })
        newer[shows: .podcasts] = true
        #expect(newer.rawValue == "audiobooks,radio")
        // What's saved, by name: a case renamed would show what was hidden.
        #expect(SidebarEntry.allCases.map(\.rawValue) == ["songs", "liked", "albums", "artists", "podcasts", "history",
                                                          "downloads", "allPlaylists", "playlists"])
    }

    /// System follows the Mac's accent, except Multicolor, where Fonola uses its own blue.
    @Test func multicolorMeansFonolasOwn() {
        #expect(AccentChoice.system.tint(macIsMulticolor: true) == AccentChoice.fonola.color)
        #expect(AccentChoice.system.tint(macIsMulticolor: false) == nil)
        #expect(AccentChoice.blue.tint(macIsMulticolor: true) == .blue)
    }

    /// Words on Fonola's own accent can be read: near black on its blue in the dark, also when that's what following the Mac comes to.
    @MainActor @Test func wordsOnTheAccent() {
        for choice in AccentChoice.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let isLight = scheme == .light
                #expect((choice.words(in: scheme, macIsMulticolor: false) == .white) == (isLight || choice != .fonola))
                #expect((choice.words(in: scheme, macIsMulticolor: true) == .white)
                        == (isLight || ![.fonola, .system].contains(choice)))
            }
        }
        for (scheme, look) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            var rgb: [AccentChoice.RGB] = []
            NSAppearance(named: look)?.performAsCurrentDrawingAppearance {
                let words = NSColor(AccentChoice.fonola.words(in: scheme, macIsMulticolor: false))
                rgb = [words, AccentChoice.own].compactMap { $0.usingColorSpace(.sRGB) }
                    .map { .init(r: $0.redComponent, g: $0.greenComponent, b: $0.blueComponent) }
            }
            #expect(AccentChoice.contrastRatio(rgb[0], rgb[1]) >= 4.5)
        }
    }

    /// A color picked before 1.1 was saved as "violet": it's Fonola's own still.
    @Test func violetIsNowFonolasOwn() { #expect(AccentChoice(rawValue: "violet") == .fonola) }

    @Test func notificationSubtitle() {
        var song = QueueItem(videoID: "x", title: "Song", artist: "Artist", album: "Album")
        #expect(SongNotifications.subtitle(song) == "Artist · Album")
        song.album = nil
        #expect(SongNotifications.subtitle(song) == "Artist")
    }

    @MainActor @Test func accessibleAccentTextMeetsWCAGAA() {
        for choice in AccentChoice.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let text = choice.accessibleRGB(for: scheme), row = choice.playingSurface(for: scheme)
                #expect(AccentChoice.contrastRatio(text, row) >= 4.5)
            }
        }
    }
}
