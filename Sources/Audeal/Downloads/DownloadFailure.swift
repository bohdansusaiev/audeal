import AVFoundation
import YTMKit

/// What a failed download means for the ones after it.
extension Downloads {
    /// Whether YouTube won't ever give the song, so there's no use in asking again.
    nonisolated static func isFinal(_ error: any Error) -> Bool {
        switch error {
        case DownloadError.streamOnly, YTMError.unplayable, YTMError.ageRestricted, YTMError.premiumOnly,
             YTMError.gone: true
        default: false
        }
    }

    /// Whether the next song would most likely fail as well, and this one work later: no connection, a server that's
    /// down or has had enough of Audeal, a full disk.
    nonisolated static func isPassing(_ error: any Error) -> Bool {
        switch error {
        case YTMError.http(let status, _): status == 403 || status == 429 || (500...599).contains(status)
        case DownloadError.interrupted: true   // how a refusal (403, 429…) in the middle of a file comes
        default: isOutOfSpace(error) || chain(of: error).contains { $0.domain == NSURLErrorDomain }
        }
    }

    nonisolated static func isOutOfSpace(_ error: any Error) -> Bool {
        chain(of: error).contains { error in
            switch error.domain {
            case NSCocoaErrorDomain: error.code == CocoaError.fileWriteOutOfSpace.rawValue
            case NSPOSIXErrorDomain: error.code == Int(ENOSPC)
            case AVFoundationErrorDomain: error.code == AVError.diskFull.rawValue
            default: false
            }
        }
    }

    /// The error and those under it: AVFoundation and FileManager wrap them.
    nonisolated private static func chain(of error: any Error) -> [NSError] {
        Array(sequence(first: error as NSError) { $0.userInfo[NSUnderlyingErrorKey] as? NSError }.prefix(8))
    }
}
