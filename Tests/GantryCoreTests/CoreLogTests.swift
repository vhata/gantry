import Foundation
import Testing

@testable import GantryCore

/// Collects lines from any thread.
private final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func add(_ line: String) { lock.withLock { lines.append(line) } }
    var all: [String] { lock.withLock { lines } }
}

/// The sink is shared by the whole process, so the tests that replace it take turns.
@Suite(.serialized) struct CoreLogTests {
    @Test func linesGoToTheSinkThatWasSet() {
        let lines = Lines()
        let before = CoreLog.sink
        defer { CoreLog.sink = before }
        CoreLog.sink = { lines.add($0) }
        CoreLog.write("a line with 100% in it")
        #expect(lines.all.contains("a line with 100% in it"))
    }

    @Test func aRegexThatRunsOutOfTimeSaysSoThroughTheSink() {
        let pattern = #"^https://(\w+\.?)+\.corp\.example\.com/"#
        let link = "https://" + String(repeating: "a", count: 40) + "/path?token=secret"
        let lines = Lines()
        let before = CoreLog.sink
        defer { CoreLog.sink = before }
        CoreLog.sink = { lines.add($0) }
        // Its own record of slow patterns: other tests run this pattern through the shared one,
        // and whichever came first would take the only line.
        #expect(!RegexSearch.matches(pattern, in: link, slow: SlowPatterns()))
        let said = lines.all.filter { $0.contains(pattern) }
        #expect(!said.isEmpty)
        // The rule's pattern is named; the link it was tried on is not.
        #expect(said.allSatisfy { $0.contains("50 ms") && !$0.contains("secret") && !$0.contains("aaaa") })
    }

    @Test func theSinkCanBeSetAndUsedFromManyThreadsAtOnce() {
        let lines = Lines()
        let before = CoreLog.sink
        defer { CoreLog.sink = before }
        DispatchQueue.concurrentPerform(iterations: 200) { index in
            if index % 2 == 0 { CoreLog.sink = { lines.add($0) } }
            CoreLog.write("line \(index)")
        }
        // Nothing crashed on a half-written closure, and the sink left in place still works.
        CoreLog.write("after")
        #expect(lines.all.contains("after"))
    }

    @Test func aRegexThatKeepsRunningOutOfTimeSaysSoOnce() {
        let pattern = #"^https://(\w+\.?)+\.once\.example\.com/"#
        let slow = SlowPatterns()
        let lines = Lines()
        let before = CoreLog.sink
        defer { CoreLog.sink = before }
        CoreLog.sink = { lines.add($0) }
        for length in [40, 41, 42] {
            let link = "https://" + String(repeating: "a", count: length) + "/path"
            // Every link is still searched and still not matched; only the line is held back.
            #expect(!RegexSearch.matches(pattern, in: link, slow: slow))
        }
        #expect(slow.timesOverBudget(pattern) == 3)
        #expect(lines.all.filter { $0.contains(pattern) }.count == 1)
        // The pattern goes on matching the links it is quick on.
        #expect(RegexSearch.matches(pattern, in: "https://a.b.once.example.com/x", slow: slow))
    }

    @Test func eachSlowPatternGetsItsOwnLine() {
        let first = #"^https://(\w+\.?)+\.first\.example\.com/"#
        let second = #"^https://(\w+\.?)+\.second\.example\.com/"#
        let link = "https://" + String(repeating: "a", count: 40) + "/path"
        let slow = SlowPatterns()
        let lines = Lines()
        let before = CoreLog.sink
        defer { CoreLog.sink = before }
        CoreLog.sink = { lines.add($0) }
        for pattern in [first, second, first, second] {
            #expect(!RegexSearch.matches(pattern, in: link, slow: slow))
        }
        #expect(lines.all.filter { $0.contains(first) }.count == 1)
        #expect(lines.all.filter { $0.contains(second) }.count == 1)
    }

    @Test func aPatternSlowOnManyThreadsAtOnceSaysSoOnce() {
        let pattern = #"^https://(\w+\.?)+\.threads\.example\.com/"#
        let link = "https://" + String(repeating: "a", count: 40) + "/path"
        let slow = SlowPatterns()
        let lines = Lines()
        let before = CoreLog.sink
        defer { CoreLog.sink = before }
        CoreLog.sink = { lines.add($0) }
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            #expect(!RegexSearch.matches(pattern, in: link, slow: slow))
        }
        #expect(slow.timesOverBudget(pattern) == 8)
        #expect(lines.all.filter { $0.contains(pattern) }.count == 1)
    }

    /// Through the matcher, which uses the record the app uses. The pattern is this test's own,
    /// so no other test can have used up its line.
    @Test func aSlowRuleSaysSoOnceHoweverManyLinksReachIt() {
        let pattern = #"^https://(\w+\.?)+\.rule\.example\.com/"#
        let rule = Rule(patterns: [URLPattern(kind: .regex, value: pattern)], action: .prompt)
        var config = Config()
        config.rules = [rule]
        let lines = Lines()
        let before = CoreLog.sink
        defer { CoreLog.sink = before }
        CoreLog.sink = { lines.add($0) }
        for length in [40, 41, 42] {
            let link = URL(string: "https://" + String(repeating: "a", count: length) + "/path")!
            #expect(Router.plan(for: link, sourceApp: nil, config: config).resolution.rule == nil)
        }
        #expect(lines.all.filter { $0.contains(pattern) }.count == 1)
    }
}
