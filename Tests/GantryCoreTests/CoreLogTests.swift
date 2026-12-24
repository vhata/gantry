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
        #expect(!RegexSearch.matches(pattern, in: link))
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
}
