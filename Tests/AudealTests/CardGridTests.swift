import CoreGraphics
import Testing
@testable import Audeal

@Suite struct CardGridTests {
    private func glide(_ share: CGFloat, isOneRow: Bool) -> CardGlide {
        CardGlide(PageGlide(wide: 990, narrow: 654, share: share), across: ShelfView.columns, isOneRow: isOneRow,
                  spacing: 18)
    }

    @Test func aShelfKeepsItsCardsAndSlidesTheRestAway() {
        let start = glide(0, isOneRow: true), end = glide(1, isOneRow: true)
        #expect(start.columns == 6 && end.columns == 6)
        #expect(start.width == 150 && end.width == 150)
        #expect((0..<6).allSatisfy { start.opacity($0) == 1 })
        #expect((0..<4).allSatisfy { end.opacity($0) == 1 })
        #expect(end.opacity(4) == 0 && end.opacity(5) == 0)
    }

    @Test func aGridFadesOnlyWhatChangesPlaces() {
        #expect(glide(0.4, isOneRow: false).columns == 6)
        #expect(glide(0.6, isOneRow: false).columns == 4)
        let middle = glide(0.5, isOneRow: false)
        #expect((0..<4).allSatisfy { middle.opacity($0) == 1 })
        #expect((4..<30).allSatisfy { middle.opacity($0) == 0 })
        #expect((0..<30).allSatisfy { glide(1, isOneRow: false).opacity($0) == 1 })
    }

    @MainActor @Test func theGlideEndsWithThePanel() throws {
        func glide(_ now: CGFloat) -> PageGlide? {
            PageRoom.glide(from: [260, 16], to: [260, 340], now: now, windowWidth: 1200)
        }
        let start = try #require(glide(276))
        #expect(start.share == 0 && start.narrows && start.wide == 908 && start.narrow == 584)
        #expect(glide(600) == nil)
        let back = try #require(PageRoom.glide(from: [260, 340], to: [260, 16], now: 438, windowWidth: 1200))
        #expect(back.share == 0.5 && !back.narrows)
        #expect(PageRoom.glide(from: [260, 16], to: [260, 16], now: 276, windowWidth: 1200) == nil)
    }

    @Test func lengthsAreShort() {
        #expect("22 songs · 1 hour, 20 minutes".shortLengths == "22 songs · 1 hr, 20 min")
        #expect("143 songs · 7+ hours".shortLengths == "143 songs · 7+ hr")
        #expect("1 song · 50 seconds".shortLengths == "1 song · 50 sec")
        #expect("Rush hour".shortLengths == "Rush hour")
    }
}
