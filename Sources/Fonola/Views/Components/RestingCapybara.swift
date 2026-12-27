import SwiftUI

/// Fonola's capybara, resting, for a page with nothing in it. Drawn as in the icon, on its 1024-point grid.
struct RestingCapybara: View {
    /// What of the grid the animal takes up.
    private static let frame = CGRect(x: 100, y: 196, width: 800, height: 600)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / Self.frame.width, size.height / Self.frame.height)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -Self.frame.midX, y: -Self.frame.midY - 36)
            Self.drawBody(in: context)
            context.translateBy(x: 330, y: 132)
            context.scaleBy(x: 0.66, y: 0.66)
            Self.drawHead(in: context)
        }
        .accessibilityHidden(true)
    }

    private static func drawBody(in context: GraphicsContext) {
        let ellipse = { (x: Double, y: Double, width: Double, height: Double) in
            Path(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height))
        }
        context.fill(ellipse(500, 812, 780, 60), with: .color(ink.opacity(0.16)))
        context.fill(ellipse(636, 786, 152, 68), with: .color(shade))
        context.fill(trunk, with: gradient(Color(hex: 0xC98549), muzzle, in: trunk))
        context.fill(thigh, with: .color(Color(hex: 0xC07C46).opacity(0.75)))
        for x in [336.0, 560] { context.fill(ellipse(x, 794, 172, 64), with: .color(Color(hex: 0x8A4C2C))) }
        context.stroke(hairs, with: .color(Color(hex: 0x8D532E)), style: line(13))
        var clipped = context
        clipped.clip(to: trunk)
        clipped.fill(underJaw, with: .color(shade.opacity(0.5)))
    }

    private static func drawHead(in context: GraphicsContext) {
        context.fill(farEar, with: .color(shade))
        context.fill(head, with: gradient(Color(hex: 0xECB378), Color(hex: 0xD28E50), in: head))
        var clipped = context
        clipped.clip(to: head)
        clipped.fill(snout, with: .color(muzzle))
        clipped.fill(nose, with: .color(Color(hex: 0x7A4428)))
        clipped.stroke(mouth, with: .color(ink), style: line(21))
        context.stroke(nostril, with: .color(Color(hex: 0x2F180E)), style: line(19))
        context.stroke(eye, with: .color(ink), style: line(27))
        let brown = GraphicsContext.Shading.color(Color(hex: 0xB06C3D)), inner = Color(hex: 0x5C301C)
        context.fill(nearEar, with: brown)
        context.stroke(nearEar, with: brown, style: line(16))
        context.fill(insideEar, with: .color(inner))
        context.stroke(insideEar, with: .color(inner), style: line(10))
    }

    private static let ink = Color(hex: 0x46271A), shade = Color(hex: 0x7D4527), muzzle = Color(hex: 0xA4623A)

    private static func line(_ width: Double) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }

    private static func gradient(_ top: Color, _ bottom: Color, in path: Path) -> GraphicsContext.Shading {
        let box = path.boundingRect
        return .linearGradient(Gradient(colors: [top, bottom]), startPoint: CGPoint(x: 0, y: box.minY),
                               endPoint: CGPoint(x: 0, y: box.maxY))
    }

    // The outlines, in SVG's letters.
    private static let trunk = Path(svg: """
        M118 700 C100 520 230 400 410 396 590 392 700 500 716 640 724 730 716 780 690 806 L190 806 \
        C146 800 124 760 118 700 Z
        """)
    private static let thigh = Path(svg: """
        M168 740 C170 640 240 588 312 600 392 614 420 700 400 806 L196 806 C176 790 168 770 168 740 Z
        """)
    private static let hairs = Path(svg: "M262 486 L242 522 M360 452 L344 490 M318 540 L304 574 M440 556 L432 594")
    private static let underJaw = Path(svg: """
        M540 420 C560 560 640 600 780 600 L780 690 C620 730 500 640 490 440 Z
        """)
    private static let head = Path(svg: """
        M290 470 C290 340 348 276 436 270 540 268 650 304 744 336 812 356 846 396 848 458 850 520 846 574 832 618 \
        834 632 830 640 820 650 814 690 792 712 752 722 690 740 610 746 530 738 392 724 290 618 290 470 Z
        """)
    private static let snout = Path(svg: "M684 270 C600 400 596 580 672 780 L1000 780 1000 270 Z")
    private static let nose = Path(ellipseIn: CGRect(x: -72, y: -66, width: 144, height: 132))
        .applying(CGAffineTransform(translationX: 826, y: 392).rotated(by: 38 * .pi / 180))
    private static let mouth = Path(svg: "M856 612 C800 660 742 656 700 616")
    private static let nostril = Path(svg: "M800 392 Q820 392 828 412")
    private static let eye = Path(svg: "M478 432 Q528 384 578 432")
    private static let farEar = Path(svg: "M456 288 C444 236 462 200 494 202 526 206 532 250 518 300 Z")
        .applying(CGAffineTransform(translationX: 490, y: 300).scaledBy(x: 0.8, y: 0.8).translatedBy(x: -486, y: -300))
    private static let nearEar = Path(svg: """
        M326 336 C288 276 300 208 356 198 414 194 440 250 424 322 398 350 354 354 326 336 Z
        """).applying(earPlace)
    private static let insideEar = Path(svg: """
        M350 312 C328 272 338 236 364 232 394 232 402 268 392 308 378 320 362 320 350 312 Z
        """).applying(earPlace)
    private static let earPlace = CGAffineTransform(translationX: 388, y: 330).rotated(by: -6 * .pi / 180)
        .scaledBy(x: 0.74, y: 0.74).translatedBy(x: -376, y: -340)
}

private extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

private extension Path {
    /// An SVG path of absolute M, L, C, Q and Z, each letter followed by a space or its first number.
    init(svg: String) {
        self.init()
        var letter: Character = "M", numbers: [CGFloat] = []
        for part in svg.split(whereSeparator: \.isWhitespace) {
            var part = part
            if let first = part.first, first.isLetter {
                letter = first
                part.removeFirst()
                if letter == "Z" { closeSubpath() }
            }
            guard let number = Double(part) else { continue }
            numbers.append(number)
            let points = stride(from: 0, to: numbers.count - 1, by: 2)
                .map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
            guard numbers.count == ["C": 6, "Q": 4][letter, default: 2] else { continue }
            switch letter {
            case "C": addCurve(to: points[2], control1: points[0], control2: points[1])
            case "Q": addQuadCurve(to: points[1], control: points[0])
            case "L": addLine(to: points[0])
            default: move(to: points[0])
            }
            numbers = []
        }
    }
}
