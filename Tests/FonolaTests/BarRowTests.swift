import SwiftUI
import Testing
@testable import Fonola

@MainActor @Suite struct BarRowTests {
    private final class Seen { var x: [String: CGFloat] = [:] }

    /// Where Play and Up Next are in a player so far on its way from the wide one to the narrow one.
    private func places(_ share: CGFloat) -> [String: CGFloat] {
        let wide: CGFloat = 940, narrow: CGFloat = 616, now = wide + (narrow - wide) * share, seen = Seen()
        func part(_ part: BarRow.Part, _ width: CGFloat, _ name: String) -> some View {
            Color.clear.frame(width: width, height: 36)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { seen.x[name] = $0 }
                .layoutValue(key: BarPart.self, value: part)
        }
        let row = BarRow(from: .init(wider: wide - now, isFolded: false), to: .init(wider: narrow - now, isFolded: true),
                         share: share) {
            Color.clear.frame(maxWidth: .infinity)
            part(.shuffle, 36, "shuffle")
            part(.steps, 116, "play")
            part(.repeats, 36, "repeat")
            part(.lyrics, 36, "lyrics")
            part(.extras, 36, "upNext")
            part(.extras, 72, "rate")
            part(.extras, 72, "more")
        }
        let view = NSHostingView(rootView: row.frame(width: now, height: 54))
        view.frame = NSRect(x: 0, y: 0, width: now, height: 54)
        view.layoutSubtreeIfNeeded()
        return seen.x
    }

    /// Play went right and then left again as Up Next opened, 75 pt too far as it closed.
    @Test func theButtonsGoOneWay() throws {
        let way = stride(from: 0, through: 1, by: 0.05).map { places($0) }
        for name in ["play", "upNext", "more"] {
            let x = try way.map { try #require($0[name]) }
            #expect(zip(x, x.dropFirst()).allSatisfy { $0 > $1 }, "\(name): \(x)")
        }
        #expect(way[0]["play"] == 412, "in the middle")
        let end = try #require(way.last)
        #expect(end["play"]! + 116 + 14 == end["upNext"], "beside the others")
    }
}
