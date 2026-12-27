import SwiftUI

/// The app's icon, a small radio, with its speaker breathing: the icon as the system draws it, but for the speaker's
/// holes (Assets/AppIcon/dock-*.png), and the holes drawn over it. They swell from the middle outward; the dial rests.
struct DockRadio: View {
    struct Art {
        /// The icon without its holes, on the icon's whole square.
        let icon: NSImage
        let isDark: Bool
    }

    /// Where in the loop, 0 to 1.
    let moment: Double
    /// How deep it breathes, from 0, the icon as it is, to 1.
    let depth: Double
    let art: Art
    let size: Double

    /// One breath. Twenty-five frames a second: each one costs the Dock work, and no more are seen.
    nonisolated static let loopTime = 1.6
    nonisolated static let frameCount = 40

    static func loop(_ art: Art, size: Double) -> [CGImage] {
        (0..<frameCount).compactMap { frame(Double($0) / Double(frameCount), depth: 1, art: art, size: size) }
    }

    static func frame(_ moment: Double, depth: Double, art: Art, size: Double) -> CGImage? {
        let renderer = ImageRenderer(content: DockRadio(moment: moment, depth: depth, art: art, size: size))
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
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(0.22), radius: 20, y: 12))
                layer.draw(Image(nsImage: art.icon), in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
            }
            let ink = art.isDark ? Color(red: 0.961, green: 0.961, blue: 0.969)
                : Color(red: 0.114, green: 0.114, blue: 0.122)
            for column in 0..<Self.columns {
                let radius = 37 * (1 + depth * (Self.swell(column, at: moment) - 1))
                let x = 178 + 668 * Double(column) / Double(Self.columns - 1)
                for y in [160.0, 271] {
                    let hole = CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)
                    context.fill(Path(ellipseIn: hole), with: .color(ink))
                }
            }
        }
        .frame(width: size, height: size)
    }

    nonisolated static let columns = 7

    /// How large a column's holes are beside the icon's own: the outer ones follow the middle.
    nonisolated static func swell(_ column: Int, at moment: Double) -> Double {
        let away = abs(Double(column) - Double(columns - 1) / 2)
        return 0.92 + 0.2 * sin(2 * .pi * (moment - away * 0.08))
    }
}
