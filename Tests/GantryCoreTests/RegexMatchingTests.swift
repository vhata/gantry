import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }

/// Backtracks catastrophically on a host with no dots: unbudgeted, a 26-character host takes
/// about two seconds and every two more characters quadruple it.
private let catastrophic = #"^https://(\w+\.?)+\.corp\.example\.com/"#
private let slowURL = "https://" + String(repeating: "a", count: 40) + "/path"

@Test func catastrophicRegexGivesUpWithinItsBudget() {
    let started = Date()
    let outcome = RegexSearch.search(catastrophic, in: slowURL, cache: RegexCache())
    let elapsed = Date().timeIntervalSince(started)
    #expect(outcome == .overBudget)
    // The budget is 50 ms. Unbudgeted this search would not finish in a lifetime, so a bound
    // loose enough for a busy CI runner still proves the search was cut short.
    #expect(elapsed < 5)
}

@Test func catastrophicRegexRuleDoesNotMatchAndDoesNotHang() {
    let pattern = URLPattern(kind: .regex, value: catastrophic)
    let started = Date()
    #expect(!Matcher.matches(pattern, url: u(slowURL)))
    #expect(Date().timeIntervalSince(started) < 5)
    // The same pattern still matches the links it was written for.
    #expect(Matcher.matches(pattern, url: u("https://a.b.corp.example.com/x")))
}

@Test func catastrophicRuleFallsThroughToLaterRules() {
    let slow = Rule(patterns: [URLPattern(kind: .regex, value: catastrophic)], action: .prompt)
    let next = Rule(patterns: [URLPattern(kind: .contains, value: "/path")], action: .open(Target(bundleID: "b")))
    var config = Config()
    config.rules = [slow, next]
    let resolution = Router.resolve(url: u(slowURL), sourceApp: nil, config: config)
    #expect(resolution.rule?.id == next.id)
}

@Test func searchReportsEachOutcome() {
    let cache = RegexCache()
    #expect(RegexSearch.search(#"^https://example\.com/"#, in: "HTTPS://EXAMPLE.COM/a", cache: cache) == .matched)
    #expect(RegexSearch.search(#"^example\.com"#, in: "https://example.com/", cache: cache) == .noMatch)
    #expect(RegexSearch.search("(", in: "https://example.com/", cache: cache) == .invalid)
}

@Test func compiledPatternsAreReused() {
    let cache = RegexCache()
    let first = cache.expression(for: "^https://a")
    let second = cache.expression(for: "^https://a")
    #expect(first != nil)
    #expect(first === second)
    #expect(cache.compilationCount == 1)

    for _ in 0..<50 {
        #expect(RegexSearch.search("^https://a", in: "https://a.example/", cache: cache) == .matched)
    }
    #expect(cache.compilationCount == 1)

    _ = cache.expression(for: "^https://b")
    #expect(cache.compilationCount == 2)
}

@Test func invalidPatternsAreRememberedToo() {
    let cache = RegexCache()
    #expect(cache.expression(for: "(") == nil)
    #expect(cache.expression(for: "(") == nil)
    #expect(cache.compilationCount == 1)
}

@Test func cacheStartsAgainWhenFull() {
    let cache = RegexCache(capacity: 2)
    _ = cache.expression(for: "a")
    _ = cache.expression(for: "b")
    _ = cache.expression(for: "c")
    #expect(cache.compilationCount == 3)
    // "c" survived the reset; "a" was dropped and compiles again, still correctly.
    _ = cache.expression(for: "c")
    #expect(cache.compilationCount == 3)
    #expect(cache.expression(for: "a") != nil)
    #expect(cache.compilationCount == 4)
}

@Test func cacheIsSafeAcrossThreads() {
    let cache = RegexCache()
    DispatchQueue.concurrentPerform(iterations: 200) { i in
        let outcome = RegexSearch.search(
            "^https://host\(i % 10)\\.", in: "https://host\(i % 10).example/", cache: cache)
        #expect(outcome == .matched)
    }
    #expect(cache.compilationCount == 10)
}

@Test func slowPatternsAreCountedAndOnlyTheFirstTimeIsNew() {
    let slow = SlowPatterns()
    #expect(slow.timesOverBudget("a") == 0)
    #expect(slow.noteOverBudget("a"))
    #expect(!slow.noteOverBudget("a"))
    #expect(slow.noteOverBudget("b"))
    #expect(slow.timesOverBudget("a") == 2)
    #expect(slow.timesOverBudget("b") == 1)
}

@Test func theRecordOfSlowPatternsStartsAgainWhenFull() {
    let slow = SlowPatterns(capacity: 2)
    #expect(slow.noteOverBudget("a"))
    #expect(slow.noteOverBudget("b"))
    #expect(slow.noteOverBudget("c"))
    // "a" was dropped with the rest, so it is new again; "c" is still known.
    #expect(!slow.noteOverBudget("c"))
    #expect(slow.noteOverBudget("a"))
}
