import Foundation

/// Where GantryCore writes the few lines it has to say for itself (a regex that ran out of
/// time). The core imports only Foundation, so it cannot reach the system log on its own: the
/// app points `sink` at its logger before anything else runs. Until then, and in tests and
/// command-line use, lines go to standard error.
///
/// A line is passed without the "Gantry: " prefix; the sink adds it. Nothing passed here may
/// hold a link's query string: put links through `IncomingLink.forLog` first.
public enum CoreLog {
    private static let lock = NSLock()
    private static var current: (String) -> Void = standardError

    /// Safe to read and set from any thread. The sink itself is called outside the lock, from
    /// whichever thread logged, so it must be safe to call from any thread too.
    public static var sink: (String) -> Void {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }

    /// The sink in place until one is set.
    public static func standardError(_ message: String) {
        FileHandle.standardError.write(Data("Gantry: \(message)\n".utf8))
    }

    static func write(_ message: String) {
        sink(message)
    }
}
