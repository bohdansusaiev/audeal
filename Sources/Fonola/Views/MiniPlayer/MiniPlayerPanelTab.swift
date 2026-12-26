import SwiftUI

/// What the mini player's tall form shows under the cover; kept between launches.
enum MiniPlayerPanelTab: String, CaseIterable, Identifiable {
    case upNext, lyrics, comments
    var id: Self { self }
    var title: LocalizedStringKey {
        switch self {
        case .upNext: "Up Next"
        case .lyrics: "Lyrics"
        case .comments: "Comments"
        }
    }
}
