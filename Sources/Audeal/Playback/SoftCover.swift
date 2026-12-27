import Accelerate
import SwiftUI

/// A cover blurred and coloured by the processor, once, small. Blurred by SwiftUI (`.blur` in a `.drawingGroup()`, an
/// `ImageRenderer`), even the smallest makes macOS take 55 to 65 MB for its renderer, for seconds each time.
struct SoftLook: Hashable {
    /// The blur's radius, as a share of the picture's width as shown.
    var blur: Double
    var saturation = 1.0
    var brightness = 0.0
    /// How much white is laid over it.
    var white = 0.0

    /// Three box blurs this wide come to a Gaussian one of 4.5 pixels; made small and shown large, to SwiftUI's of 5
    /// (SoftCoverTests).
    private static let box: UInt32 = 9
    private static let spread = 5.0

    /// `cover` in this look, only as large as its blur leaves anything to see. Cheap: under 300 pixels across.
    func picture(of cover: CGImage) -> CGImage? {
        guard cover.width > 0, cover.height > 0 else { return nil }
        let width = max(8, min(cover.width, Int((Self.spread / max(blur, 0.004)).rounded())))
        let height = max(8, width * cover.height / cover.width)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let pixels = context.data else { return nil }
        context.interpolationQuality = .high
        context.draw(cover, in: CGRect(x: 0, y: 0, width: width, height: height))
        func buffer(_ data: UnsafeMutableRawPointer) -> vImage_Buffer {
            vImage_Buffer(data: data, height: vImagePixelCount(height), width: vImagePixelCount(width),
                          rowBytes: width * 4)
        }
        let other = UnsafeMutableRawPointer.allocate(byteCount: width * height * 4, alignment: 16)
        defer { other.deallocate() }
        var from = buffer(pixels), to = buffer(other)
        for _ in 0..<3 {
            vImageBoxConvolve_ARGB8888(&from, &to, nil, 0, 0, Self.box, Self.box, nil, vImage_Flags(kvImageEdgeExtend))
            swap(&from, &to)
        }
        colour(&from, &to)
        if to.data != pixels { memcpy(pixels, to.data, width * height * 4) }
        return context.makeImage().map(Covers.asDisplayed)
    }

    /// The same, off the main thread.
    @concurrent static func make(_ look: SoftLook, _ cover: CGImage) async -> CGImage? { look.picture(of: cover) }

    /// As SwiftUI's `saturation`, then `brightness`, then white over it.
    private func colour(_ from: inout vImage_Buffer, _ to: inout vImage_Buffer) {
        let luma = [0.2126, 0.7152, 0.0722], one = 4096.0, shows = 1 - white
        var matrix = [Int16](repeating: 0, count: 16)   // a row for each channel in, a column for each out
        for input in 0..<3 {
            for output in 0..<3 {
                let share = luma[input] * (1 - saturation) + (input == output ? saturation : 0)
                matrix[input * 4 + output] = Int16((share * shows * one).rounded())
            }
        }
        matrix[15] = Int16(one)
        let added = Int32(((brightness * shows + white) * 255 * one).rounded() + one / 2)
        vImageMatrixMultiply_ARGB8888(&from, &to, matrix, Int32(one), nil, [added, added, added, 0], 0)
    }
}

/// `ArtworkView`, soft: a backdrop. It fills what it's given, as that does.
struct SoftArtwork: View {
    let url: URL?
    var size = Covers.Size.full
    let look: SoftLook
    /// The last picture made: it stays while the next one is.
    @State private var made: CGImage?

    private struct Wanted: Hashable { let url: URL, size: Covers.Size, look: SoftLook }
    private final class Key: NSObject {
        let wanted: Wanted
        init(_ wanted: Wanted) { self.wanted = wanted }
        override var hash: Int { wanted.hashValue }
        override func isEqual(_ other: Any?) -> Bool { (other as? Key)?.wanted == wanted }
    }
    // NSCache is thread-safe. Some 50 KB each.
    nonisolated(unsafe) private static let cache: NSCache<Key, CGImage> = {
        let cache = NSCache<Key, CGImage>()
        cache.countLimit = 60
        return cache
    }()

    var body: some View {
        let wanted = url.map { Wanted(url: $0.unboxed, size: size, look: look) }
        Group {
            if let picture = wanted.flatMap({ Self.cache.object(forKey: Key($0)) }) ?? made {
                Image(decorative: picture, scale: 1).resizable().interpolation(.high).scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .task(id: wanted) {
            guard let wanted else { return made = nil }
            if let ready = Self.cache.object(forKey: Key(wanted)) { return made = ready }
            guard let cover = await Covers.image(for: wanted.url, wanted.size),
                  let picture = await SoftLook.make(wanted.look, cover) else { return }
            Self.cache.setObject(picture, forKey: Key(wanted))
            if !Task.isCancelled { made = picture }
        }
        .accessibilityHidden(true)
    }
}
