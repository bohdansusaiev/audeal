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
    /// YouTube Music's "Album • 2018" as Audeal writes it everywhere: "Album · 2018".
    var dotted: String { replacingOccurrences(of: " • ", with: " · ") }

    /// YouTube Music's "1 hour, 20 minutes" as Audeal writes a length itself: "1 hr, 20 min".
    var shortLengths: String {
        replacing(/(\d\+?) hours?\b/) { "\($0.output.1) hr" }
            .replacing(/(\d\+?) minutes?\b/) { "\($0.output.1) min" }
            .replacing(/(\d\+?) seconds?\b/) { "\($0.output.1) sec" }
    }
}
