import Foundation
import Testing
@testable import Audeal

@MainActor
struct ConnectionTests {
    @Test func saysWhenItsBackOnce() async throws {
        let connection = Connection(isOnline: false)
        var times = 0
        connection.whenBack { times += 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(times == 0)
        connection.changed(to: true)
        for _ in 0..<500 where times == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(times == 1)
        for isOnline in [false, true] {
            connection.changed(to: isOnline)
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(times == 1)
    }

    /// Lost and back before the failure was noticed: it isn't waited for in vain.
    @Test func isBackAlready() async {
        await withCheckedContinuation { done in
            _ = Connection(isOnline: true).whenBack { done.resume() }
        }
    }

    @Test func aConnectionThatDoesntHoldIsntBack() async throws {
        let connection = Connection(isOnline: false, settling: .milliseconds(300))
        var times = 0
        connection.whenBack { times += 1 }
        await Task.yield()
        connection.changed(to: true)
        try await Task.sleep(for: .milliseconds(20))
        connection.changed(to: false)
        try await Task.sleep(for: .milliseconds(500))
        #expect(times == 0)
    }

    @Test func canBeCalledOff() async throws {
        let connection = Connection(isOnline: false)
        var times = 0
        connection.whenBack { times += 1 }.cancel()
        connection.changed(to: true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(times == 0)
    }

    @Test func tellsALostConnectionFromARefusal() {
        #expect(Connection.isLost(URLError(.notConnectedToInternet)) && Connection.isLost(URLError(.timedOut)))
        let wrapped = NSError(domain: "AVFoundationErrorDomain", code: -11800,
                              userInfo: [NSUnderlyingErrorKey: URLError(.networkConnectionLost)])
        #expect(Connection.isLost(wrapped))
        #expect(!Connection.isLost(URLError(.cancelled)) && !Connection.isLost(URLError(.noPermissionsToReadFile)))
        #expect(!Connection.isLost(CancellationError()))
    }
}
