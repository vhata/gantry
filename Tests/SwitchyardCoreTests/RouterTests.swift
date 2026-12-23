import Foundation
import Testing

@testable import SwitchyardCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func p(_ kind: MatchKind, _ value: String) -> URLPattern { URLPattern(kind: kind, value: value) }

@Test func domainMatchesSubdomainsOnly() {
    #expect(Matcher.matches(p(.domain, "github.com"), url: u("https://github.com/a/b")))
    #expect(Matcher.matches(p(.domain, "github.com"), url: u("https://gist.GitHub.com/x")))
    #expect(Matcher.matches(p(.domain, "*.github.com"), url: u("https://github.com")))
    #expect(Matcher.matches(p(.domain, "https://github.com/foo"), url: u("https://github.com/bar")))
    #expect(!Matcher.matches(p(.domain, "github.com"), url: u("https://notgithub.com")))
    #expect(!Matcher.matches(p(.domain, "github.com"), url: u("https://example.com/?q=github.com")))
    #expect(!Matcher.matches(p(.domain, ""), url: u("https://example.com")))
}

@Test func textPatterns() {
    #expect(Matcher.matches(p(.contains, "/PULL/"), url: u("https://github.com/a/b/pull/1")))
    #expect(Matcher.matches(p(.prefix, "https://example.com/docs"), url: u("https://example.com/docs/x")))
    #expect(!Matcher.matches(p(.prefix, "example.com"), url: u("https://example.com/")))
    #expect(Matcher.matches(p(.regex, #"^https://[^/]+\.corp\.example\.com/"#), url: u("https://a.corp.example.com/x")))
    #expect(!Matcher.matches(p(.regex, "("), url: u("https://example.com")))
    #expect(!Matcher.isValid(p(.regex, "(")))
}

@Test func wildcards() {
    #expect(Matcher.matches(p(.wildcard, "*.example.com"), url: u("https://a.example.com/any/path")))
    #expect(!Matcher.matches(p(.wildcard, "*.example.com"), url: u("https://example.com/")))
    #expect(Matcher.matches(p(.wildcard, "example.com/admin/*"), url: u("https://example.com/admin/users?x=1")))
    #expect(!Matcher.matches(p(.wildcard, "example.com/admin/*"), url: u("https://example.com/other")))
    #expect(Matcher.matches(p(.wildcard, "http://*"), url: u("http://example.com/")))
    #expect(!Matcher.matches(p(.wildcard, "http://*"), url: u("https://example.com/")))
    #expect(Matcher.matches(p(.wildcard, "a.b.com/x?y=*"), url: u("https://a.b.com/x?y=1")))
    #expect(!Matcher.matches(p(.wildcard, "a.b.com"), url: u("https://axb.com/")))
}

@Test func ruleCombinesPatternsAndSource() {
    let url = u("https://zoom.us/j/1")
    let both = Rule(patterns: [p(.domain, "zoom.us")], sourceApps: ["com.slack"])
    #expect(Matcher.matches(both, url: url, sourceApp: "com.slack"))
    #expect(!Matcher.matches(both, url: url, sourceApp: "com.other"))
    #expect(!Matcher.matches(both, url: url, sourceApp: nil))
    #expect(!Matcher.matches(both, url: u("https://x.com"), sourceApp: "com.slack"))

    let sourceOnly = Rule(sourceApps: ["com.slack"])
    #expect(Matcher.matches(sourceOnly, url: u("https://anything.com"), sourceApp: "com.slack"))

    #expect(!Matcher.matches(Rule(), url: url, sourceApp: "com.slack"))
    #expect(!Matcher.matches(Rule(patterns: [p(.domain, " ")]), url: url, sourceApp: nil))
    #expect(!Matcher.matches(Rule(enabled: false, patterns: [p(.domain, "zoom.us")]), url: url, sourceApp: nil))
}

@Test func routerOrderDefaultAndForce() {
    let chrome = Action.open(Target(bundleID: "chrome", profile: "Profile 1"))
    let firefox = Action.open(Target(bundleID: "firefox"))
    var config = Config()
    config.defaultAction = .open(Target(bundleID: "safari"))
    config.rules = [
        Rule(name: "first", patterns: [p(.contains, "/pull/")], action: chrome),
        Rule(name: "second", patterns: [p(.domain, "github.com")], action: firefox),
    ]
    let pr = u("https://github.com/a/b/pull/1")
    #expect(Router.resolve(url: pr, sourceApp: nil, config: config).action == chrome)
    #expect(Router.resolve(url: pr, sourceApp: nil, config: config).rule?.name == "first")
    #expect(Router.resolve(url: u("https://github.com/a"), sourceApp: nil, config: config).action == firefox)
    #expect(
        Router.resolve(url: u("https://x.com"), sourceApp: nil, config: config)
            == Resolution(action: config.defaultAction, rule: nil))
    #expect(Router.resolve(url: pr, sourceApp: nil, forcePrompt: true, config: config).action == .prompt)
}

@Test func fallbackRulesFollowTheDefaultAction() {
    let safari = Action.open(Target(bundleID: "safari"))
    let firefox = Action.open(Target(bundleID: "firefox"))
    var config = Config()
    config.defaultAction = safari
    config.rules = [
        Rule(name: "maps", patterns: [p(.domain, "maps.google.com")], action: .fallback),
        Rule(name: "google", patterns: [p(.domain, "google.com")], action: firefox),
    ]
    let maps = u("https://maps.google.com/x")
    #expect(Router.resolve(url: maps, sourceApp: nil, config: config).action == safari)
    #expect(Router.resolve(url: maps, sourceApp: nil, config: config).rule?.name == "maps")

    config.defaultAction = .prompt
    #expect(Router.resolve(url: maps, sourceApp: nil, config: config).action == .prompt)

    // A default that points at itself never escapes as `.fallback`.
    config.defaultAction = .fallback
    #expect(Router.resolve(url: maps, sourceApp: nil, config: config).action == .prompt)
    #expect(Router.resolve(url: u("https://x.com"), sourceApp: nil, config: config).action == .prompt)
}
