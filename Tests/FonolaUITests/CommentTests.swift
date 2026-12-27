import Testing
@testable import Fonola

extension WindowTests {
    /// The replies' answer crashed the app: their thread was written to and read in the same line.
    @Test func aCommentsRepliesOpen() async throws {
        try await TestWindow.with(Self.small) { _ in
            let comments = SongComments()
            let comment = try #require(try await ytm.comments("COMMENTS").comments.first)
            await comments.toggleReplies(comment)
            #expect(comments.openThreads == [comment.id])
            #expect(comments.threads[comment.id]?.replies.map(\.author) == ["@listener1", "@listener2"])
            #expect(comments.threads[comment.id]?.isLoading == false)
            #expect(comments.threads[comment.id]?.continuation != nil, "Show More Replies")
            await comments.moreReplies(comment.id)
            #expect(comments.threads[comment.id]?.replies.count == 2, "each reply once")
            await comments.toggleReplies(comment)
            #expect(comments.openThreads.isEmpty)
        }
    }
}
