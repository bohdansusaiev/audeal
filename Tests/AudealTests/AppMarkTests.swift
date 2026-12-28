import AppKit
import Testing
@testable import Audeal

/// The wheel in the menu bar.
struct AppMarkTests {
    /// The wheel is the same left and right, see-through around Play, and the dot for an update is clear of it.
    @MainActor
    @Test(arguments: [false, true])
    func theMenuBarsWheelIsEven(badged: Bool) throws {
        let image = AppMark.image(isPlaying: false, badged: badged)
        let picture = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 36, pixelsHigh: 36, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        picture.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        func ink(_ across: Int, _ down: Int) -> Double {
            Double(picture.colorAt(x: across, y: down)?.alphaComponent ?? 0)
        }
        #expect(ink(17, 17) > 0.99 && ink(6, 17) > 0.99)   // Play, the wheel
        #expect(ink(17, 11) < 0.01 && ink(17, 24) < 0.01 && ink(12, 17) < 0.01)   // between them
        #expect((ink(2, 2) > 0.99) == badged)
        for down in 0..<36 {
            for across in 0..<36 {
                let away = hypot(Double(across) - 17.5, Double(down) - 17.5)
                if away > 17, across > 5 || down > 5 { #expect(ink(across, down) < 0.01, "\(across), \(down)") }
                guard away < 17, away > 8.5 else { continue }   // Play points one way
                #expect(abs(ink(across, down) - ink(35 - across, down)) < 0.03, "\(across), \(down)")
            }
        }
        if badged { #expect(ink(5, 5) < 0.1, "The dot touches the wheel") }
    }

    @MainActor
    @Test func saysWhatItMeans() {
        #expect(AppMark.image(isPlaying: true, badged: true).accessibilityDescription
            == "Audeal, playing, update available")
        #expect(AppMark.image(isPlaying: false, badged: false).accessibilityDescription == "Audeal")
    }
}
