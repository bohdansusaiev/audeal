import Foundation
import Network
import Observation

/// Whether this Mac has a connection, and word when it's back, for whatever stopped without one. The app shares one.
@MainActor @Observable
final class Connection {
    static let shared = Connection()

    /// True until macOS says otherwise. Not a promise that YouTube answers: only that there's a network to ask over.
    private(set) var isOnline: Bool
    /// How long a connection has to hold before it counts as back: at first, names often can't be looked up yet.
    @ObservationIgnored private let settling: Duration
    @ObservationIgnored private let monitor: NWPathMonitor?

    /// This Mac's own.
    init() {
        isOnline = true
        settling = .seconds(2)
        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            MainActor.assumeIsolated { self?.changed(to: isOnline) }   // it's started on the main queue
        }
        monitor.start(queue: .main)
    }

    /// A pretend one, for tests: `changed(to:)` takes it down and brings it back.
    init(isOnline: Bool, settling: Duration = .zero) {
        self.isOnline = isOnline
        self.settling = settling
        monitor = nil
    }

    deinit { monitor?.cancel() }

    func changed(to isOnline: Bool) {
        guard isOnline != self.isOnline else { return }
        self.isOnline = isOnline
        devLog(isOnline ? "connection: back" : "connection: lost")
    }

    /// Runs `action` once, when there's a connection again; where there is one already (it came back before the
    /// failure was noticed), in a moment. Cancel the task to call it off.
    @discardableResult
    func whenBack(_ action: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        Task {
            while !Task.isCancelled {
                if isOnline {
                    try? await Task.sleep(for: settling)
                    guard !Task.isCancelled else { return }
                    if isOnline { return action() }
                }
                let (changed, change) = AsyncStream.makeStream(of: Void.self)
                withObservationTracking { _ = isOnline } onChange: { change.yield() }
                for await _ in changed { break }   // ends at once when the task is cancelled
            }
        }
    }

    /// Whether something failed for want of a connection, rather than being refused: worth another try once it's back.
    nonisolated static func isLost(_ error: any Error) -> Bool {
        var next: NSError? = error as NSError
        while let error = next {
            if error.domain == NSURLErrorDomain { return lost.contains(URLError.Code(rawValue: error.code)) }
            next = error.userInfo[NSUnderlyingErrorKey] as? NSError   // AVFoundation wraps them
        }
        return false
    }

    nonisolated private static let lost: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost,
        .dnsLookupFailed, .internationalRoamingOff, .callIsActive, .dataNotAllowed, .secureConnectionFailed
    ]
}
