import SwiftUI

/// Up Next, Lyrics, Comments and Related, in Now Playing's title bar. The one that shows,
/// clicked again, closes the panel.
struct NowPlayingTabs: View {
    @Binding var tab: NowPlayingTab
    @Binding var showsPanel: Bool

    var body: some View {
        CoverTabs(tabs: NowPlayingTab.allCases, chosen: showsPanel ? tab : nil, title: \.title) { item in
            withMotion(NowPlayingView.panelMotion) {
                if showsPanel, tab == item {
                    showsPanel = false
                } else {
                    tab = item
                    showsPanel = true
                }
            }
        }
    }
}

/// The ground of Now Playing's panel: a darker pane over the artwork, to the window's edge on macOS 27, a line where it
/// begins; before that, floating just inside it, as the sidebar does.
struct NowPlayingPanelGround: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: WindowChrome.sidebarFloats ? WindowChrome.sidebarCornerRadius : 0)
        content
            .background(fill)
            .clipShape(shape)
            .overlay {
                if WindowChrome.sidebarFloats, contrast == .increased { shape.strokeBorder(.white.opacity(0.3)) }
            }
            .overlay(alignment: .leading) { if !WindowChrome.sidebarFloats { SidebarEdge() } }
    }

    private var fill: Color {
        if reduceTransparency { return Color(white: 0.12) }
        return .black.opacity(contrast == .increased ? 0.55 : 0.3)
    }
}
