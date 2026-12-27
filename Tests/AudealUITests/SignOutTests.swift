import Foundation
import Synchronization
import Testing
import YTMKit
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    /// Signed out of while macOS was still asking about its Keychain item, an account came back into use, listed nowhere.
    @Test func anAccountSignedOutOfWhileItOpensStaysOut() async throws {
        try await TestWindow.with(FakeYouTube.Library()) { _ in
            let asked = DispatchSemaphore(value: 0), answer = DispatchSemaphore(value: 0)
            let reads = Mutex(0)
            let account = Account(sessions: SavedSessions(read: { _ in
                reads.withLock { $0 += 1 }
                asked.signal()
                answer.wait()
                return "SAPISID=first"
            }, write: { _, _ in true }))
            let first = try #require(account.accounts.first)
            let opening = Task { await account.use(Identity(account: first.id)) }
            while reads.withLock({ $0 }) == 0 { try await Task.sleep(for: .milliseconds(5)) }
            await account.signOut(first.id)
            answer.signal()
            await opening.value
            #expect(account.accounts.isEmpty)
            #expect(account.identity == nil)
            #expect(account.problem == nil)
        }
    }

    /// YouTube Music now and then answers with a 500. One for the account's name, at launch, called off the playlists and
    /// Liked Songs on their way too, and nothing asked for them again until the next launch.
    @Test func oneFailedAnswerAtLaunchLosesNothing() async throws {
        try await TestWindow.with(Self.small) { audeal in
            let account = audeal.account, identity = try #require(account.identity)
            let playlists = account.playlists.count
            #expect(playlists > 0)
            FakeYouTube.fail("account/account_menu", times: 1)
            await account.use(identity, cookies: "SAPISID=test; __Secure-3PAPISID=test")
            #expect(account.info != nil)
            #expect(account.playlists.count == playlists)
            #expect(account.problem == nil, "\(account.problem ?? "")")
            #expect(FakeYouTube.asked.count { $0 == "account/account_menu" } >= 2)
        }
    }

    /// Songs found as one account don't play on for the next.
    @Test func anotherAccountFindsItsOwnSongs() async throws {
        try await TestWindow.with(Self.small) { audeal in
            let asked = Mutex(0)
            let player = Player(resolve: { _ in
                asked.withLock { $0 += 1 }
                return .local(URL(filePath: "/none.mov"), duration: 9, loudnessDb: nil)
            })
            player.findStreams(as: audeal.account)
            for (id, times) in [("a", 1), ("b", 2), ("a", 2)] {
                player.expect(id)
                try await Task.sleep(for: .milliseconds(200))
                #expect(asked.withLock(\.self) == times)
            }
            await audeal.account.signOut()
            try await audeal.settle()
            player.expect("b")
            for _ in 0..<200 where asked.withLock(\.self) < 3 { try await Task.sleep(for: .milliseconds(10)) }
            #expect(asked.withLock(\.self) == 3)
        }
    }
}
