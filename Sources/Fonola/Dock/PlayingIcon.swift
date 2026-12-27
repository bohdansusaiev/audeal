import AppKit
import SwiftUI

/// What the Dock icon becomes while a song plays: Settings › Appearance.
enum PlayingIcon: String, CaseIterable, Identifiable {
    // Saved by these names, from when the icon was three bars. `playBadge` was one too, until 0.1.1: whoever had it
    // gets the still one.
    case still = "stillBars", moving = "movingBars"

    static let key = "playingIcon"
    static func chosen(in defaults: UserDefaults = .standard) -> PlayingIcon {
        defaults.string(forKey: key).flatMap(PlayingIcon.init) ?? .still
    }

    var id: Self { self }
    var title: LocalizedStringResource {
        switch self {
        case .moving: "Nodding capybara"
        case .still: "No change"
        }
    }

    /// The icon as it is.
    @MainActor
    static func picture(isDark: Bool, size: Double) -> NSImage? {
        art(isDark: isDark).flatMap { DockNod.frame(0, depth: 0, art: $0, size: size) }
            .map { NSImage(cgImage: $0, size: NSSize(width: size, height: size)) }
    }

    /// What the moving icon is made of. From the app bundle, where package.sh puts it: nil unbundled (`swift run`).
    static func art(isDark: Bool) -> DockNod.Art? {
        let name = isDark ? "DockIcon-dark" : "DockIcon-light"
        guard let icon = Bundle.main.image(forResource: name),
              let head = Bundle.main.image(forResource: name + "-head") else { return nil }
        return DockNod.Art(icon: icon, head: head)
    }

    /// Whether the Dock shows dark icons: System Settings › Appearance › Icon & widget style, which macOS 15 hasn't
    /// got. There's no API for it. Clear and tinted ones move as the light or dark icon.
    static func isDark(in defaults: UserDefaults = .standard) -> Bool {
        let style = defaults.string(forKey: "AppleIconAppearanceTheme") ?? ""
        return style.hasSuffix("Dark")
            || style.hasSuffix("Automatic") && defaults.string(forKey: "AppleInterfaceStyle") == "Dark"
    }
}
