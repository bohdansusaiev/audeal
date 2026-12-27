import AppKit
import SwiftUI
import WebKit

/// Space plays and pauses, as in Music, except where it's for something else: a field being typed in, a button the
/// keyboard has reached, a page of Google's. A menu shortcut can't tell them apart, so this is a local key monitor.
/// ⌘← and ⌘→, the menu's Previous and Next, move the cursor while there is one.
@MainActor
enum SpaceToPlay {
    private static var monitor: Any?
    /// The page or table the focus rests on, each with its window's scene ID.
    fileprivate static var resting: [UUID: String] = [:]

    static func install(_ player: Player) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if let field = field(for: event) {
                field.keyDown(with: event)
                return nil
            }
            guard event.keyCode == 49,   // space
                  event.modifierFlags.isDisjoint(with: .deviceIndependentFlagsMask),
                  plays(in: event.window) else { return event }
            player.togglePlay()
            return nil
        }
    }

    /// Whether Space, pressed in `window`, is for the player. Not in a sheet, Settings or a panel: only in the main
    /// window and the mini player.
    static func plays(in window: NSWindow?,
                      reachesControls: Bool = NSApplication.shared.isFullKeyboardAccessEnabled) -> Bool {
        guard let window, let scene = ["main", MiniPlayer.id].first(where: {
            window.identifier?.rawValue.hasPrefix($0) == true
        }), window.attachedSheet == nil else { return false }
        let focused = window.firstResponder
        if focused is NSText || focused is NSControl && !(focused is NSSlider) { return false }
        if sequence(first: focused as? NSView, next: { $0?.superview }).contains(where: { $0 is WKWebView }) {
            return false
        }
        // SwiftUI's own buttons have the focus only with keyboard navigation on (System Settings › Keyboard), and
        // to AppKit look like anything else SwiftUI focuses: so there the page has to say that it's the one.
        return !reachesControls || focused == nil || focused === window || resting.values.contains(scene)
    }

    /// The field being typed in, for ⌘← and ⌘→: the menu had them first, and skipped the song.
    static func field(for event: NSEvent) -> NSText? {
        guard [123, 124].contains(event.keyCode),   // ← and →
              event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
              let field = event.window?.firstResponder as? NSText, field.isEditable else { return nil }
        return field
    }
}

extension View {
    /// What the keyboard focus rests on when it's on no control: Space plays from there.
    func restsFocus(_ isFocused: Bool, in window: String = "main") -> some View {
        modifier(RestsFocus(isFocused: isFocused, windowID: window))
    }
}

private struct RestsFocus: ViewModifier {
    let isFocused: Bool
    let windowID: String
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: isFocused, initial: true) { SpaceToPlay.resting[id] = isFocused ? windowID : nil }
            .onDisappear { SpaceToPlay.resting[id] = nil }
    }
}
