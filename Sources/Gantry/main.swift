import AppKit
import GantryCore

// Before anything can log: the core's lines go where the app's do.
CoreLog.sink = { log($0) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
