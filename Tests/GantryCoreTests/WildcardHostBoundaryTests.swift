import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func hit(_ value: String, _ url: String) -> Bool {
    Matcher.matches(URLPattern(kind: .wildcard, value: value), url: u(url))
}

// MARK: A `*` in the host stays in the host

@Test func wildcardInTheHostDoesNotTakeInAnotherSitesPath() {
    #expect(!hit("*.example.com/*", "https://evil.net/x.example.com/"))
    #expect(!hit("*.example.com/*", "https://evil.net/?.example.com/"))
    #expect(!hit("*.example.com/*", "https://evil.net/#.example.com/"))
    #expect(!hit("*.example.com/*", "https://evil.net/a/b.example.com/c"))
    #expect(!hit("https://*.example.com/*", "https://evil.net/x.example.com/"))
    #expect(!hit("https://*.example.com/*", "https://evil.net/?.example.com/"))
    #expect(!hit("*.example.com/path/*", "https://evil.net/x.example.com/path/a"))
    #expect(!hit("*example.com/*", "https://evil.net/example.com/"))
    #expect(!hit("*.example.com:8443/*", "https://evil.net/x.example.com:8443/"))
    #expect(!hit("*.example.com?*", "https://evil.net/x.example.com?a"))
    #expect(!hit("https://*.example.com", "https://evil.net/x.example.com"))
    #expect(!hit("https://*.example.com*", "https://evil.net/x.example.com"))
    // Nor does a `*` in the middle of a host, or one after it.
    #expect(!hit("example.*/admin/*", "https://example.com/a/admin/x"))
    #expect(!hit("e*/admin/*", "https://evil.net/a/admin/x"))
    #expect(!hit("*.*/admin/*", "https://evil.net/a.b/admin/x"))
}

@Test func wildcardInTheSchemeDoesNotTakeInAnotherSitesPath() {
    #expect(!hit("*://example.com/*", "https://evil.net/x://example.com/a"))
    #expect(!hit("http*://example.com/*", "https://evil.net/x://example.com/a"))
    #expect(!hit("http*/login?next=https://*", "https://evil.net/a/login?next=https://a.b/c"))
}

// MARK: What keeps matching

@Test func wildcardInTheHostStillMatchesTheHost() {
    #expect(hit("*.example.com/*", "https://a.example.com/"))
    #expect(hit("*.example.com/*", "https://a.b.example.com/x/y?z=1#top"))
    #expect(hit("*.example.com/*", "https://a.example.com"))
    #expect(hit("*.example.com/*", "https://a.example.com?x=1"))
    #expect(hit("*.example.com/*", "https://me:secret@a.example.com:8443/x"))
    #expect(hit("*.example.com/*", "https://a.example.com./x"))
    #expect(hit("*.EXAMPLE.com/*", "https://A.example.COM/x"))
    #expect(!hit("*.example.com/*", "https://example.com/x"))
    #expect(hit("*.example.com/path/*", "https://a.example.com/path/x"))
    #expect(!hit("*.example.com/path/*", "https://a.example.com/other/x"))
    #expect(hit("*example.com/*", "https://notexample.com/x"))
    #expect(hit("example.*/admin/*", "https://example.org/admin/x"))
    #expect(hit("*.example.*/admin/*", "https://a.example.co.uk/admin/x"))
    // The path, query and fragment are still matched as one run that `*` crosses freely.
    #expect(hit("example.com/*/edit", "https://example.com/a/b/c/edit"))
    #expect(hit("example.com/*.pdf", "https://example.com/a/b.pdf"))
    #expect(hit("*.example.com/*?*", "https://a.example.com/x/y?z=1"))
}

@Test func wildcardWithASchemeStillMatchesSchemeAndHost() {
    #expect(hit("https://*.example.com/*", "https://a.example.com/x"))
    #expect(hit("https://*.example.com/*", "https://a.example.com"))
    #expect(!hit("https://*.example.com/*", "http://a.example.com/x"))
    #expect(hit("http*://example.com/*", "http://example.com/x"))
    #expect(hit("http*://example.com/*", "https://example.com/x"))
    #expect(hit("*://example.com/*", "https://example.com/x"))
    #expect(hit("*://*.example.com/*", "http://a.example.com/x"))
    #expect(hit("http://*", "http://example.com/a/b?c#d"))
    #expect(hit("http://*", "http://example.com"))
    #expect(!hit("http://*", "https://example.com/"))
    #expect(hit("https://*.example.com", "https://a.example.com"))
}

@Test func wildcardHostThatIsOnlyAStarMeansAnyHostAndMayRunOn() {
    #expect(hit("*/admin/*", "https://example.com/admin/users"))
    #expect(hit("*/admin/*", "https://example.com:8443/admin/users"))
    // No site is named, so there is none to mistake: the `*` goes on into the path as before.
    #expect(hit("*/admin/*", "https://example.com/a/admin/users"))
    #expect(hit("*/pull/*", "https://github.com/owner/repo/pull/3"))
    #expect(hit("https://*/pull/*", "https://github.com/owner/repo/pull/3"))
    #expect(!hit("https://*/pull/*", "http://github.com/owner/repo/pull/3"))
    #expect(hit("*://*/admin/*", "http://example.com/admin/users"))
    #expect(hit("*/*", "https://example.com"))
    #expect(hit("*/*.pdf", "https://example.com/a/b.pdf"))
    #expect(!hit("*/admin/*", "https://example.com/other"))
    #expect(hit("*", "https://example.com/a/b?c#d"))
    #expect(hit("*", "file:///Users/me/a.html"))
}

@Test func wildcardEndingThePatternRunsToTheEndOfTheLink() {
    #expect(hit("https://example.com*", "https://example.com"))
    #expect(hit("https://example.com*", "https://example.com/docs/x?y=1#z"))
    #expect(hit("https://example.com*", "https://example.com:8443/admin"))
    #expect(hit("https://*.example.com*", "https://a.example.com/x"))
    #expect(hit("*://example.com*", "http://example.com/x"))
    #expect(!hit("https://example.com*", "https://www.example.com/"))
    // Without that `*` a pattern with a scheme and no path matches only a link with no path.
    #expect(!hit("https://*.example.com", "https://a.example.com/x"))
}

@Test func wildcardHostOnlyPatternsSeeTheHostAlone() {
    #expect(hit("*.example.com", "https://a.example.com/x.example.com/"))
    #expect(!hit("*.example.com", "https://evil.net/x.example.com"))
    #expect(!hit("*.example.com", "https://evil.net/?.example.com"))
    #expect(hit("example.*", "https://example.org/a/b"))
    #expect(!hit("example.*", "https://www.example.org/"))
    #expect(hit("*example*", "https://www.example.org:8443/a"))
    #expect(!hit("*example*", "https://evil.net/example"))
    #expect(hit("example.com*", "https://example.community/"))
    // The host alone has no port, so a host-only pattern cannot ask for one.
    #expect(hit("example.com*", "https://example.com:8443/"))
    #expect(!hit("example.com:8443", "https://example.com:8443/"))
}

@Test func wildcardWithAPortOrUserStillNeedsThem() {
    #expect(hit("*.example.com:8443/*", "https://a.example.com:8443/x"))
    #expect(!hit("*.example.com:8443/*", "https://a.example.com/x"))
    #expect(!hit("*.example.com:8443/*", "https://a.example.com:9000/x"))
    #expect(hit("*:8443/*", "https://a.example.com:8443/x"))
    #expect(hit("example.com:*/x", "https://example.com:8443/x"))
    #expect(hit("*@example.com/*", "https://me:secret@example.com/x"))
    #expect(!hit("*@example.com/*", "https://example.com/x"))
    #expect(hit("[::1]:*/a", "http://[::1]:8080/a"))
}

@Test func wildcardWithAQueryOrFragmentButNoSlashIsCutThereToo() {
    // These held no "/" and so were compared with the host alone, which they could never equal.
    #expect(hit("example.com?x=*", "https://example.com?x=1"))
    #expect(hit("*.example.com?*", "https://a.example.com?x=1"))
    #expect(hit("example.com#*", "https://example.com#top"))
    #expect(hit("*?x=*", "https://example.com/a/b?x=1"))
    #expect(!hit("example.com?x=*", "https://evil.net/example.com?x=1"))
    // The "/" of an empty path is not added to the pattern, only to the link.
    #expect(!hit("example.com?x=*", "https://example.com/?x=1"))
}

// MARK: What changed, pair by pair

/// Wildcard matching as it was before the host part was matched on its own: the whole pattern
/// as one expression over the whole link.
private func matchedAsOneRun(_ pattern: String, _ url: URL) -> Bool {
    let link = URLText(url.absoluteString)
    var subjects: [String] = []
    if !pattern.contains("/") {
        let host = url.host ?? ""
        subjects = [host, URLText.canonicalHost(host)]
    } else {
        if pattern.contains("://") { subjects += link.spellings() }
        if URLText(pattern).scheme.isEmpty { subjects += link.spellings(withScheme: false) }
    }
    let body = pattern.components(separatedBy: "*").map(NSRegularExpression.escapedPattern(for:))
        .joined(separator: ".*")
    return subjects.contains { RegexSearch.matches("^" + body + "$", in: $0) }
}

private let gridLinks = [
    "https://example.com", "https://example.com/", "https://example.com/docs/x?y=1#z", "http://example.com/",
    "https://EXAMPLE.com/Docs", "https://www.example.com/admin/users", "https://a.b.example.com/",
    "https://example.com:8443/admin/users", "https://me:secret@example.com/admin/", "https://example.com./a",
    "https://example.com?x=1", "https://example.com#top", "https://example.com/login?next=https://a.b/c",
    "https://example.com/my%20docs/a", "https://example.com.evil.net/", "https://example.com@evil.net/",
    "https://notexample.com/", "http://localhost:3000/a", "http://192.168.1.1/", "http://[::1]:8080/a",
    "https://xn--bcher-kva.de/a", "file:///Users/me/a.html", "https://a.example.com/path/x",
    "https://a.example.com:8443/x", "https://a.example.com?x=1", "https://github.com/owner/repo/pull/3",
    "https://example.org/a/admin/x", "https://evil.net/x.example.com/", "https://evil.net/?.example.com/",
    "https://evil.net/#.example.com/", "https://evil.net/x.example.com", "https://evil.net/x.example.com/path/a",
    "https://evil.net/x.example.com:8443/a", "https://evil.net/example.com/admin/users",
    "https://evil.net/x://example.com/a", "https://evil.net/a/login?next=https://a.b/c",
    "https://evil.net/x.example.com?x=1",
]

private let gridPatterns = [
    "*", "*.example.com", "example.*", "*example*", "example.com/*", "example.com*", "*/admin/*", "*/*",
    "https://*", "http://*", "*://example.com/*", "*://*", "http*://*", "https://example.com*", "*.com:8443/*",
    "*@example.com/*", "*/login?next=https://*", "http*/login?next=https://*", "https://*/login?next=https://*",
    "*next=https://*", "localhost:3000/*", "file:///*", "*.html", "*.example.com/*", "https://*.example.com/*",
    "*.example.com/path/*", "*example.com/*", "http*://example.com/*", "*.example.com:8443/*", "example.*/*",
    "example.*/admin/*", "*.example.*/admin/*", "*.*/admin/*", "e*/admin/*", "https://*.example.com",
    "https://*.example.com*", "*://example.com*", "*/pull/*", "https://*/pull/*", "*://*/admin/*", "**/admin/*",
    "example.com/admin/*", "example.com/*/x", "example.com:8443/*", "example.com?x=*", "*.example.com?*",
    "example.com#*", "*?x=*", "*#*",
]

@Test func wildcardAnswersChangeOnlyWhereAHostStarRanIntoThePath() {
    var lost: [String] = []
    var gained: [String] = []
    var same = 0
    for pattern in gridPatterns {
        for link in gridLinks {
            let before = matchedAsOneRun(pattern, u(link))
            let now = hit(pattern, link)
            if before == now {
                same += 1
            } else if before {
                lost.append("\(pattern)  \(link)")
            } else {
                gained.append("\(pattern)  \(link)")
            }
        }
    }
    #expect(lost == expectedLost, "\(lost.joined(separator: "\n"))")
    #expect(lost.allSatisfy { $0.contains("//evil.net/") || $0.contains("/a/admin/") || $0 == lostToTheLogin })
    #expect(gained == expectedGained, "\(gained.joined(separator: "\n"))")
    #expect(same > 1500)
}

/// The one pair of this grid that stopped matching later, when a host `*` was also kept from
/// crossing the link's "@": here it took in "com@evil.net", though the link goes to evil.net.
/// `WildcardLoginBoundaryTests` pins that change over its own grid.
private let lostToTheLogin = "example.*/*  https://example.com@evil.net/"

/// Every pair the grid stopped matching. In each but `lostToTheLogin` the old match needed a `*`
/// written before the pattern's first "/", "?" or "#" to run past the end of the link's host,
/// into its path.
private let expectedLost = [
    "*://example.com/*  https://evil.net/x://example.com/a",
    "*.com:8443/*  https://evil.net/x.example.com:8443/a",
    "http*/login?next=https://*  https://evil.net/a/login?next=https://a.b/c",
    "*.example.com/*  https://evil.net/x.example.com/",
    "*.example.com/*  https://evil.net/?.example.com/",
    "*.example.com/*  https://evil.net/#.example.com/",
    "*.example.com/*  https://evil.net/x.example.com/path/a",
    "https://*.example.com/*  https://evil.net/x.example.com/",
    "https://*.example.com/*  https://evil.net/?.example.com/",
    "https://*.example.com/*  https://evil.net/#.example.com/",
    "https://*.example.com/*  https://evil.net/x.example.com/path/a",
    "*.example.com/path/*  https://evil.net/x.example.com/path/a",
    "*example.com/*  https://evil.net/x.example.com/",
    "*example.com/*  https://evil.net/?.example.com/",
    "*example.com/*  https://evil.net/#.example.com/",
    "*example.com/*  https://evil.net/x.example.com/path/a",
    "*example.com/*  https://evil.net/example.com/admin/users",
    "*example.com/*  https://evil.net/x://example.com/a",
    "http*://example.com/*  https://evil.net/x://example.com/a",
    "*.example.com:8443/*  https://evil.net/x.example.com:8443/a",
    lostToTheLogin,
    "example.*/admin/*  https://example.org/a/admin/x",
    "*.*/admin/*  https://example.org/a/admin/x",
    "*.*/admin/*  https://evil.net/example.com/admin/users",
    "e*/admin/*  https://example.org/a/admin/x",
    "e*/admin/*  https://evil.net/example.com/admin/users",
    "https://*.example.com  https://evil.net/x.example.com",
    "https://*.example.com*  https://evil.net/x.example.com/",
    "https://*.example.com*  https://evil.net/?.example.com/",
    "https://*.example.com*  https://evil.net/#.example.com/",
    "https://*.example.com*  https://evil.net/x.example.com",
    "https://*.example.com*  https://evil.net/x.example.com/path/a",
    "https://*.example.com*  https://evil.net/x.example.com:8443/a",
    "https://*.example.com*  https://evil.net/x.example.com?x=1",
    "*://example.com*  https://evil.net/x://example.com/a",
]

/// Every pair the grid started matching: patterns with a "?" or "#" and no "/", which used to be
/// compared with the host alone and so matched nothing.
private let expectedGained = [
    "example.com?x=*  https://example.com?x=1",
    "*.example.com?*  https://a.example.com?x=1",
    "example.com#*  https://example.com#top",
    "*?x=*  https://example.com?x=1",
    "*?x=*  https://a.example.com?x=1",
    "*?x=*  https://evil.net/x.example.com?x=1",
    "*#*  https://example.com/docs/x?y=1#z",
    "*#*  https://example.com#top",
    "*#*  https://evil.net/#.example.com/",
]
