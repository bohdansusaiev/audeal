import SwiftUI

/// Where the player sits in the main window (Settings › Appearance › Style).
enum PlayerStyle: String, CaseIterable, Identifiable {
    /// "toolbar" was one too, the default until 0.3.0: saved, it's no style now, and so reads as the standard one.
    case bar, sidebar
    /// Until the person picks one.
    static let standard = PlayerStyle.bar
    var id: Self { self }
    var title: LocalizedStringResource {
        switch self {
        case .bar: "Floating bar"
        case .sidebar: "Sidebar"
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case automatic, light, dark
    var id: Self { self }
    /// Nil follows the system.
    var nsAppearance: NSAppearance? {
        switch self {
        case .automatic: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// Whether the Mac's accent is Multicolor, kept up to date: System Settings can change it while Fonola runs.
@MainActor @Observable final class MacAccent {
    static let shared = MacAccent()
    private(set) var isMulticolor = MacAccent.read()

    private init() {
        // AppKit posts this for applyToAppKit's own change too; only the Mac's is news.
        NotificationCenter.default.addObserver(forName: NSColor.systemColorsDidChangeNotification, object: nil,
                                               queue: .main) { _ in
            MainActor.assumeIsolated { MacAccent.shared.update() }
        }
    }

    private func update() {
        let now = Self.read()
        guard now != isMulticolor else { return }
        isMulticolor = now
        (UserDefaults.standard.string(forKey: "accent").flatMap(AccentChoice.init) ?? .standard).applyToAppKit()
    }

    /// Multicolor is no `AppleAccentColor` in the global domain (AppKit then reports no user accent,
    /// -2); a color stores its number, -1 for Graphite to 6 for Pink. Read from the global domain so
    /// our own per-app `AppleAccentColor` override doesn't mask the system setting.
    nonisolated static func read() -> Bool {
        UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleAccentColor"] == nil
    }
}

/// Accent: Fonola's own cocoa and cream by default; the Mac's, or a system color.
enum AccentChoice: String, CaseIterable, Identifiable {
    case system
    case cocoa = "violet"   // saved under the name of the color it was until 1.0
    case red, orange, green, blue, purple, graphite
    /// Until the person picks one.
    static let standard = cocoa
    var id: Self { self }
    var color: Color? {
        switch self {
        case .system: nil
        case .cocoa: Color(nsColor: Self.own)
        case .red: .red
        case .orange: .orange
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .graphite: .gray
        }
    }

    /// Its name in Settings, for VoiceOver.
    var name: String { self == .cocoa ? "Cocoa" : rawValue.capitalized }

    /// Cocoa in the light, cream in the dark, where cocoa would sink in.
    static let own = NSColor(name: "fonolaCocoa") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 240 / 255, green: 220 / 255, blue: 182 / 255, alpha: 1)
            : NSColor(srgbRed: 122 / 255, green: 74 / 255, blue: 43 / 255, alpha: 1)
    }

    /// What Fonola tints with: the choice's color, or nil to follow the Mac's accent. With Multicolor
    /// the Mac leaves the accent to each app: Fonola's own.
    @MainActor var tint: Color? { tint(macIsMulticolor: MacAccent.shared.isMulticolor) }

    func tint(macIsMulticolor: Bool) -> Color? {
        self == .system && macIsMulticolor ? Self.standard.color : color
    }

    /// macOS `AppleAccentColor` integer code for AppKit menus and native controls; nil follows macOS.
    @MainActor var appleAccentNumber: Int? {
        switch self {
        case .system: MacAccent.shared.isMulticolor ? Self.standard.appleAccentNumber : nil
        case .cocoa: -2   // no accent of the person's own: AppKit takes the app's, AccentColor in Assets.car
        case .red: 0
        case .orange: 1
        case .green: 3
        case .blue: 4
        case .purple: 5
        case .graphite: -1
        }
    }

    /// Writes the app-domain `AppleAccentColor` so AppKit menus and toolbars follow the chosen accent.
    @MainActor func applyToAppKit() {
        if let code = appleAccentNumber {
            UserDefaults.standard.set(code, forKey: "AppleAccentColor")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleAccentColor")
        }
        CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
        guard NSApp != nil else { return }
        // AppKit reloads `AppleAccentColor` into `NSColor.controlAccentColor`, `NSMenu`, and `NSToolbar`
        // when `AppleAquaColorVariantChanged` arrives on the distributed notification center.
        DistributedNotificationCenter.default().postNotificationName(
            NSNotification.Name("AppleAquaColorVariantChanged"),
            object: nil, userInfo: nil, deliverImmediately: true
        )
        for window in NSApp?.windows ?? [] {
            window.toolbar?.validateVisibleItems()
            window.viewsNeedDisplay = true
        }
    }

    struct RGB: Sendable {
        let r: Double
        let g: Double
        let b: Double
        var color: Color { Color(red: r, green: g, blue: b) }
    }

    /// Accent color adjusted in sRGB to meet WCAG AA (>= 4.5:1) contrast on active track rows.
    @MainActor func accessibleText(for scheme: ColorScheme) -> Color {
        let rgb = accessibleRGB(for: scheme)
        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    @MainActor func accessibleRGB(for scheme: ColorScheme) -> RGB {
        let surface = playingSurface(for: scheme)
        let base = resolvedRGB(for: scheme)
        if Self.contrastRatio(base, surface) >= 4.6 { return base }
        let target = scheme == .dark ? RGB(r: 1.0, g: 1.0, b: 1.0) : RGB(r: 0.0, g: 0.0, b: 0.0)
        var lo = 0.0
        var hi = 1.0
        for _ in 0..<18 {
            let mid = (lo + hi) / 2
            let candidate = RGB(
                r: base.r + (target.r - base.r) * mid,
                g: base.g + (target.g - base.g) * mid,
                b: base.b + (target.b - base.b) * mid
            )
            if Self.contrastRatio(candidate, surface) >= 4.6 { hi = mid } else { lo = mid }
        }
        return RGB(
            r: base.r + (target.r - base.r) * hi,
            g: base.g + (target.g - base.g) * hi,
            b: base.b + (target.b - base.b) * hi
        )
    }

    /// Fonola's own, picked or for a Mac set to Multicolor.
    func isOwn(macIsMulticolor: @autoclosure () -> Bool) -> Bool {
        self == .cocoa || self == .system && macIsMulticolor()
    }

    /// Words and symbols on the accent: cream on cocoa and cocoa on cream; white on the others.
    func words(in scheme: ColorScheme, macIsMulticolor: @autoclosure () -> Bool) -> Color {
        guard isOwn(macIsMulticolor: macIsMulticolor()) else { return .white }
        return scheme == .dark ? Color(red: 58 / 255, green: 36 / 255, blue: 20 / 255)
            : Color(red: 1, green: 243 / 255, blue: 220 / 255)
    }

    /// How much of the accent is in the playing song's row (`playingRow`).
    static func rowTint(for scheme: ColorScheme) -> Double { scheme == .dark ? 0.2 : 0.12 }

    /// In place of cocoa in that row: so thin, cocoa itself is only grey.
    static let caramel = RGB(r: 0.86, g: 0.55, b: 0.2)
    func warmsRow(in scheme: ColorScheme, macIsMulticolor: @autoclosure () -> Bool) -> Bool {
        scheme == .light && isOwn(macIsMulticolor: macIsMulticolor())
    }

    /// What that makes of the page behind it.
    @MainActor func playingSurface(for scheme: ColorScheme) -> RGB {
        let page = scheme == .dark ? RGB(r: 0.11, g: 0.11, b: 0.125) : RGB(r: 0.953, g: 0.953, b: 0.965)
        let accent = warmsRow(in: scheme, macIsMulticolor: MacAccent.shared.isMulticolor) ? Self.caramel
            : resolvedRGB(for: scheme)
        let part = Self.rowTint(for: scheme)
        return RGB(r: page.r + (accent.r - page.r) * part, g: page.g + (accent.g - page.g) * part,
                   b: page.b + (accent.b - page.b) * part)
    }

    @MainActor private func resolvedRGB(for scheme: ColorScheme) -> RGB {
        let nsColor: NSColor = switch self {
        case .system: MacAccent.shared.isMulticolor ? Self.own : .controlAccentColor
        case .cocoa: Self.own
        case .red: .systemRed
        case .orange: .systemOrange
        case .green: .systemGreen
        case .blue: .systemBlue
        case .purple: .systemPurple
        case .graphite: .systemGray
        }
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        var resolved = nsColor
        appearance?.performAsCurrentDrawingAppearance {
            resolved = nsColor.usingColorSpace(.sRGB) ?? nsColor
        }
        let srgb = resolved.usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.9, green: 0.2, blue: 0.2, alpha: 1)
        return RGB(r: Double(srgb.redComponent), g: Double(srgb.greenComponent), b: Double(srgb.blueComponent))
    }

    static func contrastRatio(_ a: RGB, _ b: RGB) -> Double {
        let la = relativeLuminance(a)
        let lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func relativeLuminance(_ c: RGB) -> Double {
        func linear(_ v: Double) -> Double {
            v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }
}

/// Words and symbols on the accent (`AccentChoice.words`).
struct OnAccent: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        let accent = UserDefaults.standard.string(forKey: "accent").flatMap(AccentChoice.init) ?? .standard
        return accent.words(in: environment.colorScheme, macIsMulticolor: MacAccent.read())
    }
}

/// The playing song's row, and New Playlist's card: a soft wash of the accent.
struct PlayingRow: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        let scheme = environment.colorScheme, part = AccentChoice.rowTint(for: scheme)
        let accent = UserDefaults.standard.string(forKey: "accent").flatMap(AccentChoice.init) ?? .standard
        guard accent.warmsRow(in: scheme, macIsMulticolor: MacAccent.read()) else {
            return AnyShapeStyle(.tint.opacity(part))
        }
        return AnyShapeStyle(AccentChoice.caramel.color.opacity(part))
    }
}

extension CrossfadeSettings {
    private static let key = "crossfade"

    static var saved: CrossfadeSettings {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? .init()
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

/// Our own floating surfaces (player bar, sidebar card): Liquid Glass (on macOS 15, a material), or a
/// solid window-colored fill when it's switched off in Settings or Reduce Transparency is on.
struct PlayerSurface: ViewModifier {
    let cornerRadius: CGFloat
    @AppStorage("liquidGlass") private var liquidGlass = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        let glass = liquidGlass && !reduceTransparency
        if #available(macOS 26, *), glass {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(glass ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.windowBackground), in: shape)
                .overlay { shape.strokeBorder(.separator) }
                .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        }
    }
}

extension CrossfadeSettings {
    /// The length, 0 while crossfade is off: one value for a picker with Off among its lengths.
    var lengthOrOff: Double {
        get { enabled ? length : 0 }
        set {
            enabled = newValue > 0
            if newValue > 0 { length = newValue }
        }
    }
}
