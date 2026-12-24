import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func regex(_ value: String) -> URLPattern { URLPattern(kind: .regex, value: value) }
private func hit(_ value: String, _ url: String) -> Bool { Matcher.matches(regex(value), url: u(url)) }

// MARK: The README's example

/// The README quotes this expression as its Regex example and AGENTS.md points at it. If it
/// changes here, change it there, and the other way round.
private let readmeExample = #"^https://([a-z0-9.-]+\.)?corp\.acme\.io(:\d+)?([/?#]|$)"#

/// The form AGENTS.md and the README give for a pattern copied from Velja.
private let veljaRewrite = #"^https?://(www\.)?example\.com(:\d+)?([/?#]|$)"#

@Test func theReadmeRegexExampleMatchesTheSiteAndItsSubdomains() {
    let links = [
        "https://corp.acme.io", "https://corp.acme.io/", "https://wiki.corp.acme.io/a?b=1#c",
        "https://a.b.corp.acme.io:8443/x", "https://corp.acme.io:8443", "https://WIKI.Corp.Acme.IO/",
        "https://wiki.corp.acme.io?x=1", "https://wiki.corp.acme.io#top",
    ]
    for link in links { #expect(hit(readmeExample, link), "\(link)") }
}

@Test func theReadmeRegexExampleIsNotMatchedByALinkToAnotherHost() {
    // Every one of these links goes to a host that is not corp.acme.io or under it.
    let links = [
        // The site's name as the user name, with and without a password or port.
        "https://corp.acme.io@evil.net/", "https://x.corp.acme.io@evil.net/",
        "https://x.corp.acme.io:443@evil.net/", "https://corp.acme.io:x@evil.net/",
        "https://corp.acme.io:8443@evil.net", "https://x.corp.acme.io@evil.net:8443/",
        // The site's name in the query, the fragment or the path.
        "https://evil.net?x.corp.acme.io/", "https://evil.net#x.corp.acme.io/",
        "https://evil.net/x.corp.acme.io/", "https://evil.net:8443/x.corp.acme.io/",
        "https://evil.net/?next=https://corp.acme.io/",
        // The site's name as the start of a longer host, or the end of a longer label.
        "https://corp.acme.io.evil.net/", "https://x.corp.acme.io.evil.net/", "https://evilcorp.acme.io/",
        // Percent-encoded delimiters in the host (GAN-41): no such host exists.
        "https://evil.net%2F.corp.acme.io/", "https://evil.net%40x.corp.acme.io/",
    ]
    for link in links { #expect(!hit(readmeExample, link), "\(link)") }
    // Foundation refuses these outright, so they never reach a rule.
    #expect(URL(string: #"https://evil.net\.corp.acme.io/"#) == nil)
    #expect(URL(string: "https://evil.net:80.corp.acme.io/") == nil)
}

@Test func theReadmeRegexExampleSeesTheLinkAsItArrived() {
    // Same site, but spelled in a way the expression does not allow for. The README says so.
    #expect(!hit(readmeExample, "http://wiki.corp.acme.io/"))
    #expect(!hit(readmeExample, "https://me@wiki.corp.acme.io/"))
    #expect(!hit(readmeExample, "https://wiki.corp.acme.io./"))
}

@Test func theExampleTheReadmeUsedToGiveWasMatchedByLinksToAnotherHost() {
    let old = #"^https://[^/]+\.corp\.acme\.io/"#
    #expect(hit(old, "https://evil.net?x.corp.acme.io/"))
    #expect(hit(old, "https://evil.net#x.corp.acme.io/"))
    #expect(!hit(readmeExample, "https://evil.net?x.corp.acme.io/"))
    #expect(!hit(readmeExample, "https://evil.net#x.corp.acme.io/"))
}

@Test func theVeljaRewriteStaysOnItsHost() {
    for link in [
        "https://example.com", "http://example.com/", "https://www.example.com/a", "https://example.com:8443/a",
        "https://example.com?q=1", "https://example.com#f",
    ] {
        #expect(hit(veljaRewrite, link), "\(link)")
    }
    for link in [
        "https://example.com@evil.net/", "https://example.com:443@evil.net/", "https://example.com:x@evil.net/",
        "https://example.com.evil.net/", "https://example.community/", "https://evil.net/example.com/",
        "https://evil.net?example.com/", "https://evil.net#example.com/", "https://sub.example.com/",
    ] {
        #expect(!hit(veljaRewrite, link), "\(link)")
    }
    // A bare `:` is not enough to end the host: a password follows one too.
    #expect(hit(#"^https?://(www\.)?example\.com([/?#:]|$)"#, "https://example.com:x@evil.net/"))
}

// MARK: Advice in the rule editor

/// Expressions that name a site at their start and leave the name open.
private let unpinned: [(expression: String, link: String)] = [
    (#"^https://example\.com"#, "https://example.com@elsewhere.invalid/"),
    (#"^https?://(www\.)?example\.com"#, "https://example.com@elsewhere.invalid/"),
    (#"^https?://(?:www\.)?example\.com"#, "https://example.com@elsewhere.invalid/"),
    (#"^http://example\.com"#, "http://example.com@elsewhere.invalid/"),
    (#"^https:\/\/example\.com"#, "https://example.com@elsewhere.invalid/"),
    (#"^HTTPS://Example\.COM"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example.com"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example\.com.*"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example\.com.+$"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example\.com/?"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example\.com(/.*)?"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example\.com\b"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example\.com[^/]*/"#, "https://example.com@elsewhere.invalid/"),
    (#"^https://example\.com([/?#:]|$)"#, "https://example.com:x@elsewhere.invalid/"),
    (#"^https://example\.com:"#, "https://example.com:x@elsewhere.invalid/"),
    (#"^https://my-site\.example\.co\.uk"#, "https://my-site.example.co.uk@elsewhere.invalid/"),
    (#"  ^https://example\.com  "#, "https://example.com@elsewhere.invalid/"),
]

/// Expressions that get no advice: the host is closed, or the shape is not one that is read.
private let noAdvice: [String] = [
    // Closed.
    readmeExample, veljaRewrite,
    #"^https://example\.com/"#, #"^https://example\.com/docs"#, #"^https://example\.com$"#,
    #"^https://example\.com/?$"#, #"^https://example\.com[/?#]"#, #"^https://example\.com([/?#]|$)"#,
    #"^https://example\.com(:\d+)?([/?#]|$)"#, #"^https://example\.com(:\d+)?/"#, #"^https://example\.com:8443/"#,
    #"^https://example\.com(?=[/?#]|$)"#, #"^https://example\.com\.au/"#,
    // Not read: no anchor, no scheme, no dot, a host that is not written out, a user name.
    #"https://example\.com"#, #"example\.com"#, #"^example\.com"#, #"^(https|http)://example\.com"#,
    #"^https://exam"#, #"^https://localhost"#, #"^https://[^/]+\.example\.com"#, #"^https://.*example\.com"#,
    #"^https://(a|b)\.example\.com"#, #"^https://\w+\.example\.com"#, #"^ftp://example\.com"#,
    #"^https://first\.last@"#, #"^https://first\.last@example\.com"#, #"^https://example\.com[^@]*$"#,
    // Open in a way the one link tried does not show; silence is the rule when unsure.
    #"^https://example\.com.*\.pdf$"#, #"^https://example\.com(?!@)"#,
    // Not valid, or blank.
    #"^https://example\.com("#, "", "   ",
]

@Test func adviceIsGivenForARegexThatNamesASiteAndLeavesTheNameOpen() {
    for (expression, link) in unpinned {
        #expect(RegexHostPin.linkToAnotherSite(matching: expression.trimmingCharacters(in: .whitespaces)) == link)
        let advice = Matcher.advice(for: regex(expression))
        #expect(advice?.contains(link) == true, "\(expression)")
        #expect(advice?.contains(RegexHostPin.hostEnd) == true, "\(expression)")
    }
}

@Test func theLinkNamedInTheAdviceReallyMatchesAndGoesElsewhere() {
    for (expression, link) in unpinned {
        #expect(u(link).host == RegexHostPin.otherSite, "\(link)")
        #expect(hit(expression, link), "\(expression)")
    }
}

@Test func noAdviceIsGivenWhenTheHostIsClosedOrTheExpressionIsNotRead() {
    for expression in noAdvice { #expect(Matcher.advice(for: regex(expression)) == nil, "\(expression)") }
}

@Test func followingTheAdviceRemovesIt() {
    for host in [#"^https://example\.com"#, #"^https?://(www\.)?example\.com"#, #"^http://my-site\.example\.co\.uk"#] {
        #expect(Matcher.advice(for: regex(host)) != nil)
        let closed = host + RegexHostPin.hostEnd
        #expect(Matcher.advice(for: regex(closed)) == nil, "\(closed)")
        #expect(Matcher.advice(for: regex(closed + ".*")) == nil, "\(closed).*")
    }
}

@Test func adviceIsOnlyForRegexPatterns() {
    for kind in MatchKind.allCases where kind != .regex {
        #expect(Matcher.advice(for: URLPattern(kind: kind, value: #"^https://example\.com"#)) == nil)
    }
}

@Test func adviceIsNotAProblemAndDoesNotChangeWhatMatches() {
    for (expression, _) in unpinned {
        let pattern = regex(expression)
        #expect(Matcher.problem(with: pattern) == nil, "\(expression)")
        #expect(Matcher.isValid(pattern), "\(expression)")
    }
    // The rule matches what it matched before the advice existed, the unwanted link included.
    #expect(hit(#"^https://example\.com"#, "https://example.com/a"))
    #expect(hit(#"^https://example\.com"#, "https://example.com@evil.net/"))
    #expect(hit(#"^https://example\.com"#, "https://example.com.evil.net/"))
    #expect(hit(#"^https?://(www\.)?example\.com"#, "https://example.com@evil.net/"))
}

@Test func theStartOfAnExpressionIsReadOnlyInItsPlainShapes() {
    let site = RegexHostPin.namedSite(atStartOf: #"^https?://(www\.)?Example\.com(:\d+)?/"#)
    #expect(site?.scheme == "https")
    #expect(site?.host == "example.com")
    #expect(site?.rest == #"(:\d+)?/"#)
    #expect(RegexHostPin.namedSite(atStartOf: #"^http://a\.b.c.*"#)?.host == "a.b.c")
    #expect(RegexHostPin.namedSite(atStartOf: #"^http://a\.b.c.*"#)?.rest == ".*")
    #expect(RegexHostPin.namedSite(atStartOf: #"^http://a\.b.c.*"#)?.scheme == "http")
    #expect(RegexHostPin.namedSite(atStartOf: #"^https://example"#) == nil)
    #expect(RegexHostPin.namedSite(atStartOf: #"^https://\.example\.com"#) == nil)
    #expect(RegexHostPin.namedSite(atStartOf: #"https://example\.com"#) == nil)
}
