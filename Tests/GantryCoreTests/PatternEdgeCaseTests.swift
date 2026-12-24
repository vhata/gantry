import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func p(_ kind: MatchKind, _ value: String) -> URLPattern { URLPattern(kind: kind, value: value) }
private func hit(_ kind: MatchKind, _ value: String, _ url: String) -> Bool {
    Matcher.matches(p(kind, value), url: u(url))
}

// MARK: URL starts with

@Test func prefixEndingAtTheHostStopsAtTheHost() {
    #expect(hit(.prefix, "https://example.com", "https://example.com"))
    #expect(hit(.prefix, "https://example.com", "https://example.com/"))
    #expect(hit(.prefix, "https://example.com", "https://example.com/a?b=c"))
    #expect(hit(.prefix, "https://example.com", "https://example.com?b=c"))
    #expect(hit(.prefix, "https://example.com", "https://example.com#top"))
    #expect(hit(.prefix, "https://example.com", "https://example.com:8443/a"))
    #expect(hit(.prefix, "https://Example.com", "https://EXAMPLE.com/a"))

    // The same text followed by more host, or sitting in the user part, is another site.
    #expect(!hit(.prefix, "https://example.com", "https://example.com.evil.net/"))
    #expect(!hit(.prefix, "https://example.com", "https://example.community/"))
    #expect(!hit(.prefix, "https://example.com", "https://example.com@evil.net/"))
    #expect(!hit(.prefix, "https://example.com", "https://example.com:x@evil.net/"))
    #expect(!hit(.prefix, "https://example.com", "https://example.com-evil.net/"))
}

@Test func prefixThatAsksForPartOfAHostStillGetsIt() {
    #expect(hit(.prefix, "https://", "https://example.com/"))
    #expect(hit(.prefix, "http", "https://example.com/"))
    #expect(hit(.prefix, "https:", "https://example.com/"))
    #expect(!hit(.prefix, "https://", "http://example.com/"))
    #expect(hit(.prefix, "https://docs.", "https://docs.example.com/a"))
    #expect(hit(.prefix, "http://192.168.", "http://192.168.1.1/"))
    #expect(!hit(.prefix, "https://docs.", "https://docs.x@evil.net/"))
}

@Test func prefixWithAPortMatchesThatPortOnly() {
    #expect(hit(.prefix, "http://localhost:3000", "http://localhost:3000/a"))
    #expect(!hit(.prefix, "http://localhost:3000", "http://localhost:30001/a"))
    #expect(!hit(.prefix, "http://localhost:3000", "http://localhost/a"))
    #expect(hit(.prefix, "http://localhost:", "http://localhost:3000/a"))
    #expect(!hit(.prefix, "http://localhost:", "http://localhost:x@evil.net/a"))
}

@Test func prefixWithAPathIsAPlainPrefix() {
    #expect(hit(.prefix, "https://example.com/docs", "https://example.com/docs"))
    #expect(hit(.prefix, "https://example.com/docs", "https://example.com/docs-old/x"))
    #expect(hit(.prefix, "https://example.com/docs", "https://example.com/docs.html"))
    #expect(hit(.prefix, "https://example.com/?q=", "https://example.com/?q=swift"))
    #expect(!hit(.prefix, "https://example.com/docs", "https://example.com/other"))
}

@Test func prefixIgnoresUserPortTrailingDotAndAMissingSlash() {
    #expect(hit(.prefix, "https://example.com/", "https://example.com"))
    #expect(hit(.prefix, "https://example.com/", "https://example.com?x=1"))
    #expect(hit(.prefix, "https://example.com/docs", "https://example.com:8443/docs/x"))
    #expect(hit(.prefix, "https://example.com/docs", "https://me:secret@example.com/docs/x"))
    #expect(hit(.prefix, "https://example.com/docs", "https://example.com./docs/x"))
    #expect(hit(.prefix, "https://example.com", "https://me@example.com"))
    #expect(hit(.prefix, "https://example.com", "https://example.com./"))
    #expect(!hit(.prefix, "https://example.com/docs", "https://evil.net/docs/x"))
}

// MARK: Domain

@Test func domainPastedWithExtraPartsStillNamesTheHost() {
    #expect(hit(.domain, "me@github.com", "https://github.com/a"))
    #expect(hit(.domain, "github.com?tab=repositories", "https://github.com/a"))
    #expect(hit(.domain, "github.com#readme", "https://github.com/a"))
    #expect(hit(.domain, "https://me:secret@github.com:443/a?b#c", "https://gist.github.com/a"))
    #expect(hit(.domain, "github.com?next=https://example.com/", "https://github.com/a"))
    #expect(!hit(.domain, "github.com?next=https://example.com/", "https://example.com/a"))
    #expect(!hit(.domain, "me@github.com", "https://evil.net/a"))
}

@Test func domainWithAPortMatchesThatPort() {
    #expect(hit(.domain, "github.com:443", "https://github.com/a"))
    #expect(hit(.domain, "github.com:443", "https://gist.github.com:443/a"))
    #expect(hit(.domain, "github.com:80", "http://github.com/a"))
    #expect(hit(.domain, "localhost:3000", "http://localhost:3000/"))
    #expect(!hit(.domain, "localhost:3000", "http://localhost:8080/"))
    #expect(!hit(.domain, "github.com:443", "http://github.com/a"))
    // Without a port in the pattern, the port is not looked at.
    #expect(hit(.domain, "localhost", "http://localhost:8080/"))
}

@Test func domainIgnoresATrailingDot() {
    #expect(hit(.domain, "github.com.", "https://github.com/a"))
    #expect(hit(.domain, "github.com", "https://github.com./a"))
    #expect(hit(.domain, "github.com.", "https://gist.github.com./a"))
    #expect(!hit(.domain, "github.com.", "https://github.com.evil.net/a"))
    #expect(!hit(.domain, ".", "https://github.com/a"))
}

@Test func domainTypedInUnicodeMatchesItsPunycodeForm() {
    #expect(hit(.domain, "bücher.de", "https://xn--bcher-kva.de/a"))
    #expect(hit(.domain, "BÜCHER.de", "https://shop.xn--bcher-kva.de/a"))
    #expect(hit(.domain, "*.bücher.de", "https://bücher.de/a"))
    #expect(hit(.domain, "xn--bcher-kva.de", "https://bücher.de/a"))
    #expect(!hit(.domain, "bücher.de", "https://bucher.de/a"))
}

@Test func domainMatchesAnIPv6Host() {
    #expect(hit(.domain, "[::1]", "http://[::1]/a"))
    #expect(hit(.domain, "[::1]:8080", "http://[::1]:8080/a"))
    #expect(!hit(.domain, "[::1]:8080", "http://[::1]:9090/a"))
}

// MARK: Wildcard

@Test func wildcardWithAPathMatchesTheBareSite() {
    #expect(hit(.wildcard, "example.com/*", "https://example.com"))
    #expect(hit(.wildcard, "example.com/*", "https://example.com?x=1"))
    #expect(hit(.wildcard, "https://example.com/*", "https://example.com"))
    #expect(!hit(.wildcard, "example.com/a/*", "https://example.com"))
}

@Test func wildcardWithAPathIgnoresUserPortAndTrailingDot() {
    #expect(hit(.wildcard, "example.com/admin/*", "https://example.com:8443/admin/users"))
    #expect(hit(.wildcard, "example.com/admin/*", "https://me:secret@example.com/admin/users"))
    #expect(hit(.wildcard, "example.com/admin/*", "https://me@example.com:8443/admin/users"))
    #expect(hit(.wildcard, "example.com/admin/*", "https://example.com./admin/users"))
    #expect(hit(.wildcard, "https://example.com/admin/*", "https://example.com:8443/admin/users"))
    #expect(hit(.wildcard, "https://example.com/admin/*", "https://me@example.com/admin/users"))
    #expect(hit(.wildcard, "*.example.com", "https://a.example.com./x"))
    // A port written in the pattern still has to be in the URL.
    #expect(hit(.wildcard, "example.com:8443/admin/*", "https://example.com:8443/admin/users"))
    #expect(!hit(.wildcard, "example.com:8443/admin/*", "https://example.com/admin/users"))
    #expect(!hit(.wildcard, "example.com/admin/*", "https://evil.net:8443/admin/users"))
}

@Test func wildcardWithASchemeLaterInItIsNotAWholeURLPattern() {
    #expect(hit(.wildcard, "example.com/login?next=https://*", "https://example.com/login?next=https://a.b/c"))
    #expect(hit(.wildcard, "example.com/go/https://*", "http://example.com/go/https://a.b/c"))
    #expect(!hit(.wildcard, "example.com/login?next=https://*", "https://other.com/login?next=https://a.b/c"))
    // Patterns that did match the whole URL keep doing so.
    #expect(hit(.wildcard, "*://example.com/*", "https://example.com/a"))
    #expect(hit(.wildcard, "http*/login?next=https://*", "https://example.com/login?next=https://a.b/c"))
    #expect(hit(.wildcard, "*/login?next=https://*", "https://example.com/login?next=https://a.b/c"))
}

// MARK: Text typed as it reads

@Test func textTypedUnencodedMatchesTheEncodedURL() {
    #expect(hit(.contains, "/my docs/", "https://example.com/my%20docs/a"))
    #expect(hit(.contains, "café", "https://example.com/caf%C3%A9"))
    #expect(hit(.contains, "café", "https://example.com/caf%c3%a9"))
    #expect(hit(.contains, "/my%20docs/", "https://example.com/my%20docs/a"))
    #expect(hit(.prefix, "https://example.com/my docs", "https://example.com/my%20docs/a"))
    #expect(hit(.wildcard, "example.com/my docs/*", "https://example.com/my%20docs/a"))
}

@Test func encodedURLCharactersAreNotDecodedForMatching() {
    // The URL is compared as it is written: an encoded slash is not a slash.
    #expect(!hit(.contains, "/pull/", "https://example.com/a%2Fpull%2F1"))
    #expect(hit(.contains, "%2Fpull%2F", "https://example.com/a%2fpull%2f1"))
    #expect(!hit(.contains, "a b", "https://example.com/a+b"))
}

// MARK: What the rule editor is told

@Test func regexValidityUsesTheOptionsUsedForMatching() {
    #expect(Matcher.isValid(p(.regex, #"^https://[^/]+\.example\.com/"#)))
    #expect(!Matcher.isValid(p(.regex, "(")))
    #expect(!Matcher.isValid(p(.regex, "  [a-  ")))
    // Valid means the expression the matcher will use compiles, so the two cannot disagree.
    for text in ["(", "a{2,1}", "[z-a]", "(?i)x", "x(?-i)y", #"\p{Lu}+"#, "(?<n>a)\\k<n>"] {
        let compiles = RegexSearch.search(text, in: "https://example.com", cache: RegexCache()) != .invalid
        #expect(Matcher.isValid(p(.regex, text)) == compiles, "\(text)")
    }
}

@Test func patternsThatCanNeverMatchAreReported() {
    #expect(Matcher.problem(with: p(.regex, "(")) != nil)
    #expect(Matcher.problem(with: p(.prefix, "example.com")) != nil)
    #expect(Matcher.problem(with: p(.prefix, "example.com/next=https://a")) != nil)
    #expect(Matcher.problem(with: p(.domain, "*.")) != nil)
    #expect(Matcher.problem(with: p(.domain, "/path")) != nil)
    #expect(!Matcher.isValid(p(.prefix, "example.com")))

    #expect(Matcher.problem(with: p(.regex, "^https://")) == nil)
    #expect(Matcher.problem(with: p(.prefix, "https://example.com")) == nil)
    #expect(Matcher.problem(with: p(.prefix, " HTTP://example.com ")) == nil)
    #expect(Matcher.problem(with: p(.prefix, "file:///Users/")) == nil)
    #expect(Matcher.problem(with: p(.prefix, "http")) == nil)
    #expect(Matcher.problem(with: p(.prefix, "https:")) == nil)
    #expect(Matcher.problem(with: p(.domain, "github.com:443")) == nil)
    #expect(Matcher.problem(with: p(.contains, "anything")) == nil)
    #expect(Matcher.problem(with: p(.wildcard, "*.example.com")) == nil)
    // A blank pattern is skipped by the matcher, so it is not a problem.
    #expect(Matcher.problem(with: p(.regex, "  ")) == nil)
}

@Test func everyReportedProblemIsAPatternThatMatchesNothing() {
    let urls = ["https://example.com/", "http://example.com/next=https://a", "https://a.b/path", "file:///Users/x"]
    let patterns = [
        p(.regex, "("), p(.prefix, "example.com"), p(.prefix, "example.com/next=https://a"),
        p(.domain, "*."), p(.domain, "/path"),
    ]
    for pattern in patterns {
        #expect(Matcher.problem(with: pattern) != nil)
        for url in urls { #expect(!Matcher.matches(pattern, url: u(url)), "\(pattern.value) \(url)") }
    }
}

// MARK: Rules that matched before

/// The matcher as it was before these edge cases were looked at, kept to show which links a rule
/// written for it still catches.
private func matchedBefore(_ kind: MatchKind, _ value: String, _ url: URL) -> Bool {
    let full = url.absoluteString
    switch kind {
    case .domain:
        guard let host = url.host?.lowercased() else { return false }
        var s = value.lowercased()
        if let r = s.range(of: "://") { s = String(s[r.upperBound...]) }
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        while s.hasPrefix("*.") { s.removeFirst(2) }
        while s.hasPrefix(".") { s.removeFirst() }
        return !s.isEmpty && (host == s || host.hasSuffix("." + s))
    case .contains:
        return full.range(of: value, options: .caseInsensitive) != nil
    case .prefix:
        return full.range(of: value, options: [.caseInsensitive, .anchored]) != nil
    case .wildcard:
        let subject: String
        if value.contains("://") {
            subject = full
        } else if value.contains("/") {
            subject = full.range(of: "://").map { String(full[$0.upperBound...]) } ?? full
        } else {
            subject = url.host ?? ""
        }
        let body = value.components(separatedBy: "*").map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: ".*")
        return RegexSearch.matches("^" + body + "$", in: subject)
    case .regex:
        return RegexSearch.matches(value, in: full)
    }
}

@Test func linksARuleCaughtBeforeAreStillCaught() {
    let urls = [
        "https://example.com", "https://example.com/", "https://example.com/docs/x?y=1#z", "http://example.com/",
        "https://EXAMPLE.com/Docs", "https://www.example.com/admin/users", "https://a.b.example.com/",
        "https://example.com:8443/admin/users", "https://me:secret@example.com/admin/", "https://example.com./a",
        "https://example.com?x=1", "https://example.com/login?next=https://a.b/c", "https://example.com/my%20docs/a",
        "https://example.com.evil.net/", "https://example.com@evil.net/", "https://notexample.com/",
        "http://localhost:3000/a", "http://192.168.1.1/", "http://[::1]:8080/a", "https://xn--bcher-kva.de/a",
        "file:///Users/me/a.html",
    ].map(u)
    let patterns: [(MatchKind, String)] = [
        (.domain, "example.com"), (.domain, "*.example.com"), (.domain, ".example.com"), (.domain, "EXAMPLE.com"),
        (.domain, "https://example.com/docs"), (.domain, "com"), (.domain, "localhost"), (.domain, "192.168.1.1"),
        (.domain, "evil.net"), (.domain, "xn--bcher-kva.de"), (.domain, "::1"),
        (.contains, "example"), (.contains, "/docs/"), (.contains, "?y="), (.contains, "://"), (.contains, "@"),
        (.contains, ":8443"), (.contains, "%20"), (.contains, "next=https://"), (.contains, "."),
        (.prefix, "https://"), (.prefix, "http"), (.prefix, "https:"), (.prefix, "file://"), (.prefix, "https://www."),
        (.prefix, "http://192.168."), (.prefix, "https://example.com/"), (.prefix, "https://example.com/do"),
        (.prefix, "https://example.com:8443"), (.prefix, "https://me:secret@example.com/"),
        (.prefix, "https://me:secret@"), (.prefix, "http://localhost:"), (.prefix, "http://localhost:3000"),
        (.prefix, "http://[::1]"), (.prefix, "https://example.com?"), (.prefix, "https://example.com./"),
        (.wildcard, "*"), (.wildcard, "*.example.com"), (.wildcard, "example.*"), (.wildcard, "*example*"),
        (.wildcard, "example.com/*"), (.wildcard, "example.com*"), (.wildcard, "*/admin/*"), (.wildcard, "*/*"),
        (.wildcard, "https://*"), (.wildcard, "*://example.com/*"), (.wildcard, "*://*"), (.wildcard, "http*://*"),
        (.wildcard, "https://example.com*"), (.wildcard, "*.com:8443/*"), (.wildcard, "*@example.com/*"),
        (.wildcard, "*/login?next=https://*"), (.wildcard, "http*/login?next=https://*"),
        (.wildcard, "https://*/login?next=https://*"), (.wildcard, "*next=https://*"), (.wildcard, "localhost:3000/*"),
        (.wildcard, "file:///*"), (.wildcard, "*.html"),
    ]
    var checked = 0
    for (kind, value) in patterns {
        for url in urls where matchedBefore(kind, value, url) {
            // Dealt with in `prefixCatchesLessOnlyWhereItRanPastTheHost`.
            if kind == .prefix, url.host?.hasSuffix("evil.net") == true { continue }
            checked += 1
            #expect(Matcher.matches(p(kind, value), url: url), "\(kind) \(value) lost \(url.absoluteString)")
        }
    }
    #expect(checked > 150)
}

@Test func prefixCatchesLessOnlyWhereItRanPastTheHost() {
    // The links a rule stopped catching: a prefix with no path that ended part-way through a
    // host label or a port, or that sat in the link's user name.
    let lost = [
        ("https://example.com", "https://example.com.evil.net/"),
        ("https://example.com", "https://example.com@evil.net/"),
        ("https://exam", "https://example.com/"),
        ("http://localhost:30", "http://localhost:3000/a"),
    ]
    for (value, url) in lost {
        #expect(matchedBefore(.prefix, value, u(url)))
        #expect(!hit(.prefix, value, url), "\(value) \(url)")
    }
}
