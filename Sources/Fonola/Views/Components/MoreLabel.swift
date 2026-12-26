import SwiftUI

/// "More" as three dots, for a round menu button. The circle goes by the icon's height, and the dots have next to
/// none, so they stand on a taller icon that isn't seen.
struct MoreLabel: View {
    var body: some View {
        Label {
            Text("More")
        } icon: {
            Image(systemName: "pencil").hidden().overlay { Image(systemName: "ellipsis") }
        }
    }
}

extension String {
    /// YouTube Music's "Album • 2018" as Fonola writes it everywhere: "Album · 2018".
    var dotted: String { replacingOccurrences(of: " • ", with: " · ") }
}
