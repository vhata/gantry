import Foundation
import Testing

@testable import GantryCore

private func u(_ s: String) -> URL { URL(string: s)! }
private func domain(_ value: String, _ url: String) -> Bool {
    Matcher.matches(URLPattern(kind: .domain, value: value), url: u(url))
}
private func wildcard(_ value: String, _ url: String) -> Bool {
    Matcher.matches(URLPattern(kind: .wildcard, value: value), url: u(url))
}

/// Hosts that end in ".example.com" only once a percent-encoded character has been decoded or
/// skipped over. None is a name DNS can hold.
private let disguisedHosts = [
    "evil.net%2F.example.com", "evil.net%2f.example.com", "evil.net%5C.example.com", "evil.net%5c.example.com",
    "evil.net%40.example.com", "evil.net%3F.example.com", "evil.net%3f.example.com", "evil.net%23.example.com",
    "evil.net%00.example.com", "evil.net%20.example.com", "evil.net%3A80.example.com", "evil.net%252F.example.com",
    "evil.net%EF%BC%8F.example.com", "evil%2Eexample.com", "evil.net%2F%2Eexample.com",
]

// MARK: What Foundation hands us

@Test func foundationDecodesTheHostAndKeepsTheLinksText() {
    // `URL.host` is the decoded host; the text of the link still has the escape.
    let link = u("https://evil.net%2F.example.com/a")
    #expect(link.host == "evil.net/.example.com")
    #expect(link.absoluteString == "https://evil.net%2F.example.com/a")
    #expect(URLText(link.absoluteString).host == "evil.net%2F.example.com")
    #expect(u("https://evil.net%5C.example.com/a").host == "evil.net\\.example.com")
    #expect(u("https://evil.net%40.example.com/a").host == "evil.net@.example.com")
    #expect(u("https://evil.net%3F.example.com/a").host == "evil.net?.example.com")
    #expect(u("https://evil.net%23.example.com/a").host == "evil.net#.example.com")
    #expect(u("https://evil%2Eexample.com/").host == "evil.example.com")
    #expect(u("https://example%2Ecom/").host == "example.com")
    // However the host is decoded, or not, the text has a "%" in it.
    for host in disguisedHosts + ["example%2Ecom", "ex%61mple.com", "EXAMPLE%2ecom."] {
        let text = URLText(u("https://\(host)/a").absoluteString)
        #expect(text.host == host)
        #expect(text.hostHoldsEscape, "\(host)")
    }
    // With a login and a port around it.
    #expect(URLText(u("https://me@evil.net%2F.example.com:8443/a").absoluteString).hostHoldsEscape)
    // An escape anywhere but the host is not one in the host.
    #expect(!URLText(u("https://a%2Fb@example.com/c%2Fd?e=%2F#%2F").absoluteString).hostHoldsEscape)
}

@Test func ordinaryHostsHoldNoEscape() {
    let hosts = [
        "example.com", "EXAMPLE.com.", "a.b.example.com", "xn--bcher-kva.de", "localhost", "127.0.0.1", "[::1]",
        "[fe80::1]", "[::ffff:192.0.2.1]", "my_host.example.com",
    ]
    for host in hosts {
        #expect(!URLText(u("https://me@\(host):8443/a").absoluteString).hostHoldsEscape, "\(host)")
    }
    // An accented host typed into a link. Where Foundation takes it (macOS 14 and later) it
    // arrives converted, not percent-encoded.
    if let link = URL(string: "https://bücher.de/") {
        #expect(!URLText(link.absoluteString).hostHoldsEscape)
    }
    // An internationalised name written as percent-encoded UTF-8: letters, marks and digits.
    for host in [
        "b%C3%BCcher.de", "B%c3%bcCHER.de", "%E4%BE%8B%E3%81%88.jp", "www.cafe%CC%81.fr", "%D9%A1%D9%A2.example.com",
    ] {
        #expect(!URLText(u("https://\(host)/a").absoluteString).hostHoldsEscape, "\(host)")
    }
    // Anything else beyond ASCII is not part of a name: a full-width "/", "." or "@", a
    // space, or bytes that are not UTF-8.
    for host in [
        "evil.net%EF%BC%8F.example.com", "evil%E3%80%82example.com", "evil.net%EF%BC%A0.example.com",
        "evil.net%E2%80%8B.example.com", "evil.net%C2%A0.example.com", "evil.net%FF.example.com",
        "evil.net%C3.example.com", "b%C3%BCcher%2F.example.com", "b%C3%2F.example.com",
    ] {
        #expect(URLText("https://\(host)/a").hostHoldsEscape, "\(host)")
    }
    // A "%" that starts no escape. Foundation does not make a URL of these.
    #expect(URLText("https://evil.net%.example.com/").hostHoldsEscape)
    #expect(URLText("https://evil.net%2").hostHoldsEscape)
    #expect(URLText("https://evil.net%zz.example.com/").hostHoldsEscape)
    #expect(URL(string: "https://evil.net%zz.example.com/") == nil)
    // An IPv6 address with a zone carries a "%" of its own.
    #expect(!URLText("http://[fe80::1%25en0]/").hostHoldsEscape)
    #expect(!URLText("http://[fe80::1%25en0]:8080/a").hostHoldsEscape)
    #expect(!URLText("http://[fe80::1%en0]/").hostHoldsEscape)
    #expect(!URLText("http://[FE80::1%25utun3]/").hostHoldsEscape)
    // Brackets alone do not make one, nor does a zone that could spell a domain.
    #expect(URLText("http://[evil.net%2F.example.com]/").hostHoldsEscape)
    #expect(URLText("http://[evil.net%252F.example.com]/").hostHoldsEscape)
    #expect(URLText("http://[bad.cafe%25.example.com]/").hostHoldsEscape)
    #expect(URLText("http://[fe80::1%25.example.com]/").hostHoldsEscape)
    #expect(URLText("http://[fe80::1%25en0%2F.example.com]/").hostHoldsEscape)
    #expect(URLText("http://[fe80::1%25en0].example.com/").hostHoldsEscape)
}

// MARK: Domain

@Test func domainDoesNotMatchAHostWithAPercentEncodedCharacter() {
    for host in disguisedHosts {
        #expect(!domain("example.com", "https://\(host)/a"), "\(host)")
        #expect(!domain("*.example.com", "https://\(host)/a"), "\(host)")
        #expect(!domain("example.com", "https://\(host)"), "\(host)")
        #expect(!domain("example.com:443", "https://\(host)/a"), "\(host)")
        #expect(!domain("example.com", "http://me@\(host):8080/a?b#c"), "\(host)")
        #expect(!domain("example.com", "https://\(host.uppercased())./a"), "\(host)")
    }
    // The other way round: the site's name first, then an encoded end of host.
    for escape in ["%2F", "%2f", "%5C", "%40", "%3F", "%23", "%00", "%20", "%252F"] {
        #expect(!domain("evil.net", "https://example.com\(escape).evil.net/a"), "\(escape)")
        #expect(!domain("example.com", "https://example.com\(escape).evil.net/a"), "\(escape)")
    }
    // A host that decodes to the domain itself is not taken for it either.
    #expect(!domain("example.com", "https://example%2Ecom/"))
    #expect(!domain("example.com", "https://example%2ecom/"))
    #expect(!domain("example.com", "https://ex%61mple.com/"))
    #expect(!domain("example.com", "https://www%2Eexample.com/"))
    #expect(!domain("example.com", "https://ex%61mple%2Ecom/"))
}

@Test func domainStillMatchesOrdinaryHosts() {
    #expect(domain("example.com", "https://example.com/a%2Fb?c=%2F#%40"))
    #expect(domain("example.com", "https://a%2Fb:c%40d@www.example.com/"))
    #expect(domain("example.com", "https://WWW.Example.COM./"))
    #expect(domain("example.com:8443", "https://me@a.example.com:8443/"))
    #expect(domain("xn--bcher-kva.de", "https://xn--bcher-kva.de/"))
    #expect(domain("bücher.de", "https://www.xn--bcher-kva.de/"))
    if let typed = URL(string: "https://bücher.de/") {
        #expect(Matcher.matches(URLPattern(kind: .domain, value: "xn--bcher-kva.de"), url: typed))
    }
    // Percent-encoded UTF-8 in a name is read as it was: decoded, so not as the "xn--" form.
    #expect(u("https://b%C3%BCcher.de/").host == "bücher.de")
    #expect(domain("de", "https://b%C3%BCcher.de/"))
    #expect(!domain("bücher.de", "https://b%C3%BCcher.de/"))
    #expect(wildcard("*.de", "https://b%C3%BCcher.de/"))
    #expect(wildcard("*.de/*", "https://b%C3%BCcher.de/a"))
    #expect(domain("[::1]", "http://[::1]:8080/a"))
    #expect(domain("127.0.0.1", "http://127.0.0.1/"))
    // An IPv6 address with a zone, as Foundation reads the pattern and the link.
    #expect(u("http://[fe80::1%25en0]/").host == "fe80::1%en0")
    #expect(domain("[fe80::1%en0]", "http://[fe80::1%25en0]/"))
    #expect(domain("[fe80::1%en0]:8080", "http://[fe80::1%25en0]:8080/a"))
    #expect(!domain("[fe80::1%en1]", "http://[fe80::1%25en0]/"))
}

@Test func domainDoesNotMatchABracketedHostThatHidesAnEscape() {
    #expect(!domain("example.com", "http://[evil.net%252F.example.com]/"))
    #expect(!domain("example.com", "http://[fe80::1%25.example.com]/"))
    #expect(!domain("example.com", "http://[bad.cafe%25.example.com]/"))
}

// MARK: Wildcard

@Test func wildcardHostStarDoesNotTakeInAPercentEncodedCharacter() {
    for host in disguisedHosts {
        // Only a host.
        #expect(!wildcard("*.example.com", "https://\(host)/a"), "\(host)")
        #expect(!wildcard("*example.com", "https://\(host)/a"), "\(host)")
        #expect(!wildcard("*.example.*", "https://\(host)/a"), "\(host)")
        #expect(!wildcard("*.EXAMPLE.com", "https://\(host)./a"), "\(host)")
        // A host and a path.
        #expect(!wildcard("*.example.com/*", "https://\(host)/a"), "\(host)")
        #expect(!wildcard("*.example.com/*", "https://\(host)"), "\(host)")
        #expect(!wildcard("*.example.com/*", "https://me@\(host)./a"), "\(host)")
        #expect(!wildcard("*.example.com:8443/*", "https://\(host):8443/a"), "\(host)")
        #expect(!wildcard("https://*.example.com/*", "https://\(host)/a"), "\(host)")
        #expect(!wildcard("*://*.example.com/*", "https://\(host)/a"), "\(host)")
        #expect(!wildcard("*.example.com?*", "https://\(host)?a=1"), "\(host)")
        #expect(!wildcard("*@*.example.com/*", "https://me@\(host)/a"), "\(host)")
        // A pattern ending in its host part: the `*`s before the last still stop at the escape.
        #expect(!wildcard("https://*.example.com*", "https://\(host)/a"), "\(host)")
    }
    // The site's name first.
    for escape in ["%2F", "%2f", "%5C", "%40", "%3F", "%23", "%00", "%20", "%252F"] {
        let link = "https://example.com\(escape).evil.net/admin/x"
        #expect(!wildcard("example.*/admin/*", link), "\(escape)")
        #expect(!wildcard("example.com*/admin/*", link), "\(escape)")
        #expect(!wildcard("https://example.*/admin/*", link), "\(escape)")
        #expect(!wildcard("example.*.net", link), "\(escape)")
        #expect(!wildcard("example.com*.net", link), "\(escape)")
        #expect(!wildcard("*.net", link), "\(escape)")
        #expect(!wildcard("*.net/admin/*", link), "\(escape)")
    }
    // A host-only pattern no longer sees the decoded host.
    #expect(!wildcard("example.com", "https://example%2Ecom/"))
    #expect(!wildcard("example.com", "https://ex%61mple.com/"))
    #expect(!wildcard("*.example.com", "https://www%2Eexample.com/"))
}

@Test func wildcardShapesThatNameNoSiteStillTakeAnEncodedHost() {
    let link = "https://evil.net%2F.example.com/admin/x"
    // A host part that is only `*`.
    #expect(wildcard("*", link))
    #expect(wildcard("*/admin/*", link))
    #expect(wildcard("https://*/admin/*", link))
    #expect(wildcard("*://*", link))
    // A `*` that ends a pattern with no path says how the link starts, as it does for
    // "https://example.com.evil.net/".
    #expect(wildcard("https://example.com*", "https://example.com%2F.evil.net/a"))
    #expect(wildcard("example.com*", "https://example.com%2F.evil.net/a"))
    #expect(wildcard("example.*", "https://example.com%2F.evil.net/a"))
    #expect(wildcard("https://evil.net*", link))
    // A pattern that writes the escape itself means that host.
    #expect(wildcard("evil.net%2F.example.com/*", link))
    #expect(wildcard("evil.net%2F.*/admin/*", link))
    #expect(wildcard("evil.net%2F.example.com", link))
    #expect(wildcard("evil.net%2f.example.com/*", link))
    // The path is still the path.
    #expect(wildcard("example.com/*", "https://example.com/a%2Fb"))
    #expect(wildcard("*.example.com/*%2F*", "https://a.example.com/a%2Fb"))
    #expect(wildcard("*.example.com/*", "https://a%2Fb@www.example.com/c"))
}

@Test func wildcardStillMatchesAnIPv6AddressWithAZone() {
    #expect(wildcard("fe80::*", "http://[fe80::1%25en0]/a"))
    #expect(wildcard("*en0", "http://[fe80::1%25en0]/a"))
    #expect(wildcard("[fe80::*]/*", "http://[fe80::1%25en0]/a"))
    #expect(wildcard("[*]:8080/a", "http://[fe80::1%25en0]:8080/a"))
    #expect(wildcard("http://[fe80::*", "http://[fe80::1%25en0]/a"))
}

// MARK: Handoff

@Test func handoffIgnoresAHostWithAPercentEncodedCharacter() {
    let path = "/channels/123456789012345678/234567890123456789"
    #expect(HandoffRewriter.handoff(for: u("https://discord.com" + path))?.app == .discord)
    #expect(HandoffRewriter.handoff(for: u("https://www.discord.com" + path))?.app == .discord)
    let hosts = [
        "evil.net%2F.discord.com", "evil.net%5C.discord.com", "evil.net%40.discord.com", "evil.net%3F.discord.com",
        "evil.net%23.discord.com", "discord.com%2F.evil.net", "www.discord.com%2F.evil.net", "evil%2Ediscord.com",
        "discord%2Ecom", "disc%6Frd.com", "www%2Ediscord.com", "www.discord%2ecom",
    ]
    for host in hosts {
        #expect(HandoffRewriter.handoff(for: u("https://\(host)\(path)")) == nil, "\(host)")
    }
    #expect(HandoffRewriter.handoff(for: u("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC"))?.app == .spotify)
    #expect(HandoffRewriter.handoff(for: u("https://open%2Espotify.com/track/4uLU6hMCjMI75M1A2tKUQC")) == nil)
    #expect(HandoffRewriter.handoff(for: u("https://open.spotify%2Ecom/track/4uLU6hMCjMI75M1A2tKUQC")) == nil)
    #expect(HandoffRewriter.handoff(for: u("https://w%61.me/15551234567")) == nil)
    // An escape in the path is not one in the host.
    #expect(HandoffRewriter.handoff(for: u("https://wa.me/%2B15551234567"))?.app == .whatsApp)
}

// MARK: What changed, pair by pair

/// Domain and Wildcard matching as they were while the link's host was read decoded, from
/// `URL.host`: copies of `Matcher.domainMatches` and `Matcher.wildcardMatches` from before a
/// percent-encoded character in the host was looked for.
private func matchedWithTheHostDecoded(_ pattern: URLPattern, _ url: URL) -> Bool {
    func regex(_ text: String, star: String = ".*", anchoredAtEnd: Bool = true) -> String {
        let body = text.components(separatedBy: "*").map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: star)
        return "^" + body + (anchoredAtEnd ? "$" : "")
    }
    func domainMatches(_ value: String) -> Bool {
        guard let host = url.host.map(URLText.canonicalHost), !host.isEmpty else { return false }
        let (domain, port) = Matcher.domainAndPort(value)
        guard !domain.isEmpty, host == domain || host.hasSuffix("." + domain) else { return false }
        guard let port else { return true }
        let implied = ["http": 80, "https": 443][url.scheme?.lowercased() ?? ""]
        return port == (url.port ?? implied)
    }
    func wildcardMatches(_ pattern: String) -> Bool {
        let parts = URLText(pattern)
        if parts.scheme.isEmpty, parts.rest.isEmpty {
            let host = url.host ?? ""
            return [host, URLText.canonicalHost(host)].contains { RegexSearch.matches(regex(pattern), in: $0) }
        }
        let site = parts.host + parts.port
        let authority = parts.userInfo + site
        let anyHost = !authority.isEmpty && authority.allSatisfy { $0 == "*" }
        let whole = regex(pattern)
        let login = parts.userInfo.isEmpty ? nil : regex(parts.scheme + parts.userInfo)
        let host = regex(login == nil ? parts.scheme + site : site)
        let rest = parts.rest.isEmpty && authority.hasSuffix("*") ? nil : regex(parts.rest)
        let runningOn =
            rest == nil && login == nil
            ? regex(String((parts.scheme + site).dropLast()), star: "[^@]*", anchoredAtEnd: false) : nil
        let fromScheme = pattern.contains("://")
        let fromHost = parts.scheme.isEmpty
        return URLText(url.absoluteString).spellingParts().contains { link in
            var starts: [String] = []
            if fromScheme { starts.append(link.scheme) }
            if fromHost { starts.append("") }
            return starts.contains { start in
                if anyHost { return RegexSearch.matches(whole, in: start + link.authority + link.rest) }
                if let runningOn, !link.login.isEmpty, RegexSearch.matches(runningOn, in: start + link.authority) {
                    return true
                }
                if let login {
                    guard RegexSearch.matches(login, in: start + link.login) else { return false }
                    guard RegexSearch.matches(host, in: link.site) else { return false }
                } else {
                    guard RegexSearch.matches(host, in: start + link.site) else { return false }
                }
                return rest.map { RegexSearch.matches($0, in: link.rest) } ?? true
            }
        }
    }
    let value = pattern.value
    switch pattern.kind {
    case .domain: return domainMatches(value)
    case .wildcard: return URLText.patternSpellings(value).contains(where: wildcardMatches)
    default: return Matcher.matches(pattern, url: url)
    }
}

private let encodedGridLinks = [
    // A host that reads as part of example.com once an escape is decoded or skipped.
    "https://evil.net%2F.example.com/a", "https://evil.net%2f.example.com/a", "https://evil.net%5C.example.com/a",
    "https://evil.net%40.example.com/a", "https://evil.net%3F.example.com/a", "https://evil.net%23.example.com/a",
    "https://evil.net%00.example.com/a", "https://evil.net%20.example.com/a", "https://evil.net%252F.example.com/a",
    "https://evil.net%2F.example.com", "https://me@evil.net%2F.example.com:8443/a",
    "https://evil.net%2F.example.com./a", "http://[evil.net%252F.example.com]/a",
    "http://[fe80::1%25.example.com]/a",
    // The site's name first, then the escape.
    "https://example.com%2F.evil.net/a", "https://example.com%40evil.net/a", "https://example.com%23.evil.net/a",
    // A host that decodes to a name.
    "https://evil%2Eexample.com/a", "https://example%2Ecom/a", "https://ex%61mple.com/a",
    "https://www%2Eexample.com/a",
    // A full-width "/" and an ideographic full stop, as percent-encoded UTF-8.
    "https://evil.net%EF%BC%8F.example.com/a", "https://evil%E3%80%82example.com/a",
    // An internationalised name as percent-encoded UTF-8, which is not an escape to refuse.
    "https://b%C3%BCcher.de/a", "https://www.b%C3%BCcher.de./a",
    // Hosts with no escape, and escapes that are not in the host.
    "https://example.com/a", "https://www.example.com/a", "https://WWW.EXAMPLE.COM./a", "https://example.com",
    "https://me@a.example.com:8443/a", "https://example.com/a%2Fb?c=%2F#%40", "https://a%2Fb@www.example.com/a",
    "https://example.com.evil.net/a", "https://evil.net/a", "https://evil.net/x.example.com/a",
    "https://example.com@evil.net/a", "https://xn--bcher-kva.de/a", "http://127.0.0.1:8080/a", "http://[::1]:8080/a",
    "http://[fe80::1%25en0]/a", "http://[fe80::1%25en0]:8080/a", "file:///Users/me/a.html",
]

private let encodedGridPatterns: [URLPattern] =
    [
        "example.com", "*.example.com", "www.example.com", "example.com:443", "example.com:8443", "evil.net", "com",
        "de",
        "https://example.com/a", "bücher.de", "xn--bcher-kva.de", "127.0.0.1", "[::1]", "[fe80::1%en0]",
        "[fe80::1%25en0]", "evil.net%2F.example.com", "evil.net/.example.com",
    ].map { URLPattern(kind: .domain, value: $0) }
    + [
        // Only a host.
        "example.com", "*.example.com", "*example.com", "*.example.*", "example.*", "example.com*", "*.net",
        "*evil.net", "evil.net*", "*.com", "*", "*.de", "fe80::*", "[fe80::*", "*en0", "::1",
        "evil.net%2F.example.com", "evil.net/.example.com", "*%2F*", "*.example.com*",
        // A host and a path.
        "*.example.com/*", "*example.com/*", "example.com/*", "example.*/*", "example.com*/a", "*.net/*", "*.com/*",
        "https://*.example.com/*", "*://*.example.com/*", "*.example.com:8443/*", "*@*.example.com:*/*",
        "*.example.com./*", "[fe80::*]/*", "[*]:8080/a", "[*]/a", "evil.net%2F.example.com/*", "evil.net%2F*/*",
        "*%2F*/*", "*.example.com/*%2F*",
        // The host part is only `*`.
        "*/a", "*/*", "https://*/a", "*://*",
        // The pattern ends in its host part with a `*`.
        "https://example.com*", "https://*.example.com*", "https://example.*", "https://evil.net*", "https://*.net*",
        "http://[fe80::*",
    ].map { URLPattern(kind: .wildcard, value: $0) }

private func label(_ pattern: URLPattern, _ link: String) -> String {
    "\(pattern.kind == .domain ? "domain" : "wildcard")  \(pattern.value)  \(link)"
}

@Test func answersChangeOnlyForLinksWithAPercentEncodedCharacterInTheHost() {
    var lost: [String] = []
    var gained: [String] = []
    var same = 0
    for pattern in encodedGridPatterns {
        for link in encodedGridLinks {
            let before = matchedWithTheHostDecoded(pattern, u(link))
            let now = Matcher.matches(pattern, url: u(link))
            if before == now {
                same += 1
            } else if before {
                lost.append(label(pattern, link))
            } else {
                gained.append(label(pattern, link))
            }
        }
    }
    #expect(lost == expectedLost, "\(lost.joined(separator: "\n"))")
    #expect(gained == expectedGained, "\(gained.joined(separator: "\n"))")
    // Every link whose answer changed has an escape in its host, and it is not the zone of an
    // IPv6 address.
    for pair in lost + gained {
        let link = pair.components(separatedBy: "  ")[2]
        #expect(URLText(u(link).absoluteString).hostHoldsEscape, "\(pair)")
        #expect(!link.contains("%25en0") && !link.contains("%C3%BCcher"), "\(pair)")
    }
    // No pattern gained a link unless it writes an escape or a bracket itself.
    #expect(gained.allSatisfy { $0.components(separatedBy: "  ")[1].contains(where: { "%[".contains($0) }) })
    #expect(same == encodedGridPatterns.count * encodedGridLinks.count - expectedLost.count - expectedGained.count)
    #expect(same > 2000)
}

/// The two pairs of this grid that stopped matching later, when brackets around something that
/// is not an IPv6 address stopped being taken off the host (`URLText.hostMisusesBrackets`). Each
/// is a host-only pattern ending in a `*`, which had been compared with what stood inside the
/// link's brackets as though the host began there. `BracketedHostBoundaryTests` pins that change
/// over its own grid.
private let lostToTheBrackets = [
    "wildcard  evil.net*  http://[evil.net%252F.example.com]/a",
    "wildcard  fe80::*  http://[fe80::1%25.example.com]/a",
]

/// Every pair the grid stopped matching. In each the link's host holds an escape. A Domain
/// pattern lost the link because it had been compared with the decoded host; a Wildcard pattern
/// lost it because a `*` of its host had to take in a "%", or because a host-only pattern had
/// been compared with the decoded host and is now compared with the host as the link writes it.
private let expectedLost: [String] = [
    "domain  example.com  https://evil.net%2F.example.com/a",
    "domain  example.com  https://evil.net%2f.example.com/a",
    "domain  example.com  https://evil.net%5C.example.com/a",
    "domain  example.com  https://evil.net%40.example.com/a",
    "domain  example.com  https://evil.net%3F.example.com/a",
    "domain  example.com  https://evil.net%23.example.com/a",
    "domain  example.com  https://evil.net%00.example.com/a",
    "domain  example.com  https://evil.net%20.example.com/a",
    "domain  example.com  https://evil.net%252F.example.com/a",
    "domain  example.com  https://evil.net%2F.example.com",
    "domain  example.com  https://me@evil.net%2F.example.com:8443/a",
    "domain  example.com  https://evil.net%2F.example.com./a",
    "domain  example.com  http://[evil.net%252F.example.com]/a",
    "domain  example.com  http://[fe80::1%25.example.com]/a",
    "domain  example.com  https://evil%2Eexample.com/a",
    "domain  example.com  https://example%2Ecom/a",
    "domain  example.com  https://ex%61mple.com/a",
    "domain  example.com  https://www%2Eexample.com/a",
    "domain  example.com  https://evil.net%EF%BC%8F.example.com/a",
    "domain  *.example.com  https://evil.net%2F.example.com/a",
    "domain  *.example.com  https://evil.net%2f.example.com/a",
    "domain  *.example.com  https://evil.net%5C.example.com/a",
    "domain  *.example.com  https://evil.net%40.example.com/a",
    "domain  *.example.com  https://evil.net%3F.example.com/a",
    "domain  *.example.com  https://evil.net%23.example.com/a",
    "domain  *.example.com  https://evil.net%00.example.com/a",
    "domain  *.example.com  https://evil.net%20.example.com/a",
    "domain  *.example.com  https://evil.net%252F.example.com/a",
    "domain  *.example.com  https://evil.net%2F.example.com",
    "domain  *.example.com  https://me@evil.net%2F.example.com:8443/a",
    "domain  *.example.com  https://evil.net%2F.example.com./a",
    "domain  *.example.com  http://[evil.net%252F.example.com]/a",
    "domain  *.example.com  http://[fe80::1%25.example.com]/a",
    "domain  *.example.com  https://evil%2Eexample.com/a",
    "domain  *.example.com  https://example%2Ecom/a",
    "domain  *.example.com  https://ex%61mple.com/a",
    "domain  *.example.com  https://www%2Eexample.com/a",
    "domain  *.example.com  https://evil.net%EF%BC%8F.example.com/a",
    "domain  www.example.com  https://www%2Eexample.com/a",
    "domain  example.com:443  https://evil.net%2F.example.com/a",
    "domain  example.com:443  https://evil.net%2f.example.com/a",
    "domain  example.com:443  https://evil.net%5C.example.com/a",
    "domain  example.com:443  https://evil.net%40.example.com/a",
    "domain  example.com:443  https://evil.net%3F.example.com/a",
    "domain  example.com:443  https://evil.net%23.example.com/a",
    "domain  example.com:443  https://evil.net%00.example.com/a",
    "domain  example.com:443  https://evil.net%20.example.com/a",
    "domain  example.com:443  https://evil.net%252F.example.com/a",
    "domain  example.com:443  https://evil.net%2F.example.com",
    "domain  example.com:443  https://evil.net%2F.example.com./a",
    "domain  example.com:443  https://evil%2Eexample.com/a",
    "domain  example.com:443  https://example%2Ecom/a",
    "domain  example.com:443  https://ex%61mple.com/a",
    "domain  example.com:443  https://www%2Eexample.com/a",
    "domain  example.com:443  https://evil.net%EF%BC%8F.example.com/a",
    "domain  example.com:8443  https://me@evil.net%2F.example.com:8443/a",
    "domain  evil.net  https://example.com%2F.evil.net/a",
    "domain  evil.net  https://example.com%23.evil.net/a",
    "domain  com  https://evil.net%2F.example.com/a",
    "domain  com  https://evil.net%2f.example.com/a",
    "domain  com  https://evil.net%5C.example.com/a",
    "domain  com  https://evil.net%40.example.com/a",
    "domain  com  https://evil.net%3F.example.com/a",
    "domain  com  https://evil.net%23.example.com/a",
    "domain  com  https://evil.net%00.example.com/a",
    "domain  com  https://evil.net%20.example.com/a",
    "domain  com  https://evil.net%252F.example.com/a",
    "domain  com  https://evil.net%2F.example.com",
    "domain  com  https://me@evil.net%2F.example.com:8443/a",
    "domain  com  https://evil.net%2F.example.com./a",
    "domain  com  http://[evil.net%252F.example.com]/a",
    "domain  com  http://[fe80::1%25.example.com]/a",
    "domain  com  https://evil%2Eexample.com/a",
    "domain  com  https://example%2Ecom/a",
    "domain  com  https://ex%61mple.com/a",
    "domain  com  https://www%2Eexample.com/a",
    "domain  com  https://evil.net%EF%BC%8F.example.com/a",
    "domain  com  https://evil%E3%80%82example.com/a",
    "domain  https://example.com/a  https://evil.net%2F.example.com/a",
    "domain  https://example.com/a  https://evil.net%2f.example.com/a",
    "domain  https://example.com/a  https://evil.net%5C.example.com/a",
    "domain  https://example.com/a  https://evil.net%40.example.com/a",
    "domain  https://example.com/a  https://evil.net%3F.example.com/a",
    "domain  https://example.com/a  https://evil.net%23.example.com/a",
    "domain  https://example.com/a  https://evil.net%00.example.com/a",
    "domain  https://example.com/a  https://evil.net%20.example.com/a",
    "domain  https://example.com/a  https://evil.net%252F.example.com/a",
    "domain  https://example.com/a  https://evil.net%2F.example.com",
    "domain  https://example.com/a  https://me@evil.net%2F.example.com:8443/a",
    "domain  https://example.com/a  https://evil.net%2F.example.com./a",
    "domain  https://example.com/a  http://[evil.net%252F.example.com]/a",
    "domain  https://example.com/a  http://[fe80::1%25.example.com]/a",
    "domain  https://example.com/a  https://evil%2Eexample.com/a",
    "domain  https://example.com/a  https://example%2Ecom/a",
    "domain  https://example.com/a  https://ex%61mple.com/a",
    "domain  https://example.com/a  https://www%2Eexample.com/a",
    "domain  https://example.com/a  https://evil.net%EF%BC%8F.example.com/a",
    "domain  evil.net%2F.example.com  https://evil.net%252F.example.com/a",
    "domain  evil.net%2F.example.com  http://[evil.net%252F.example.com]/a",
    "domain  evil.net/.example.com  https://example.com%2F.evil.net/a",
    "domain  evil.net/.example.com  https://example.com%23.evil.net/a",
    "wildcard  example.com  https://example%2Ecom/a",
    "wildcard  example.com  https://ex%61mple.com/a",
    "wildcard  *.example.com  https://evil.net%2F.example.com/a",
    "wildcard  *.example.com  https://evil.net%2f.example.com/a",
    "wildcard  *.example.com  https://evil.net%5C.example.com/a",
    "wildcard  *.example.com  https://evil.net%40.example.com/a",
    "wildcard  *.example.com  https://evil.net%3F.example.com/a",
    "wildcard  *.example.com  https://evil.net%23.example.com/a",
    "wildcard  *.example.com  https://evil.net%00.example.com/a",
    "wildcard  *.example.com  https://evil.net%20.example.com/a",
    "wildcard  *.example.com  https://evil.net%252F.example.com/a",
    "wildcard  *.example.com  https://evil.net%2F.example.com",
    "wildcard  *.example.com  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *.example.com  https://evil.net%2F.example.com./a",
    "wildcard  *.example.com  http://[evil.net%252F.example.com]/a",
    "wildcard  *.example.com  http://[fe80::1%25.example.com]/a",
    "wildcard  *.example.com  https://evil%2Eexample.com/a",
    "wildcard  *.example.com  https://www%2Eexample.com/a",
    "wildcard  *.example.com  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *example.com  https://evil.net%2F.example.com/a",
    "wildcard  *example.com  https://evil.net%2f.example.com/a",
    "wildcard  *example.com  https://evil.net%5C.example.com/a",
    "wildcard  *example.com  https://evil.net%40.example.com/a",
    "wildcard  *example.com  https://evil.net%3F.example.com/a",
    "wildcard  *example.com  https://evil.net%23.example.com/a",
    "wildcard  *example.com  https://evil.net%00.example.com/a",
    "wildcard  *example.com  https://evil.net%20.example.com/a",
    "wildcard  *example.com  https://evil.net%252F.example.com/a",
    "wildcard  *example.com  https://evil.net%2F.example.com",
    "wildcard  *example.com  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *example.com  https://evil.net%2F.example.com./a",
    "wildcard  *example.com  http://[evil.net%252F.example.com]/a",
    "wildcard  *example.com  http://[fe80::1%25.example.com]/a",
    "wildcard  *example.com  https://evil%2Eexample.com/a",
    "wildcard  *example.com  https://example%2Ecom/a",
    "wildcard  *example.com  https://ex%61mple.com/a",
    "wildcard  *example.com  https://www%2Eexample.com/a",
    "wildcard  *example.com  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *example.com  https://evil%E3%80%82example.com/a",
    "wildcard  *.example.*  https://evil.net%2F.example.com/a",
    "wildcard  *.example.*  https://evil.net%2f.example.com/a",
    "wildcard  *.example.*  https://evil.net%5C.example.com/a",
    "wildcard  *.example.*  https://evil.net%40.example.com/a",
    "wildcard  *.example.*  https://evil.net%3F.example.com/a",
    "wildcard  *.example.*  https://evil.net%23.example.com/a",
    "wildcard  *.example.*  https://evil.net%00.example.com/a",
    "wildcard  *.example.*  https://evil.net%20.example.com/a",
    "wildcard  *.example.*  https://evil.net%252F.example.com/a",
    "wildcard  *.example.*  https://evil.net%2F.example.com",
    "wildcard  *.example.*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *.example.*  https://evil.net%2F.example.com./a",
    "wildcard  *.example.*  http://[evil.net%252F.example.com]/a",
    "wildcard  *.example.*  http://[fe80::1%25.example.com]/a",
    "wildcard  *.example.*  https://evil%2Eexample.com/a",
    "wildcard  *.example.*  https://www%2Eexample.com/a",
    "wildcard  *.example.*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  example.*  https://example%2Ecom/a",
    "wildcard  example.*  https://ex%61mple.com/a",
    "wildcard  example.com*  https://example%2Ecom/a",
    "wildcard  example.com*  https://ex%61mple.com/a",
    "wildcard  *.net  https://example.com%2F.evil.net/a",
    "wildcard  *.net  https://example.com%40evil.net/a",
    "wildcard  *.net  https://example.com%23.evil.net/a",
    "wildcard  *evil.net  https://example.com%2F.evil.net/a",
    "wildcard  *evil.net  https://example.com%40evil.net/a",
    "wildcard  *evil.net  https://example.com%23.evil.net/a",
    lostToTheBrackets[0],
    "wildcard  *.com  https://evil.net%2F.example.com/a",
    "wildcard  *.com  https://evil.net%2f.example.com/a",
    "wildcard  *.com  https://evil.net%5C.example.com/a",
    "wildcard  *.com  https://evil.net%40.example.com/a",
    "wildcard  *.com  https://evil.net%3F.example.com/a",
    "wildcard  *.com  https://evil.net%23.example.com/a",
    "wildcard  *.com  https://evil.net%00.example.com/a",
    "wildcard  *.com  https://evil.net%20.example.com/a",
    "wildcard  *.com  https://evil.net%252F.example.com/a",
    "wildcard  *.com  https://evil.net%2F.example.com",
    "wildcard  *.com  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *.com  https://evil.net%2F.example.com./a",
    "wildcard  *.com  http://[evil.net%252F.example.com]/a",
    "wildcard  *.com  http://[fe80::1%25.example.com]/a",
    "wildcard  *.com  https://evil%2Eexample.com/a",
    "wildcard  *.com  https://example%2Ecom/a",
    "wildcard  *.com  https://ex%61mple.com/a",
    "wildcard  *.com  https://www%2Eexample.com/a",
    "wildcard  *.com  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *.com  https://evil%E3%80%82example.com/a",
    lostToTheBrackets[1],
    "wildcard  evil.net%2F.example.com  https://evil.net%252F.example.com/a",
    "wildcard  evil.net%2F.example.com  http://[evil.net%252F.example.com]/a",
    "wildcard  *%2F*  https://evil.net%252F.example.com/a",
    "wildcard  *%2F*  http://[evil.net%252F.example.com]/a",
    "wildcard  *.example.com*  https://evil.net%2F.example.com/a",
    "wildcard  *.example.com*  https://evil.net%2f.example.com/a",
    "wildcard  *.example.com*  https://evil.net%5C.example.com/a",
    "wildcard  *.example.com*  https://evil.net%40.example.com/a",
    "wildcard  *.example.com*  https://evil.net%3F.example.com/a",
    "wildcard  *.example.com*  https://evil.net%23.example.com/a",
    "wildcard  *.example.com*  https://evil.net%00.example.com/a",
    "wildcard  *.example.com*  https://evil.net%20.example.com/a",
    "wildcard  *.example.com*  https://evil.net%252F.example.com/a",
    "wildcard  *.example.com*  https://evil.net%2F.example.com",
    "wildcard  *.example.com*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *.example.com*  https://evil.net%2F.example.com./a",
    "wildcard  *.example.com*  http://[evil.net%252F.example.com]/a",
    "wildcard  *.example.com*  http://[fe80::1%25.example.com]/a",
    "wildcard  *.example.com*  https://evil%2Eexample.com/a",
    "wildcard  *.example.com*  https://www%2Eexample.com/a",
    "wildcard  *.example.com*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%2F.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%2f.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%5C.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%40.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%3F.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%23.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%00.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%20.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%252F.example.com/a",
    "wildcard  *.example.com/*  https://evil.net%2F.example.com",
    "wildcard  *.example.com/*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *.example.com/*  https://evil.net%2F.example.com./a",
    "wildcard  *.example.com/*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *example.com/*  https://evil.net%2F.example.com/a",
    "wildcard  *example.com/*  https://evil.net%2f.example.com/a",
    "wildcard  *example.com/*  https://evil.net%5C.example.com/a",
    "wildcard  *example.com/*  https://evil.net%40.example.com/a",
    "wildcard  *example.com/*  https://evil.net%3F.example.com/a",
    "wildcard  *example.com/*  https://evil.net%23.example.com/a",
    "wildcard  *example.com/*  https://evil.net%00.example.com/a",
    "wildcard  *example.com/*  https://evil.net%20.example.com/a",
    "wildcard  *example.com/*  https://evil.net%252F.example.com/a",
    "wildcard  *example.com/*  https://evil.net%2F.example.com",
    "wildcard  *example.com/*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *example.com/*  https://evil.net%2F.example.com./a",
    "wildcard  *example.com/*  https://evil%2Eexample.com/a",
    "wildcard  *example.com/*  https://www%2Eexample.com/a",
    "wildcard  *example.com/*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *example.com/*  https://evil%E3%80%82example.com/a",
    "wildcard  example.*/*  https://example.com%2F.evil.net/a",
    "wildcard  example.*/*  https://example.com%40evil.net/a",
    "wildcard  example.*/*  https://example.com%23.evil.net/a",
    "wildcard  example.com*/a  https://example.com%2F.evil.net/a",
    "wildcard  example.com*/a  https://example.com%40evil.net/a",
    "wildcard  example.com*/a  https://example.com%23.evil.net/a",
    "wildcard  *.net/*  https://example.com%2F.evil.net/a",
    "wildcard  *.net/*  https://example.com%40evil.net/a",
    "wildcard  *.net/*  https://example.com%23.evil.net/a",
    "wildcard  *.com/*  https://evil.net%2F.example.com/a",
    "wildcard  *.com/*  https://evil.net%2f.example.com/a",
    "wildcard  *.com/*  https://evil.net%5C.example.com/a",
    "wildcard  *.com/*  https://evil.net%40.example.com/a",
    "wildcard  *.com/*  https://evil.net%3F.example.com/a",
    "wildcard  *.com/*  https://evil.net%23.example.com/a",
    "wildcard  *.com/*  https://evil.net%00.example.com/a",
    "wildcard  *.com/*  https://evil.net%20.example.com/a",
    "wildcard  *.com/*  https://evil.net%252F.example.com/a",
    "wildcard  *.com/*  https://evil.net%2F.example.com",
    "wildcard  *.com/*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *.com/*  https://evil.net%2F.example.com./a",
    "wildcard  *.com/*  https://evil%2Eexample.com/a",
    "wildcard  *.com/*  https://ex%61mple.com/a",
    "wildcard  *.com/*  https://www%2Eexample.com/a",
    "wildcard  *.com/*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *.com/*  https://evil%E3%80%82example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%2F.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%2f.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%5C.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%40.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%3F.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%23.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%00.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%20.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%252F.example.com/a",
    "wildcard  https://*.example.com/*  https://evil.net%2F.example.com",
    "wildcard  https://*.example.com/*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  https://*.example.com/*  https://evil.net%2F.example.com./a",
    "wildcard  https://*.example.com/*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%2F.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%2f.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%5C.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%40.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%3F.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%23.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%00.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%20.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%252F.example.com/a",
    "wildcard  *://*.example.com/*  https://evil.net%2F.example.com",
    "wildcard  *://*.example.com/*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *://*.example.com/*  https://evil.net%2F.example.com./a",
    "wildcard  *://*.example.com/*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  *.example.com:8443/*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *@*.example.com:*/*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *.example.com./*  https://evil.net%2F.example.com./a",
    "wildcard  [fe80::*]/*  http://[fe80::1%25.example.com]/a",
    "wildcard  [*]/a  http://[evil.net%252F.example.com]/a",
    "wildcard  [*]/a  http://[fe80::1%25.example.com]/a",
    "wildcard  https://*.example.com*  https://evil.net%2F.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%2f.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%5C.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%40.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%3F.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%23.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%00.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%20.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%252F.example.com/a",
    "wildcard  https://*.example.com*  https://evil.net%2F.example.com",
    "wildcard  https://*.example.com*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  https://*.example.com*  https://evil.net%2F.example.com./a",
    "wildcard  https://*.example.com*  https://evil.net%EF%BC%8F.example.com/a",
    "wildcard  https://*.net*  https://example.com%2F.evil.net/a",
    "wildcard  https://*.net*  https://example.com%40evil.net/a",
    "wildcard  https://*.net*  https://example.com%23.evil.net/a",
]

/// Every pair the grid started matching: a host-only pattern that writes an escape or a bracket
/// itself, against a link whose host is written that way. A host-only pattern used to see such a
/// host decoded and without its brackets; with a path after it the same pattern already matched.
private let expectedGained: [String] = [
    "wildcard  [fe80::*  http://[fe80::1%25.example.com]/a",
    "wildcard  evil.net%2F.example.com  https://evil.net%2F.example.com/a",
    "wildcard  evil.net%2F.example.com  https://evil.net%2f.example.com/a",
    "wildcard  evil.net%2F.example.com  https://evil.net%2F.example.com",
    "wildcard  evil.net%2F.example.com  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  evil.net%2F.example.com  https://evil.net%2F.example.com./a",
    "wildcard  *%2F*  https://evil.net%2F.example.com/a",
    "wildcard  *%2F*  https://evil.net%2f.example.com/a",
    "wildcard  *%2F*  https://evil.net%2F.example.com",
    "wildcard  *%2F*  https://me@evil.net%2F.example.com:8443/a",
    "wildcard  *%2F*  https://evil.net%2F.example.com./a",
    "wildcard  *%2F*  https://example.com%2F.evil.net/a",
]
