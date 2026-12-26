import SwiftUI
import Testing
@testable import Fonola

/// `SoftLook`'s pictures look as SwiftUI's own blur did, which took 60 MB for each.
@MainActor struct SoftCoverTests {
    @Test(arguments: [SoftLook(blur: 30 / 480.0, saturation: 1.3, brightness: -0.3),
                      SoftLook(blur: 30 / 480.0, saturation: 1.3, white: 0.72),
                      SoftLook(blur: 16 / 480.0, brightness: -0.25), SoftLook(blur: 14 / 480.0, saturation: 1.4)])
    func looksAsSwiftUIsBlur(look: SoftLook) throws {
        let cover = try #require(Self.cover)
        let soft = try #require(look.picture(of: cover))
        #expect(soft.width <= 300)
        let was = Image(decorative: cover, scale: 1).resizable().frame(width: 480, height: 480)
            .blur(radius: look.blur * 480, opaque: true).saturation(look.saturation).brightness(look.brightness)
            .overlay { Color.white.opacity(look.white) }
        let now = Image(decorative: soft, scale: 1).resizable().interpolation(.high).frame(width: 480, height: 480)
        let (before, after) = (try Self.pixels(was), try Self.pixels(now))
        // Inside, as every backdrop shows it: at its very edge SwiftUI's blur has nothing to mix in.
        var worst = 0, sum = 0, count = 0
        for y in 80..<400 {
            for x in 80..<400 {
                for part in 0..<3 {
                    let at = (y * 480 + x) * 4 + part, off = abs(Int(before[at]) - Int(after[at]))
                    (worst, sum, count) = (max(worst, off), sum + off, count + 1)
                }
            }
        }
        #expect(worst <= 12)
        #expect(Double(sum) / Double(count) < 1.2)
    }

    private static func pixels(_ view: some View) throws -> [UInt8] {
        let image = try #require(ImageRenderer(content: view).cgImage)
        var pixels = [UInt8](repeating: 0, count: 480 * 480 * 4)
        let context = try #require(CGContext(data: &pixels, width: 480, height: 480, bitsPerComponent: 8,
                                             bytesPerRow: 480 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 480, height: 480))
        return pixels
    }

    /// Hard edges in strong colours, on a gradient.
    private static var cover: CGImage? {
        let context = CGContext(data: nil, width: 600, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        for step in 0..<60 {
            let share = Double(step) / 60
            context?.setFillColor(CGColor(srgbRed: 0.8 * share, green: 0.4, blue: 0.9 - 0.7 * share, alpha: 1))
            context?.fill(CGRect(x: step * 10, y: 0, width: 10, height: 600))
        }
        context?.setFillColor(CGColor(srgbRed: 0.95, green: 0.75, blue: 0.2, alpha: 1))
        context?.fill(CGRect(x: 150, y: 200, width: 180, height: 120))
        context?.setFillColor(CGColor(srgbRed: 0.1, green: 0.1, blue: 0.15, alpha: 1))
        context?.fillEllipse(in: CGRect(x: 300, y: 300, width: 200, height: 200))
        return context?.makeImage()
    }
}
