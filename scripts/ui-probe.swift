// Helpers for looking at a running Gantry from a script. Used by scripts/screenshots.sh.
//   swift scripts/ui-probe.swift windows <pid>     prints "<window id> <layer> <width> <height>" per window
//   swift scripts/ui-probe.swift send <pid> <url>  delivers a link to that process only
// `send` exists because `open <url>` goes to whichever copy macOS considers the default browser,
// which is the installed app, not the build under test.
import AppKit

let arguments = CommandLine.arguments
guard arguments.count >= 3, let pid = pid_t(arguments[2]) else {
    FileHandle.standardError.write(Data("usage: ui-probe.swift windows <pid> | send <pid> <url>\n".utf8))
    exit(2)
}

switch arguments[1] {
case "windows":
    let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []
    for window in windows where (window[kCGWindowOwnerPID as String] as? pid_t) == pid {
        let bounds = (window[kCGWindowBounds as String] as? [String: Any]) ?? [:]
        print(
            window[kCGWindowNumber as String] ?? 0, window[kCGWindowLayer as String] ?? 0,
            bounds["Width"] ?? 0, bounds["Height"] ?? 0)
    }
case "send" where arguments.count == 4:
    let event = NSAppleEventDescriptor(
        eventClass: AEEventClass(kInternetEventClass), eventID: AEEventID(kAEGetURL),
        targetDescriptor: NSAppleEventDescriptor(processIdentifier: pid),
        returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    event.setParam(NSAppleEventDescriptor(string: arguments[3]), forKeyword: AEKeyword(keyDirectObject))
    do {
        _ = try event.sendEvent(options: [.noReply], timeout: 5)
    } catch {
        FileHandle.standardError.write(Data("ui-probe: could not send the link: \(error)\n".utf8))
        exit(1)
    }
default:
    FileHandle.standardError.write(Data("usage: ui-probe.swift windows <pid> | send <pid> <url>\n".utf8))
    exit(2)
}
