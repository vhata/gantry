import Foundation
import GantryCore
import os

// The one way anything in the app writes a log line. Foundation's own logging call will not
// do: the unified log records every line from it as `<private>`, so a search finds nothing, and
// scripts/check-logging.sh refuses it. GantryCore reaches these functions through
// `CoreLog.sink`, which main.swift sets before anything else runs.

private let systemLog = Logger(subsystem: "net.vhata.gantry", category: "links")

/// `os.Logger` writes nothing to standard error, and standard error is how a copy run from a
/// shell is read. A copy started by the system has the null device there.
private let standardErrorIsRead: Bool = {
    var ours = stat()
    var null = stat()
    guard fstat(STDERR_FILENO, &ours) == 0, stat("/dev/null", &null) == 0 else { return false }
    return ours.st_dev != null.st_dev || ours.st_ino != null.st_ino
}()

/// Writes a line to the system log, readable there, and to standard error when that leads
/// somewhere. Safe to call from any thread.
///
/// The line is public, so it must not hold a link's query string (use `logDropped`, or
/// `IncomingLink.forLog`) or values quoted from the settings file.
func log(_ message: String) {
    systemLog.notice("Gantry: \(message, privacy: .public)")
    if standardErrorIsRead { CoreLog.standardError(message) }
}

/// Every link that ends up nowhere is logged through here, so `log show` can answer "where did
/// my link go?" with one search for "dropped". The link is logged without its query, fragment
/// or login (`IncomingLink.forLog`), because those can carry sign-in tokens.
func logDropped(_ link: String, because reason: String) {
    log("dropped \(IncomingLink.forLog(link)): \(reason)")
}
