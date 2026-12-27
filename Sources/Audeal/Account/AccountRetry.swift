import Foundation
import YTMKit

extension Account {
    /// A library read at sign-in, tried again after `pause` and twice that: YouTube Music now and then answers one
    /// with a 500, and nothing reads the playlists again this launch. Then the alert says why the sidebar is empty.
    func retrying(_ what: String, pause: Duration = .seconds(2), _ read: () async throws -> Void) async {
        for attempt in 1...3 {
            do {
                return try await read()
            } catch {
                if Task.isCancelled { return }
                if attempt == 3 { return fail(what, error) }
                devLog("\(what) failed, trying again: \(error.localizedDescription)")
                try? await Task.sleep(for: pause * attempt)
            }
        }
    }

    /// The account's name and picture, tried again likewise. That the session has ended is an answer.
    func accountInfo(pause: Duration = .seconds(2)) async -> Result<AccountInfo, Error> {
        for attempt in 1... {
            do {
                return .success(try await ytm.account())
            } catch {
                if case YTMError.signedOut = error { return .failure(error) }
                if Task.isCancelled || attempt == 3 { return .failure(error) }
                devLog("load the account failed, trying again: \(error.localizedDescription)")
                try? await Task.sleep(for: pause * attempt)
            }
        }
        return .failure(CancellationError())
    }
}

extension Result where Success == AccountInfo, Failure == Error {
    /// Not that the session has ended: the rest of the library may still come.
    var failedInPassing: Bool {
        switch self {
        case .success, .failure(YTMError.signedOut): false
        case .failure: true
        }
    }
}
