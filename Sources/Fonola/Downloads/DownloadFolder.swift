import AppKit
import os
import WidgetShared

/// Where downloads are saved: `~/Music/Fonola`, which the sandbox lets the app into, or a folder picked in Settings.
/// macOS lets the app into that one because it was picked; a bookmark carries the permission to the next launch. Songs
/// saved before stay in the folder they're in, so the bookmark of every folder ever picked is kept.
enum DownloadFolder {
    static let key = "downloadFolder"
    /// The current folder's: all that Fonola 1.0 and older read.
    static let bookmarkKey = "downloadFolderBookmark"
    /// Every picked folder's, by its path.
    static let bookmarksKey = "downloadFolderBookmarks"
    static let standard = URL(filePath: realHome, directoryHint: .isDirectory)
        .appending(path: "Music/Fonola", directoryHint: .isDirectory)

    /// The folders macOS lets the app into now, by the path they were picked at.
    private static let unlocked = OSAllocatedUnfairLock(initialState: [String: URL]())

    static var current: URL {
        UserDefaults.standard.string(forKey: key).map { URL(filePath: $0, directoryHint: .isDirectory) } ?? standard
    }

    /// `folder` comes from the open panel, which gave the app permission until it quits.
    static func choose(_ folder: URL, in defaults: UserDefaults = .standard) {
        var all = bookmarks(in: defaults)   // with the one it replaces
        let path = folder.path(percentEncoded: false)
        let bookmark = try? folder.bookmarkData(options: .withSecurityScope)
        if let bookmark { all[path] = bookmark }
        defaults.set(all, forKey: bookmarksKey)
        defaults.set(path, forKey: key)
        defaults.set(bookmark, forKey: bookmarkKey)
    }

    /// Every folder picked so far that's there, for as long as the app runs. At launch, and when a drive is connected.
    /// Only the current folder's server is connected to for it, and only at launch.
    @discardableResult
    static func unlock(in defaults: UserDefaults = .standard, connecting: Bool = true) -> [URL] {
        let current = defaults.string(forKey: key)
        return bookmarks(in: defaults).compactMap { path, bookmark in
            var isStale = false
            let options: URL.BookmarkResolutionOptions = connecting && path == current
                ? .withSecurityScope : [.withSecurityScope, .withoutMounting, .withoutUI]
            guard let folder = try? URL(resolvingBookmarkData: bookmark, options: options,
                                        bookmarkDataIsStale: &isStale),
                  folder.startAccessingSecurityScopedResource() else { return nil }
            // A drive that was away and is back needs it anew; the permission from before is given up.
            unlocked.withLock { $0.updateValue(folder, forKey: path) }?.stopAccessingSecurityScopedResource()
            if isStale, let new = try? folder.bookmarkData(options: .withSecurityScope) {
                var all = bookmarks(in: defaults)
                all[path] = new
                defaults.set(all, forKey: bookmarksKey)
                if path == defaults.string(forKey: key) { defaults.set(new, forKey: bookmarkKey) }
            }
            return folder
        }
    }

    /// From launch on: a drive connected later has its folder unlocked then, off the main thread, as it can be slow.
    @discardableResult
    static func unlockWhenConnected(
        in defaults: UserDefaults = .standard, center: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) -> any NSObjectProtocol {
        nonisolated(unsafe) let defaults = defaults   // any thread may use it, but it doesn't say so
        return center.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: nil) { _ in
            Task.detached(priority: .utility) { unlock(in: defaults, connecting: false) }
        }
    }

    static func isUnlocked(_ folder: URL) -> Bool {
        unlocked.withLock { $0[folder.path(percentEncoded: false)] != nil }
    }

    /// An older version keeps only the last folder's, in a key of its own: that one is added, and goes first, as it may
    /// have been picked again since.
    private static func bookmarks(in defaults: UserDefaults) -> [String: Data] {
        var all = defaults.dictionary(forKey: bookmarksKey) as? [String: Data] ?? [:]
        if let path = defaults.string(forKey: key), let last = defaults.data(forKey: bookmarkKey) { all[path] = last }
        return all
    }
}
