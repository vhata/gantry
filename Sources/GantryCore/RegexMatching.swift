import Foundation

/// Compiled regular expressions, keyed by pattern text, so a rule is compiled once rather than
/// for every link. Patterns that do not compile are remembered too. Safe to use from any thread.
final class RegexCache: @unchecked Sendable {
    static let shared = RegexCache()

    /// Settings can be edited for as long as the app runs, so the cache is emptied when it
    /// reaches this many patterns instead of growing without end.
    let capacity: Int
    private let lock = NSLock()
    private var compiled: [String: NSRegularExpression?] = [:]
    private var compilations = 0

    init(capacity: Int = 256) {
        self.capacity = max(1, capacity)
    }

    /// The case-insensitive expression for `pattern`, or nil if it is not a valid regex.
    func expression(for pattern: String) -> NSRegularExpression? {
        lock.lock()
        defer { lock.unlock() }
        if let known = compiled[pattern] { return known }
        if compiled.count >= capacity { compiled.removeAll(keepingCapacity: true) }
        let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        compilations += 1
        compiled[pattern] = .some(expression)
        return expression
    }

    /// How many times a pattern has been compiled, valid or not.
    var compilationCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return compilations
    }
}

/// The patterns that have run out of their time budget since launch, so that each is reported in
/// the log once and not once for every link that reaches its rule. Safe to use from any thread.
final class SlowPatterns: @unchecked Sendable {
    static let shared = SlowPatterns()

    /// Settings can be edited for as long as the app runs, so the record is emptied when it
    /// reaches this many patterns instead of growing without end. A pattern that is still slow
    /// after that is reported once more.
    let capacity: Int
    private let lock = NSLock()
    private var timesOver: [String: Int] = [:]

    init(capacity: Int = 256) {
        self.capacity = max(1, capacity)
    }

    /// Notes that `pattern` ran out of time, and says whether this is the first time it has.
    func noteOverBudget(_ pattern: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let times = timesOver[pattern] {
            timesOver[pattern] = times + 1
            return false
        }
        if timesOver.count >= capacity { timesOver.removeAll(keepingCapacity: true) }
        timesOver[pattern] = 1
        return true
    }

    /// How many searches for `pattern` have run out of time.
    func timesOverBudget(_ pattern: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return timesOver[pattern] ?? 0
    }
}

enum RegexOutcome: Equatable, Sendable {
    case matched
    case noMatch
    /// The pattern is not a valid regular expression.
    case invalid
    /// The search was abandoned because it ran past its time budget.
    case overBudget
}

enum RegexSearch {
    /// The longest one pattern may spend on one link. Ordinary patterns finish in well under a
    /// millisecond; only a pattern that backtracks catastrophically gets anywhere near this.
    static let defaultBudget: TimeInterval = 0.05

    /// Searches `text` for `pattern`, case-insensitively, giving up after `budget` seconds.
    ///
    /// `NSRegularExpression` has no timeout of its own. With `.reportProgress` it calls the block
    /// at intervals during a long search, and setting `stop` there abandons the search, so the
    /// budget needs no second thread.
    static func search(
        _ pattern: String,
        in text: String,
        budget: TimeInterval = defaultBudget,
        cache: RegexCache = .shared
    ) -> RegexOutcome {
        guard let expression = cache.expression(for: pattern) else { return .invalid }
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        var outcome = RegexOutcome.noMatch
        let range = NSRange(text.startIndex..., in: text)
        expression.enumerateMatches(in: text, options: [.reportProgress], range: range) { result, _, stop in
            if result != nil {
                outcome = .matched
                stop.pointee = true
            } else if ProcessInfo.processInfo.systemUptime >= deadline {
                outcome = .overBudget
                stop.pointee = true
            }
        }
        return outcome
    }

    /// The yes-or-no answer rules need. A pattern that runs out of budget does not match, and
    /// says so in the log so the rule does not fail without a trace.
    ///
    /// Only the log line is limited to once per launch (`slow`). The search itself is made again
    /// for every link, though it costs the whole budget each time it fails: a pattern that is
    /// slow on one link is usually quick on the links it was written for, and skipping it would
    /// stop the rule matching those.
    static func matches(_ pattern: String, in text: String, slow: SlowPatterns = .shared) -> Bool {
        switch search(pattern, in: text) {
        case .matched:
            return true
        case .noMatch, .invalid:
            return false
        case .overBudget:
            guard slow.noteOverBudget(pattern) else { return false }
            let milliseconds = Int(defaultBudget * 1000)
            CoreLog.write(
                "regex \(pattern) took longer than \(milliseconds) ms on a link and was treated as not matching;"
                    + " this is logged once for each pattern until Gantry is restarted")
            return false
        }
    }
}
