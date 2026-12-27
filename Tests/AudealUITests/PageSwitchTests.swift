import AppKit
import Testing
@testable import TestSupport
@testable import Audeal

extension WindowTests {
    /// A page takes another's place in one frame: it used to come in lower and slide up.
    @Test func aPageOpensWhereItStays() async throws {
        try await TestWindow.with(Self.small, animates: true) { audeal in
            try await audeal.open("explore")
            for page in ["home", "explore", "albums", "home"] {
                let old = audeal.page
                NotificationCenter.default.post(name: .devUI, object: nil, userInfo: ["page": page])
                var frames: [CGRect] = []
                let start = Date.now
                while Date.now.timeIntervalSince(start) < 0.5 {
                    audeal.window.layoutIfNeeded()
                    if let new = audeal.page, new !== old { frames.append(new.convert(new.bounds, to: nil)) }
                    try await Task.sleep(for: .milliseconds(8))
                }
                #expect(!frames.isEmpty, "\(page) opened")
                #expect(Set(frames.map(\.debugDescription)).count <= 1, "\(page) moved as it opened")
            }
        }
    }
}
