import AppKit
import WidgetShared

/// The app icon's wheel as a template image for the menu bar (it takes the bar's colour, light or dark).
@MainActor
enum AppMark {
    /// The mark, and a dot for an update the user hasn't looked at. It's drawn into the image because the status item
    /// shows only the label's image, never a SwiftUI overlay. Always the same size, so nothing beside it shifts.
    static func image(isPlaying: Bool, badged: Bool) -> NSImage {
        let mark = WheelMark.path.cgPath
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current else { return false }
            NSColor.black.set()
            context.cgContext.addPath(mark)
            context.cgContext.fillPath()
            // In a corner, clear of the wheel.
            if badged { NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: 3, height: 3)).fill() }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Audeal" + (isPlaying ? ", playing" : "")
            + (badged ? ", update available" : "")
        return image
    }
}
