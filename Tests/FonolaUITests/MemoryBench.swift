import AppKit
import Darwin
import SwiftUI
import Testing
@testable import TestSupport
@testable import Fonola

/// How much memory pages and Now Playing take, and which kind: numbers to compare two builds by, not a test that fails.
/// With covers as large as YouTube's, and the window off screen: pages are drawn there all the same.
///
///     FONOLA_MEMORY=5 swift test --filter memoryBench      # 5 rounds of 12 pages, then Now Playing 3 times
extension WindowTests {
    nonisolated static let memoryRounds = ProcessInfo.processInfo.environment["FONOLA_MEMORY"].flatMap(Int.init) ?? 0

    @Test(.enabled(if: memoryRounds > 0, "set FONOLA_MEMORY to how many rounds of pages to open")) func memoryBench()
        async throws {
        let picture = Self.noisyCover
        FakeYouTube.covers.withLock { $0["any"] = picture }
        defer { FakeYouTube.covers.withLock { $0["any"] = nil } }
        var library = Self.library(of: 200)
        library.moreHome = 12
        try await TestWindow.with(library, scrollBars: .overlay, animates: true) { fonola in
            let window = fonola.window, says = ProcessInfo.processInfo.environment["FONOLA_MEMORY_LAYERS"] != nil
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            window.ignoresMouseEvents = true
            window.setFrame(NSRect(x: 0, y: 0, width: 1470, height: 923), display: true)
            fonola.player.restore(SavedQueue(items: (1...3).map {
                var item = QueueItem(videoID: "song\($0)", title: "Song \($0)", artist: "Artist")
                item.artworkURL = URL(string: "https://lh3.googleusercontent.com/song\($0)=w226-h226")
                item.duration = 200
                return item
            }, index: 0, position: 20, source: "Mix"))
            try await Task.sleep(for: .seconds(2))
            let environment = ProcessInfo.processInfo.environment
            let pages = environment["FONOLA_MEMORY_PAGES"]?.split(separator: ",").map(String.init)
                ?? ["home", "explore", "playlists", "albums", "artists", "songs", "liked", "history", "downloads",
                    "VLPL1", "MPREb_1", "UC1"]
            print("MEM scale \(window.backingScaleFactor) start \(Memory.now.words)")
            for round in 1...Self.memoryRounds {
                var each: [String] = [], highest = Memory()
                for page in pages {
                    let watch = Memory.Watch()
                    NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["page": page])
                    try await Task.sleep(for: .milliseconds(450))
                    let peak = watch.stop()
                    if peak.footprint > highest.footprint { highest = peak }
                    each.append("\(page) \(Int(peak.footprint)) (\(Int(peak.graphics)))→\(Int(Memory.now.footprint))")
                    if says, round == 2 { print("MEM \(page) \(peak.words)\n" + Self.bigLayers(window)) }
                }
                try await Task.sleep(for: .seconds(3))
                print("MEM round \(round) peak \(highest.words)\nMEM   rest \(Memory.now.words)")
                print("MEM   " + each.joined(separator: ", "))
            }
            if let file = environment["FONOLA_MEMORY_HOLD"] {   // says who it is there, for vmmap and malloc_history
                try "\(getpid())".write(toFile: file, atomically: true, encoding: .utf8)
                return try await Task.sleep(for: .seconds(50))
            }
            NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["page": "liked"])
            try await Task.sleep(for: .seconds(4))
            for time in 1...3 {
                let before = Memory.now, watch = Memory.Watch()
                NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["nowPlaying": true])
                try await Task.sleep(for: .seconds(1))
                let peak = watch.stop()
                try await Task.sleep(for: .seconds(3))
                print("MEM now playing \(time) before \(before.words)\nMEM   peak \(peak.words)")
                print("MEM   open \(Memory.now.words)")
                if says { print(Self.bigLayers(window)) }
                let leaving = Memory.Watch()
                NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["nowPlaying": false])
                try await Task.sleep(for: .seconds(1))
                print("MEM   closing \(leaving.stop().words)")
                try await Task.sleep(for: .seconds(3))
                print("MEM   after \(Memory.now.words)")
            }
        }
    }

    /// A banner's blur and Now Playing's are made by the processor: by SwiftUI, each took macOS 55 to 65 MB more.
    @Test func backdropsTakeNoGraphicsMemory() async throws {
        let picture = Self.noisyCover
        FakeYouTube.covers.withLock { $0["any"] = picture }
        defer { FakeYouTube.covers.withLock { $0["any"] = nil } }
        try await TestWindow.with(Self.library(of: 5)) { fonola in
            // What macOS took to draw the window for the first time, it gives back in a few seconds.
            let limit = Date.now.addingTimeInterval(15)
            while Memory.now.graphics > 10, Date.now < limit { try await Task.sleep(for: .milliseconds(200)) }
            let page = Memory.Watch()
            try await fonola.open("UC1")
            let highest = page.stop()
            #expect(highest.graphics < 30, "\(highest.words)")
            let source = try #require(CGImageSourceCreateWithData(picture as CFData, nil))
            let drifting = DriftingPicture.Drifting()
            drifting.frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
            let nowPlaying = Memory.Watch()
            drifting.show(CGImageSourceCreateImageAtIndex(source, 0, nil), isStill: true)
            drifting.layoutSubtreeIfNeeded()
            try await fonola.settle()
            #expect(nowPlaying.stop().graphics < 30)
            // A song, and with it the window's wash of its cover.
            try await fonola.open("liked")
            while Memory.now.graphics > 10, Date.now < limit { try await Task.sleep(for: .milliseconds(200)) }
            var song = QueueItem(videoID: "song", title: "Song", artist: "Artist")
            song.artworkURL = URL(string: "https://lh3.googleusercontent.com/wash")
            let playing = Memory.Watch()
            fonola.player.restore(SavedQueue(items: [song], index: 0, position: 0, source: nil))
            try await Task.sleep(for: .seconds(1))   // its own fade
            let most = playing.stop()
            print("MEM wash \(most.words)")
            #expect(most.graphics < 30, "\(most.words)")
        }
    }

    /// 1200 pixels across, with enough in it that its file is as large as a real cover's.
    private static var noisyCover: Data {
        let side = 1200
        let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                       samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                       colorSpaceName: .deviceRGB, bytesPerRow: side * 3, bitsPerPixel: 24)!
        var random = SystemRandomNumberGenerator()
        for y in 0..<side {
            for x in 0..<side {
                let noise = Int(random.next(upperBound: UInt8(24))), at = (y * side + x) * 3
                picture.bitmapData![at] = UInt8(clamping: x * 200 / side + noise)
                picture.bitmapData![at + 1] = UInt8(clamping: y * 200 / side + noise)
                picture.bitmapData![at + 2] = UInt8(clamping: 220 - x * 180 / side + noise)
            }
        }
        return picture.representation(using: .jpeg, properties: [.compressionFactor: 0.8])!
    }

    /// Every layer that takes over 1 MB, with what it's drawn in.
    private static func bigLayers(_ window: NSWindow) -> String {
        var lines: [String] = []
        func look(_ layer: CALayer, _ depth: Int) {
            let size = layer.bounds.size, scale = layer.contentsScale
            let taken = size.width * size.height * scale * scale * 4 / 1_048_576
            let drawn = layer.contents.map { CFCopyTypeIDDescription(CFGetTypeID($0 as CFTypeRef)) as String }
            if taken > 1, drawn != nil || layer.mask != nil || layer is CAMetalLayer || layer.filters?.isEmpty == false {
                lines.append("MEM    \(depth) \(type(of: layer)) \(Int(size.width))×\(Int(size.height))@\(scale) "
                             + "\(Int(taken)) MB \(drawn ?? "-") mask \(layer.mask != nil) \(layer.name ?? "")")
            }
            layer.mask.map { look($0, depth + 1) }
            layer.sublayers?.forEach { look($0, depth + 1) }
        }
        (window.contentView?.superview?.layer ?? window.contentView?.layer).map { look($0, 0) }
        return lines.joined(separator: "\n")
    }
}

/// What macOS counts as this process's memory, in MB.
private struct Memory: Sendable {
    var footprint = 0.0, graphics = 0.0, compressed = 0.0, purgeable = 0.0, malloc = 0.0, inUse = 0.0
    var kinds: [String: Double] = [:]

    var words: String {
        func round(_ value: Double) -> String { String(format: "%.0f", value) }
        let kinds = kinds.sorted { $0.value > $1.value }.prefix(9).map { "\($0.key) \(round($0.value))" }
        return "\(round(footprint)) MB (graphics \(round(graphics)), nonvolatile \(round(purgeable)), "
            + "in use on the heap \(round(inUse)) of \(round(malloc))"
            + "; \(kinds.joined(separator: ", ")))"
    }

    static var now: Memory { read(all: true) }

    static func read(all: Bool) -> Memory {
        var info = task_vm_info_data_t(), memory = Memory()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        let mega = 1_048_576.0
        memory.footprint = Double(info.phys_footprint) / mega
        memory.graphics = Double(info.ledger_tag_graphics_footprint) / mega
        memory.purgeable = Double(info.ledger_purgeable_nonvolatile) / mega
        guard all else { return memory }
        var heap = malloc_statistics_t()
        malloc_zone_statistics(nil, &heap)
        (memory.malloc, memory.inUse) = (Double(heap.size_allocated) / mega, Double(heap.size_in_use) / mega)
        memory.kinds = regions()
        return memory
    }

    /// Dirty and swapped memory by who asked for it (VM_MEMORY_…).
    private static func regions() -> [String: Double] {
        var kinds: [String: Double] = [:], address: mach_vm_address_t = 0, size: mach_vm_size_t = 0, depth: natural_t = 0
        while true {
            var info = vm_region_submap_info_64()
            var count = mach_msg_type_number_t(MemoryLayout<vm_region_submap_info_64>.size / MemoryLayout<Int32>.size)
            let answer = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: Int32.self, capacity: Int(count)) {
                    mach_vm_region_recurse(mach_task_self_, &address, &size, &depth, $0, &count)
                }
            }
            guard answer == KERN_SUCCESS else { break }
            if info.is_submap != 0 {
                depth += 1
                continue
            }
            let pages = Double(info.pages_dirtied) + Double(info.pages_swapped_out)
            if pages > 0 { kinds[name(info.user_tag), default: 0] += pages * Double(getpagesize()) / 1_048_576 }
            address += size
        }
        return kinds
    }

    private static func name(_ tag: UInt32) -> String {
        [1: "malloc", 2: "malloc small", 3: "malloc large", 4: "malloc huge", 7: "malloc tiny", 6: "malloc realloc",
         11: "malloc nano", 12: "malloc medium", 42: "layerkit", 51: "Core Animation", 52: "CGImage", 54: "CG raster",
         53: "CG shared", 57: "CG backing stores", 68: "Core Image", 70: "Image IO", 88: "IOSurface",
         100: "IOAccelerator", 21: "IOKit", 30: "stack", 0: "untagged"][tag] ?? "tag \(tag)"
    }

    /// The most it took between two moments, looked at every few milliseconds from a thread of its own.
    final class Watch: @unchecked Sendable {
        private let lock = NSLock()
        private var highest = Memory(), detailed = 0.0, isDone = false

        init() {
            Thread.detachNewThread { [self] in
                while lock.withLock({ !isDone }) {
                    var memory = Memory.read(all: false)
                    if memory.footprint > detailed + 8 {
                        memory = Memory.read(all: true)
                        detailed = memory.footprint
                    }
                    lock.withLock {
                        if memory.footprint > highest.footprint {
                            if memory.kinds.isEmpty {
                                (memory.kinds, memory.malloc) = (highest.kinds, highest.malloc)
                                memory.inUse = highest.inUse
                            }
                            highest = memory
                        }
                    }
                    usleep(4000)
                }
            }
        }

        func stop() -> Memory {
            lock.withLock {
                isDone = true
                return highest
            }
        }
    }
}
