import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func placeholder(_ kind: MatchKind) -> URLPattern { URLPattern(kind: kind, value: kind.placeholder) }
private func hit(_ kind: MatchKind, _ url: String) -> Bool { Matcher.matches(placeholder(kind), url: u(url)) }

/// Links to a host that is not example.com or under it, each carrying the name somewhere else.
private let linksToAnotherHost = [
    // The site's name as the user name, with and without a password or port.
    "https://example.com@evil.net/", "https://x.example.com@evil.net/",
    "https://x.example.com:443@evil.net/", "https://example.com:x@evil.net/",
    "https://example.com:8443@evil.net", "https://x.example.com@evil.net:8443/",
    "https://example.com@evil.net/admin/x", "https://example.com:x@evil.net/docs",
    // The site's name in the query, the fragment or the path.
    "https://evil.net?x.example.com/", "https://evil.net#x.example.com/",
    "https://evil.net/x.example.com/", "https://evil.net:8443/x.example.com/",
    "https://evil.net?example.com/", "https://evil.net#example.com", "https://evil.net/example.com",
    "https://evil.net/?next=https://example.com/", "https://evil.net/x.example.com/admin/x",
    "https://evil.net/?next=https://example.com/docs", "https://evil.net#https://example.com/docs",
    // The site's name as the start of a longer host, or the end of a longer name.
    "https://example.com.evil.net/", "https://x.example.com.evil.net/", "https://example.com.evil.net/admin/x",
    "https://example.com.evil.net/docs", "https://example.community/", "https://evilexample.com/",
    "https://evilexample.com/docs", "https://evilexample.com/admin/x",
    // Percent-encoded delimiters in the host: no such host exists.
    "https://evil.net%2F.example.com/", "https://evil.net%40x.example.com/",
    "https://evil.net%2Fexample.com/", "https://evil.net%40example.com/",
    "https://evil.net%2F.example.com/admin/x", "https://evil.net%40x.example.com/admin/x",
]

// MARK: Regex

@Test func theRegexPlaceholderMatchesTheSiteAndItsSubdomains() {
    let links = [
        "https://example.com", "https://example.com/", "https://docs.example.com/a?b=1#c",
        "https://a.b.example.com:8443/x", "https://example.com:8443", "https://DOCS.Example.COM/",
        "https://my-team.example.com/", "https://docs.example.com?x=1", "https://docs.example.com#top",
    ]
    for link in links { #expect(hit(.regex, link), "\(link)") }
}

@Test func theRegexPlaceholderIsNotMatchedByALinkToAnotherHost() {
    for link in linksToAnotherHost { #expect(!hit(.regex, link), "\(link)") }
}

@Test func theRegexPlaceholderSeesTheLinkAsItArrived() {
    // The same site, spelled in a way the expression does not allow for.
    #expect(!hit(.regex, "http://docs.example.com/"))
    #expect(!hit(.regex, "https://me@docs.example.com/"))
    #expect(!hit(.regex, "https://docs.example.com./"))
}

@Test func theRuleEditorHasNothingToSayAboutTheRegexPlaceholder() {
    let pattern = placeholder(.regex)
    #expect(Matcher.problem(with: pattern) == nil)
    #expect(Matcher.advice(for: pattern) == nil)
    #expect(Matcher.isValid(pattern))
    // The ending is the one the advice tells people to write.
    #expect(pattern.value.hasSuffix(RegexHostPin.hostEnd))
}

@Test func thePlaceholderTheRegexFieldUsedToShowWasMatchedByLinksToAnotherHost() {
    let old = URLPattern(kind: .regex, value: #"^https://[^/]+\.corp\.example\.com/"#)
    for link in ["https://evil.net?x.corp.example.com/", "https://evil.net#x.corp.example.com/"] {
        #expect(Matcher.matches(old, url: u(link)), "\(link)")
    }
}

// MARK: The other kinds that name a site

@Test func thePrefixAndWildcardPlaceholdersAreNotMatchedByALinkToAnotherHost() {
    #expect(hit(.prefix, "https://example.com/docs/a"))
    #expect(hit(.wildcard, "https://docs.example.com/admin/x"))
    for kind in [MatchKind.prefix, .wildcard] {
        #expect(Matcher.problem(with: placeholder(kind)) == nil, "\(kind)")
        for link in linksToAnotherHost { #expect(!hit(kind, link), "\(kind) \(link)") }
    }
}
