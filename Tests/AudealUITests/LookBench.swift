import YTMKit
import AppKit
import SwiftUI
import Testing
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LOOK"] != nil)) func lookBench() async throws {
        typealias Cap = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        let cap = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage"), to: Cap.self)
        if let size = ProcessInfo.processInfo.environment["SIZE"] {
            UserDefaults.standard.register(defaults: ["NSTableViewDefaultSizeMode": Int(size)!])
        }
        let dir = ProcessInfo.processInfo.environment["LOOK"]!
        try await TestWindow.with(Self.small, scrollBars: .overlay) { audeal in
            let w = audeal.window, number = UInt32(w.windowNumber)
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            w.ignoresMouseEvents = true
            w.setFrame(NSRect(x: 100, y: 100, width: 1200, height: 760), display: true)
            w.orderBack(nil)
            @MainActor func shot(_ name: String) async throws {
                try await audeal.settle(); try await Task.sleep(for: .milliseconds(700))
                guard let image = cap(.null, 8, number, 1)?.takeRetainedValue() else { print("LK none"); return }
                try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                    .write(to: URL(filePath: "\(dir)/\(name).png"))
                print("LK", name, image.width, image.height)
            }
            if ProcessInfo.processInfo.environment["CHECK"] != nil {
                looksActive()
                NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: w)
                let colours: [NSColor] = [.systemTeal, .systemPurple]
                let cover = NSImage(size: NSSize(width: 400, height: 400), flipped: false) { rect in
                    NSGradient(colors: colours)?.draw(in: rect, angle: -45); return true
                }.cgImage(forProposedRect: nil, context: nil, hints: nil)!
                FakeYouTube.covers.withLock { $0["any"] = NSBitmapImageRep(cgImage: cover).representation(using: .png, properties: [:])! }
                for (mode, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    w.appearance = NSAppearance(named: look)
                    for page in ["home", "explore", "liked", "songs", "albums", "artists", "playlists", "podcasts", "history",
                                 "downloads", "MPREb_1", "VLPL1", "UC1"] {
                        try await audeal.open(page); try await shot("\(mode)-\(page)")
                    }
                    try await audeal.ask(["query": "queen"]); try await shot("\(mode)-search")
                }
                return
            }
            if ProcessInfo.processInfo.environment["VIOLET"] != nil {
                UserDefaults.standard.set("system", forKey: "accent")   // ACCENT
                UserDefaults.standard.set(ProcessInfo.processInfo.environment["STYLE"] ?? "bar", forKey: "playerStyle")
                for name in ["isKeyWindow", "isMainWindow", "hasKeyAppearance", "hasMainAppearance", "_hasActiveAppearance"] {
                    if let m = class_getInstanceMethod(NSWindow.self, NSSelectorFromString(name)) {
                        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
                        method_setImplementation(m, imp_implementationWithBlock(yes))
                    }
                }
                NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: w)
                NotificationCenter.default.post(name: NSWindow.didBecomeMainNotification, object: w)
                for (mode, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    w.appearance = NSAppearance(named: look)
                    try await audeal.open("liked"); if mode == "light" { try await audeal.press("Song 5", on: "liked") }
                    try await audeal.ask(["upNext": true]); try await shot("\(mode)-liked")
                    try await audeal.ask(["upNext": false, "page": "UC1"]); try await shot("\(mode)-artist")
                }
                return
            }
            if ProcessInfo.processInfo.environment["HEROES"] != nil {
                looksActive()
                let banner = NSImage(size: NSSize(width: 1000, height: 420), flipped: false) { rect in
                    NSGradient(colors: [.systemTeal, .systemPurple, .systemOrange, .systemPink])?.draw(in: rect, angle: -20)
                    return true
                }.cgImage(forProposedRect: nil, context: nil, hints: nil)!
                FakeYouTube.covers.withLock { $0["any"] = NSBitmapImageRep(cgImage: banner).representation(using: .png, properties: [:])! }
                let updates = UpdateChecker(currentVersion: "0.3.0", defaults: UserDefaults(suiteName: "look")!, fetch: {
                    AppRelease(version: "0.4.0", url: URL(string: "https://x")!)
                }, notify: { _, _ in })
                await updates.check(userAsked: true)
                TestWindow.updates = updates
                for style in PlayerStyle.allCases {
                    try await TestWindow.with(Self.small, scrollBars: .overlay, player: style) { audeal in
                        let w = audeal.window
                        w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
                        w.titlebarAppearsTransparent = true
                        w.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
                        w.ignoresMouseEvents = true
                        w.setFrame(NSRect(x: 100, y: 100, width: 1200, height: 760), display: true)
                        w.orderBack(nil)
                        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: w)
                        var item = QueueItem(videoID: "song1", title: "Don't Be so Serious", artist: "Low Roar")
                        (item.artworkURL, item.duration) = (URL(string: "https://lh3.googleusercontent.com/any"), 373)
                        audeal.player.restore(SavedQueue(items: [item], index: 0, position: 120, source: "Chill Mix"))
                        for word in ["rain", "slow mornings"] { audeal.account.searches.add(word) }
                        let any = URL(string: "https://lh3.googleusercontent.com/any")!
                        let cover = [Thumbnail(url: any, width: 120, height: 120)]
                        audeal.account.searches.add(.item(.artist(ArtistCard(
                            browseID: "UC1", name: "Low Roar", subtitle: "Artist", thumbnails: cover))))
                        audeal.account.searches.add(.item(.album(AlbumCard(
                            browseID: "MPREb_1", title: "Once in a Long, Long While…", subtitle: "Album • Low Roar",
                            artists: [], thumbnails: cover, isExplicit: false))))
                        @MainActor func shot(_ name: String) async throws {
                            try await audeal.settle(); try await Task.sleep(for: .milliseconds(500))
                            if ProcessInfo.processInfo.environment["DARK_SCREEN"] != nil {   // the display's off
                                let view = w.contentView!.superview!
                                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                                view.cacheDisplay(in: view.bounds, to: rep)
                                return try rep.representation(using: .png, properties: [:])!
                                    .write(to: URL(filePath: "\(dir)/\(style)-\(name).png"))
                            }
                            let image = cap(.null, 8, UInt32(w.windowNumber), 1)!.takeRetainedValue()
                            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                                .write(to: URL(filePath: "\(dir)/\(style)-\(name).png"))
                        }
                        for (mode, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                            w.appearance = NSAppearance(named: look)
                            try await audeal.open("explore"); try await shot("\(mode)-explore")
                            try await audeal.pressFind(); try await shot("\(mode)-recent")
                            try await audeal.ask(["query": "queen"]); try await shot("\(mode)-results")
                            try await audeal.open("MPREb_1"); try await shot("\(mode)-album")
                            guard mode == "dark" else { continue }
                            audeal.window.makeFirstResponder(nil)
                            try await audeal.open("home"); try await shot("\(mode)-home")
                            try await audeal.open("liked"); try await shot("\(mode)-liked")
                            try await audeal.ask(["upNext": true, "page": "UC1"]); try await shot("\(mode)-artist-next")
                            try await audeal.ask(["upNext": false, "sidebar": false]); try await shot("\(mode)-nosidebar")
                            try await audeal.open("explore"); try await shot("\(mode)-nosidebar-explore")
                            try await audeal.ask(["sidebar": true])
                        }
                    }
                }
                return
            }
            if ProcessInfo.processInfo.environment["PODCASTS"] != nil {
                for (mode, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    w.appearance = NSAppearance(named: look)
                    try await audeal.open("podcasts")
                    if mode == "light" { try await audeal.press("The clock that lied") }
                    try await shot("\(mode)-podcasts")
                    try await audeal.open("MPSPPLnight"); try await shot("\(mode)-show")
                }
                return
            }
            if ProcessInfo.processInfo.environment["OWN"] != nil {
                w.appearance = NSAppearance(named: .darkAqua)
                try await audeal.open("VLOWN"); try await shot("wide")
                w.setFrame(NSRect(x: 100, y: 100, width: 985, height: 650), display: true); try await shot("narrow")
                try await audeal.open("playlists"); FakeYouTube.hold("browse VLOWN"); try await audeal.open("VLOWN"); try await shot("reading")
                FakeYouTube.hold(nil)
                return
            }
            if ProcessInfo.processInfo.environment["ROWS"] != nil {
                try await audeal.open("liked"); try await shot("liked")
                try await audeal.open("MPREb_1"); try await shot("album")
                try await audeal.ask(["upNext": true, "page": "liked"])
                w.setFrame(NSRect(x: 100, y: 100, width: 880, height: 600), display: true); try await shot("tight")
                return
            }
            try await audeal.open("home"); try await shot("home")
            if ProcessInfo.processInfo.environment["SIZE"] != nil { return }
            try await audeal.ask(["upNext": true]); try await shot("upnext")
            w.appearance = NSAppearance(named: .darkAqua); try await shot("dark")
            UserDefaults.standard.set(false, forKey: "liquidGlass"); try await shot("solid")
            UserDefaults.standard.set(true, forKey: "liquidGlass"); w.appearance = nil
            w.setFrame(NSRect(x: 100, y: 100, width: 880, height: 600), display: true); try await shot("narrow")
        }
    }
}
