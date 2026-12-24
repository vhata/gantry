import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func hit(_ value: String, _ url: String) -> Bool {
    Matcher.matches(URLPattern(kind: .wildcard, value: value), url: u(url))
}

// MARK: A `*` in the host does not take in the link's login

@Test func wildcardInTheHostDoesNotTakeInALoginThatSpellsTheSite() {
    // Each of these links goes to evil.net; "example.com" is only the user name.
    #expect(!hit("example.*/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(!hit("example.*/*", "https://example.com@evil.net/"))
    #expect(!hit("example.*/*", "https://example.com@evil.net"))
    #expect(!hit("example.*/admin/*", "https://example.com:443@evil.net/admin/x"))
    #expect(!hit("example.*/admin/*", "https://example.com@evil.net:8443/admin/x"))
    #expect(!hit("ex*/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(!hit("ex*le.com*t/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(!hit("example.com*/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(!hit("*.example.com*/x", "https://a.example.com@evil.net/x"))
    #expect(!hit("example.*:8443/admin/*", "https://example.com@evil.net:8443/admin/x"))
    #expect(!hit("example.*?*", "https://example.com@evil.net?a=1"))
    // With a scheme in the pattern, and with a `*` in that scheme.
    #expect(!hit("https://example.*/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(!hit("*://example.*/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(!hit("http*://example.*/*", "http://example.com@evil.net/"))
    #expect(!hit("http*example.*/admin/*?next=https://*", "https://example.com@evil.net/admin/x?next=https://a"))
}

@Test func wildcardInTheHostDoesNotTakeInALoginEndingInABackslash() {
    // Typed as "https://example.com\@evil.net/admin/x". Foundation keeps the backslash in the user
    // name, percent-encoded, and that is the link a browser is handed.
    let link = URL(string: "https://example.com\\@evil.net/admin/x")
    #expect(link?.absoluteString == "https://example.com%5C@evil.net/admin/x")
    #expect(link?.host == "evil.net")
    #expect(!hit("example.*/admin/*", "https://example.com%5C@evil.net/admin/x"))
    #expect(!hit("example.com*/admin/*", "https://example.com%5C@evil.net/admin/x"))
    // A backslash anywhere else in the host part is not a URL at all.
    #expect(URL(string: "https://example.com\\evil.net/a") == nil)
    #expect(URL(string: "https://evil.net\\.example.com/a") == nil)
}

@Test func wildcardWithoutALoginDoesNotLookAtTheLinksLogin() {
    #expect(hit("example.*/admin/*", "https://me@example.org/admin/x"))
    #expect(hit("example.*/admin/*", "https://me:secret@example.com:8443/admin/x"))
    #expect(hit("*.example.com/*", "https://me@a.example.com/x"))
    #expect(hit("*.example.com/*", "https://evil.net@a.example.com/x"))
    #expect(hit("https://*.example.com/*", "https://me:secret@a.example.com:8443/x"))
    #expect(hit("*.com/admin/*", "https://evil.net@example.com/admin/x"))
    #expect(!hit("*.net/admin/*", "https://evil.net@example.com/admin/x"))
    #expect(hit("*.net/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(hit("*:8443/*", "https://me@example.com:8443/x"))
    #expect(hit("example.com:*/admin/*", "https://me@example.com:8443/admin/x"))
    #expect(hit("[*]:8080/a", "http://me@[::1]:8080/a"))
    // The host's trailing dot is the link's own, with or without a login in front of it.
    #expect(hit("*.com./admin/*", "https://example.com./admin/x"))
    #expect(hit("*.com./admin/*", "https://me@example.com./admin/x"))
    #expect(hit("example.com./admin/*", "https://me@example.com./admin/x"))
    // An "@" after the host part is ordinary text of the path.
    #expect(hit("example.com/*@*", "https://example.com/users/@me"))
    #expect(!hit("example.*/admin/*", "https://evil.net/@example.com/admin/x"))
}

@Test func wildcardThatWritesALoginMatchesLoginAndHostSeparately() {
    #expect(hit("*@example.com/*", "https://me@example.com/x"))
    #expect(hit("*@example.com/*", "https://me:secret@example.com/x"))
    #expect(!hit("*@example.com/*", "https://example.com/x"))
    #expect(!hit("*@example.com/*", "https://example.com@evil.net/x"))
    #expect(hit("me@*.example.com/*", "https://me@a.example.com/x"))
    #expect(!hit("me@*.example.com/*", "https://you@a.example.com/x"))
    #expect(hit("me@example.*/admin/*", "https://me@example.org/admin/x"))
    #expect(hit("*@*/admin/*", "https://me@example.com/admin/x"))
    #expect(!hit("*@*/admin/*", "https://example.com/admin/x"))
    #expect(hit("https://*@example.com/*", "https://me@example.com/x"))
    #expect(!hit("https://*@example.com/*", "http://me@example.com/x"))
    #expect(hit("*://me:*@example.com/*", "http://me:secret@example.com/x"))
    #expect(hit("https://me@*", "https://me@example.com/a/b"))
    #expect(hit("*@example.com:8443/*", "https://me@example.com:8443/x"))
    #expect(!hit("*@example.com:8443/*", "https://me@example.com/x"))
    // A link has one "@" in its host part: Foundation percent-encodes any before the last.
    #expect(URL(string: "https://a@example.com@evil.net/x")?.absoluteString == "https://a%40example.com@evil.net/x")
    #expect(!hit("*@example.*/x", "https://a%40example.com@evil.net/x"))
    #expect(hit("*@evil.net/x", "https://a%40example.com@evil.net/x"))
}

@Test func wildcardHostThatIsOnlyAStarMatchesALinkWithALogin() {
    #expect(hit("*/admin/*", "https://example.com@evil.net/admin/x"))
    #expect(hit("https://*/admin/*", "https://me@example.com/admin/x"))
    #expect(hit("*", "https://example.com@evil.net/admin/x"))
    #expect(hit("*://*", "https://me@example.com"))
    #expect(hit("https://*", "https://me:secret@example.com/a"))
}

@Test func wildcardEndingThePatternRunsThroughALoginButEarlierStarsDoNot() {
    // "https://example.com*" says how a link starts, as it did before: the last `*` takes whatever
    // follows, which may make the text before it a user name or the start of a longer host.
    #expect(hit("https://example.com*", "https://example.com@evil.net/"))
    #expect(hit("https://example.com*", "https://example.com.evil.net/"))
    #expect(hit("*://example.com*", "http://example.com@evil.net/a"))
    #expect(hit("https://*.example.com*", "https://a.example.com@evil.net/"))
    #expect(hit("https://example.*", "https://example.com@evil.net/"))
    // A `*` before the last one stays on its side of the "@".
    #expect(!hit("https://example.*.net*", "https://example.com@evil.net/"))
    #expect(!hit("https://ex*l.net*", "https://example.com@evil.net/"))
    #expect(!hit("*://example.*.net*", "https://example.com@evil.net/"))
    #expect(hit("https://example.*.net*", "https://example.evil.net/a"))
    #expect(hit("https://example.*.net*", "https://me@example.evil.net/a"))
    #expect(hit("https://*.net*", "https://example.com@evil.net/"))
}

@Test func wildcardHostOnlyPatternsNeverSeeTheLogin() {
    #expect(!hit("example.*", "https://example.com@evil.net/admin/x"))
    #expect(!hit("*example*", "https://example.com@evil.net/"))
    #expect(!hit("example.com*", "https://example.com@evil.net/"))
    #expect(hit("*.net", "https://example.com@evil.net/"))
    #expect(hit("example.*", "https://me@example.org/"))
    #expect(!hit("*@*", "https://me@example.org/"))
}

@Test func wildcardInTheHostMayTakeInThePortAndStaysOnTheSameSite() {
    // The port belongs to the host it follows, and its digits cannot spell a host name, so a
    // host `*` that reaches into it has not left the site.
    #expect(hit("example.com*/x", "https://example.com:8443/x"))
    #expect(hit("example.*43/x", "https://example.com:8443/x"))
    #expect(hit("*:8443/*", "https://example.com:8443/x"))
    #expect(!hit("example.*/x", "https://evil.net:8443/x"))
    // Nor does one written inside or around an IPv6 address get out of it.
    #expect(hit("[*]/a", "http://[::1]:8080/a"))
    #expect(hit("[::*/a", "http://[::1]:8080/a"))
    #expect(!hit("[::1*/a", "http://[::2]:8080/a"))
    #expect(!hit("[*]/a", "http://[::1]@evil.net/a"))
}

@Test func domainPatternsDoNotSeeTheLogin() {
    func domain(_ value: String, _ url: String) -> Bool {
        Matcher.matches(URLPattern(kind: .domain, value: value), url: u(url))
    }
    #expect(!domain("example.com", "https://example.com@evil.net/admin/x"))
    #expect(!domain("example.com", "https://example.com:443@evil.net/"))
    #expect(!domain("example.com", "https://a.example.com%5C@evil.net/"))
    #expect(domain("evil.net", "https://example.com@evil.net/admin/x"))
    #expect(domain("example.com", "https://evil.net@example.com/"))
}

// MARK: What changed, pair by pair

/// Wildcard matching as it was while the login, host and port were matched as one piece of text:
/// a copy of `Matcher.wildcardMatches` from before the host part was cut at its "@".
private func matchedWithTheLoginInTheHostPart(_ value: String, _ url: URL) -> Bool {
    func regex(_ text: String) -> String {
        let body = text.components(separatedBy: "*").map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: ".*")
        return "^" + body + "$"
    }
    func matches(_ pattern: String) -> Bool {
        let parts = URLText(pattern)
        if parts.scheme.isEmpty, parts.rest.isEmpty {
            let host = url.host ?? ""
            return [host, URLText.canonicalHost(host)].contains { RegexSearch.matches(regex(pattern), in: $0) }
        }
        let authority = parts.userInfo + parts.host + parts.port
        let anyHost = !authority.isEmpty && authority.allSatisfy { $0 == "*" }
        let whole = regex(pattern)
        let head = regex(parts.scheme + authority)
        let rest = parts.rest.isEmpty && authority.hasSuffix("*") ? nil : regex(parts.rest)
        let fromScheme = pattern.contains("://")
        let fromHost = parts.scheme.isEmpty
        return URLText(url.absoluteString).spellingParts().contains { link in
            var starts: [String] = []
            if fromScheme { starts.append(link.scheme) }
            if fromHost { starts.append("") }
            return starts.contains { start in
                if anyHost { return RegexSearch.matches(whole, in: start + link.authority + link.rest) }
                guard RegexSearch.matches(head, in: start + link.authority) else { return false }
                return rest.map { RegexSearch.matches($0, in: link.rest) } ?? true
            }
        }
    }
    return URLText.patternSpellings(value).contains(where: matches)
}

private let loginGridLinks = [
    // A login that spells another site.
    "https://example.com@evil.net/admin/x", "https://example.com@evil.net/", "https://example.com@evil.net",
    "http://example.com@evil.net/admin/x", "https://example.com:443@evil.net/admin/x",
    "https://example.com%5C@evil.net/admin/x", "https://example.com@evil.net:8443/admin/x",
    "https://a.example.com@evil.net/x", "https://example.com@evil.net/login?next=https://a.b/c",
    "https://a%40example.com@evil.net/admin/x", "https://[::1]@evil.net/a",
    // An ordinary login.
    "https://me@example.com/admin/x", "https://me:secret@example.com:8443/admin/x", "https://me@a.example.com/x",
    "https://me@example.com./admin/x", "https://me@example.org/admin/x", "https://evil.net@example.com/admin/x",
    "https://admin@evil.net/admin/x", "http://me@[::1]:8080/a", "https://me@example.com",
    "https://me@example.com/login?next=https://a.b/c",
    // No login.
    "https://example.com/admin/x", "https://example.org/admin/x", "https://a.example.com/x",
    "https://example.com:8443/admin/x", "https://example.com./admin/x", "https://example.com",
    "https://example.com.evil.net/", "https://evil.net/admin/x", "https://evil.net/@example.com/admin/x",
    "https://example.com/users/@me", "http://[::1]:8080/a", "file:///Users/me/a.html",
]

private let loginGridPatterns = [
    // No login written, a `*` in the host.
    "example.*/admin/*", "example.*/*", "*.example.com/*", "*example.com/*", "example.com*/admin/*", "e*/admin/*",
    "ex*/admin/*",
    "*.*/admin/*", "*.com/admin/*", "*.net/admin/*", "ex*le.com/admin/*", "*.com./admin/*", "example.*?*",
    "example.*:8443/admin/*", "example.com:*/admin/*", "*:8443/*", "*:443*/admin/*", "[*]:8080/a", "[*]/a",
    "https://example.*/admin/*", "*://example.*/admin/*", "http*://example.*/*", "https://*.example.com/*",
    "http*/login?next=https://*", "example.*/login?next=https://*",
    // No login written, no `*` in the host.
    "example.com/admin/*", "example.com./admin/*", "https://example.com/*", "example.com/*@*", "evil.net/*",
    // The host part is only `*`.
    "*", "*/admin/*", "*/*", "https://*", "https://*/admin/*", "*://*", "http*://*", "*/login?next=https://*",
    // The pattern ends in its host part with a `*`.
    "https://example.com*", "*://example.com*", "https://*.example.com*", "https://example.*",
    "https://example.*.net*", "https://ex*l.net*", "*://example.*.net*", "https://*.net*", "https://*:8443*",
    // A login written.
    "*@example.com/*", "*@*/admin/*", "me@*/admin/*", "me@example.*/admin/*", "me@*.example.com/*", "*@evil.net/*",
    "example.*@evil.net/*", "https://*@example.com/*", "*://me:*@example.com:*/*", "https://me@*",
    "https://*@*.net*", "*@example.com:8443/*",
    // Only a host.
    "example.*", "*.example.com", "*example*", "example.com*", "*evil.net", "*@*", "*@example.com",
]

@Test func wildcardAnswersChangeOnlyWhereAHostStarCrossedTheLogin() {
    var lost: [String] = []
    var gained: [String] = []
    var same = 0
    for pattern in loginGridPatterns {
        for link in loginGridLinks {
            let before = matchedWithTheLoginInTheHostPart(pattern, u(link))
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
    // Every link lost has a login and goes to evil.net, and no pattern that lost one writes a
    // login or names evil.net.
    #expect(lost.allSatisfy { $0.contains("@evil.net") && !$0.contains("@evil.net/*") })
    #expect(lost.allSatisfy { !$0.components(separatedBy: "  ")[0].contains("@") })
    #expect(gained == expectedGained, "\(gained.joined(separator: "\n"))")
    #expect(same == loginGridPatterns.count * loginGridLinks.count - expectedLost.count - expectedGained.count)
    #expect(same > 2000)
}

/// Every pair the grid stopped matching. In each the pattern writes no login, the link's host is
/// evil.net, and the old match needed a `*` of the pattern's host part to run across the link's
/// "@", taking some or all of the login for part of the host.
private let expectedLost: [String] = [
    "example.*/admin/*  https://example.com@evil.net/admin/x",
    "example.*/admin/*  http://example.com@evil.net/admin/x",
    "example.*/admin/*  https://example.com:443@evil.net/admin/x",
    "example.*/admin/*  https://example.com%5C@evil.net/admin/x",
    "example.*/admin/*  https://example.com@evil.net:8443/admin/x",
    "example.*/*  https://example.com@evil.net/admin/x",
    "example.*/*  https://example.com@evil.net/",
    "example.*/*  http://example.com@evil.net/admin/x",
    "example.*/*  https://example.com:443@evil.net/admin/x",
    "example.*/*  https://example.com%5C@evil.net/admin/x",
    "example.*/*  https://example.com@evil.net:8443/admin/x",
    "example.*/*  https://example.com@evil.net/login?next=https://a.b/c",
    "example.com*/admin/*  https://example.com@evil.net/admin/x",
    "example.com*/admin/*  http://example.com@evil.net/admin/x",
    "example.com*/admin/*  https://example.com:443@evil.net/admin/x",
    "example.com*/admin/*  https://example.com%5C@evil.net/admin/x",
    "example.com*/admin/*  https://example.com@evil.net:8443/admin/x",
    "ex*/admin/*  https://example.com@evil.net/admin/x",
    "ex*/admin/*  http://example.com@evil.net/admin/x",
    "ex*/admin/*  https://example.com:443@evil.net/admin/x",
    "ex*/admin/*  https://example.com%5C@evil.net/admin/x",
    "ex*/admin/*  https://example.com@evil.net:8443/admin/x",
    "example.*:8443/admin/*  https://example.com@evil.net:8443/admin/x",
    "example.com:*/admin/*  https://example.com:443@evil.net/admin/x",
    "*:443*/admin/*  https://example.com:443@evil.net/admin/x",
    "https://example.*/admin/*  https://example.com@evil.net/admin/x",
    "https://example.*/admin/*  https://example.com:443@evil.net/admin/x",
    "https://example.*/admin/*  https://example.com%5C@evil.net/admin/x",
    "https://example.*/admin/*  https://example.com@evil.net:8443/admin/x",
    "*://example.*/admin/*  https://example.com@evil.net/admin/x",
    "*://example.*/admin/*  http://example.com@evil.net/admin/x",
    "*://example.*/admin/*  https://example.com:443@evil.net/admin/x",
    "*://example.*/admin/*  https://example.com%5C@evil.net/admin/x",
    "*://example.*/admin/*  https://example.com@evil.net:8443/admin/x",
    "http*://example.*/*  https://example.com@evil.net/admin/x",
    "http*://example.*/*  https://example.com@evil.net/",
    "http*://example.*/*  http://example.com@evil.net/admin/x",
    "http*://example.*/*  https://example.com:443@evil.net/admin/x",
    "http*://example.*/*  https://example.com%5C@evil.net/admin/x",
    "http*://example.*/*  https://example.com@evil.net:8443/admin/x",
    "http*://example.*/*  https://example.com@evil.net/login?next=https://a.b/c",
    "example.*/login?next=https://*  https://example.com@evil.net/login?next=https://a.b/c",
    "https://example.*.net*  https://example.com@evil.net/admin/x",
    "https://example.*.net*  https://example.com@evil.net/",
    "https://example.*.net*  https://example.com@evil.net",
    "https://example.*.net*  https://example.com:443@evil.net/admin/x",
    "https://example.*.net*  https://example.com%5C@evil.net/admin/x",
    "https://example.*.net*  https://example.com@evil.net:8443/admin/x",
    "https://example.*.net*  https://example.com@evil.net/login?next=https://a.b/c",
    "https://ex*l.net*  https://example.com@evil.net/admin/x",
    "https://ex*l.net*  https://example.com@evil.net/",
    "https://ex*l.net*  https://example.com@evil.net",
    "https://ex*l.net*  https://example.com:443@evil.net/admin/x",
    "https://ex*l.net*  https://example.com%5C@evil.net/admin/x",
    "https://ex*l.net*  https://example.com@evil.net:8443/admin/x",
    "https://ex*l.net*  https://example.com@evil.net/login?next=https://a.b/c",
    "*://example.*.net*  https://example.com@evil.net/admin/x",
    "*://example.*.net*  https://example.com@evil.net/",
    "*://example.*.net*  https://example.com@evil.net",
    "*://example.*.net*  http://example.com@evil.net/admin/x",
    "*://example.*.net*  https://example.com:443@evil.net/admin/x",
    "*://example.*.net*  https://example.com%5C@evil.net/admin/x",
    "*://example.*.net*  https://example.com@evil.net:8443/admin/x",
    "*://example.*.net*  https://example.com@evil.net/login?next=https://a.b/c",
]

/// Every pair the grid started matching: a pattern that writes the host's trailing dot and no
/// login, against a link with both. The login used to be dropped only together with the dot.
private let expectedGained: [String] = [
    "example.com./admin/*  https://me@example.com./admin/x"
]
