import Testing
@testable import TestSupport
@testable import Fonola

/// Changes to a playlist, and Undo.
extension WindowTests {
    /// Without an end to it, a key held down kept a list of the playlist for each repeat.
    @Test func undoKeepsThirtySteps() async throws {
        try await TestWindow.with(FakeYouTube.Library()) { fonola in
            let undo = try #require(fonola.account.saver.undoManager)
            #expect(undo.levelsOfUndo == 30)
        }
    }
}
