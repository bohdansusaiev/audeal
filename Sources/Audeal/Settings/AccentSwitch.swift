import SwiftUI

/// Settings' switches: the icon's red with Audeal's own black and white, whose white one would hide its white knob in
/// the dark; otherwise the accent picked.
struct AccentSwitch: ToggleStyle {
    @AppStorage("accent") private var accent = AccentChoice.standard

    func makeBody(configuration: Configuration) -> some View {
        let isOwn = accent.isOwn(macIsMulticolor: MacAccent.shared.isMulticolor)
        Toggle(configuration).toggleStyle(.switch).tint(isOwn ? .audealRed : accent.tint)
    }
}
