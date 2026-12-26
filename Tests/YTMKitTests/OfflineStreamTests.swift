import Foundation
import Synchronization
import Testing
@testable import YTMKit

/// A song asked for with no connection.
struct OfflineStreamTests {
    /// The account's player was asked too, for as long again, before the music said anything.
    @Test func theAccountsPlayerIsntAskedAsWell() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Unplugged.self]
        let session = URLSession(configuration: configuration)
        let client = YTMClient(session: session, visitors: VisitorStore(load: { nil }, save: { _ in }))
        await client.setAuth(YouTubeSession(cookies: "SAPISID=x; __Secure-3PAPISID=x", session: session) { _ in })
        await #expect(throws: URLError.self) { try await client.resolveStream(videoID: "song") }
        #expect(Unplugged.asked.withLock { $0 } == ["music.youtube.com/", "www.youtube.com/youtubei/v1/player"])
    }
}

/// Every request fails as with no connection; what was asked for.
private final class Unplugged: URLProtocol, @unchecked Sendable {
    static let asked = Mutex<Set<String>>([])
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        if let url = request.url { Self.asked.withLock { _ = $0.insert((url.host() ?? "") + (url.path.isEmpty ? "/" : url.path)) } }
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
}
