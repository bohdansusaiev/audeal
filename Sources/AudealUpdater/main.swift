import Foundation

// AudealUpdater.xpc, inside Audeal.app: launchd starts it when Audeal connects, outside Audeal's sandbox. Kept to what
// the sandbox forbids, which is replacing the app and reopening it.
let updater = Updater()
let listener = NSXPCListener.service()
listener.delegate = updater
listener.resume()
