import SwiftUI

/// The app's icon with its capybara nodding: the icon as the system draws it, in two pictures
/// (Assets/AppIcon/dock-*.png), the head over the rest. Only the head moves, about the neck.
struct DockNod: View {
    struct Art {
        /// The icon without the head, and the head with its ears and shadow, both on the icon's whole square.
        let icon: NSImage, head: NSImage
    }

    /// Where in the loop, 0 to 1.
    let moment: Double
    /// How deep it nods, from 0, the icon as it is, to 1.
    let depth: Double
    let art: Art
    let size: Double

    /// One calm nod, down and up again. Twenty-five frames a second: the head goes so little a way that no more are
    /// seen, and each one costs the Dock work.
    nonisolated static let loopTime = 1.6
    nonisolated static let frameCount = 40

    static func loop(_ art: Art, size: Double) -> [CGImage] {
        (0..<frameCount).compactMap { frame(Double($0) / Double(frameCount), depth: 1, art: art, size: size) }
    }

    static func frame(_ moment: Double, depth: Double, art: Art, size: Double) -> CGImage? {
        let renderer = ImageRenderer(content: DockNod(moment: moment, depth: depth, art: art, size: size))
        renderer.scale = 2
        let side = Int(size * 2)
        // Eight bits a colour: the renderer's own picture has sixteen, twice the memory for nothing seen.
        guard let picture = renderer.cgImage,
              let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }

    var body: some View {
        Canvas { context, _ in
            context.scaleBy(x: size / 1024, y: size / 1024)
            // The system's margin around an icon: the art fills 824 of the 1024 points.
            context.translateBy(x: 100, y: 100)
            context.scaleBy(x: 824.0 / 1024, y: 824.0 / 1024)
            let whole = CGRect(x: 0, y: 0, width: 1024, height: 1024)
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(0.22), radius: 20, y: 12))
                layer.draw(Image(nsImage: art.icon), in: whole)
            }
            context.translateBy(x: Self.neck.x, y: Self.neck.y)
            context.rotate(by: .degrees(depth * Self.degrees(at: moment)))
            context.translateBy(x: -Self.neck.x, y: -Self.neck.y)
            context.draw(Image(nsImage: art.head), in: whole)
        }
        .frame(width: size, height: size)
    }

    /// What the head turns about.
    nonisolated private static let neck = CGPoint(x: 400, y: 660)

    /// Down from the icon's own place and back to it, slow at both ends.
    nonisolated static func degrees(at moment: Double) -> Double { 5 * (1 - cos(2 * .pi * moment)) / 2 }
}
