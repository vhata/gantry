import Foundation
import Testing

@testable import GantryCore

/// Nil where Foundation makes no URL of the text. What it accepts between brackets differs
/// between macOS versions, and a link it refuses never reaches the matcher.
private func u(_ s: String) -> URL? { URL(string: s) }
private func domain(_ value: String, _ url: String) -> Bool {
    u(url).map { Matcher.matches(URLPattern(kind: .domain, value: value), url: $0) } ?? false
}
private func wildcard(_ value: String, _ url: String) -> Bool {
    u(url).map { Matcher.matches(URLPattern(kind: .wildcard, value: value), url: $0) } ?? false
}
private func handoff(_ url: String) -> Handoff? { u(url).flatMap(HandoffRewriter.handoff(for:)) }

/// Hosts in brackets that are not IPv6 addresses.
private let bracketedNames = [
    "[example.com]", "[a.example.com]", "[EXAMPLE.com]", "[example.com.]", "[example.com:8080]", "[127.0.0.1]",
    "[cafe::bad.example.com]", "[::1.example.com]", "[v1.fe80::a+en1]", "[]", "[1::2::3]", "[12345::1]", "[::g]",
    "[:]", "[1:2]", "[::1.2.3]", "[::1.2.3.4.5]", "[::256.0.0.1]", "[1.2.3.4::]", "[b%C3%BCcher.de]",
    "[example.com%25en0]", "[::1%25en0.example.com]",
]

/// IPv6 addresses in brackets, with and without a zone.
private let bracketedAddresses = [
    "[::1]", "[::]", "[1::]", "[fe80::1]", "[FE80::A]", "[2001:db8::1]", "[1:2:3:4:5:6:7:8]", "[1:2:3:4:5:6:7::]",
    "[::2:3:4:5:6:7:8]", "[::ffff:192.0.2.1]", "[1:2:3:4:5:6:192.0.2.1]", "[fe80::1%25en0]", "[fe80::1%en0]",
    "[FE80::1%25utun3]", "[fe80::1%25bridge-0_1]",
]

// MARK: What Foundation hands us

@Test func foundationTakesWhateverIsInBracketsAsTheHost() throws {
    // Seen on macOS 27.3.1. `URL.host` has no brackets; the text of the link keeps them.
    let link = try #require(u("http://[example.com]/"))
    #expect(link.host == "example.com")
    #expect(link.absoluteString == "http://[example.com]/")
    #expect(URLText(link.absoluteString).host == "[example.com]")
    #expect(u("http://[a.example.com]:8080/a")?.host == "a.example.com")
    #expect(u("http://[a.example.com]:8080/a")?.port == 8080)
    #expect(u("https://[discord.com]/channels/1/2")?.host == "discord.com")
    // An address is unwrapped the same way, so the host alone does not tell the two apart.
    #expect(u("http://[::1]:8080/a")?.host == "::1")
    #expect(u("http://[fe80::1%25en0]/")?.host == "fe80::1%en0")
    // Whatever Foundation accepts, the text has the brackets and the rule is read from it.
    for host in bracketedNames {
        guard let link = u("http://me@\(host):8443/a") else { continue }
        let text = URLText(link.absoluteString)
        #expect(text.host.hasPrefix("[") && text.host.hasSuffix("]"), "\(host)")
        #expect(text.hostMisusesBrackets, "\(host)")
        #expect(text.hostNamesNoSite, "\(host)")
    }
    for host in bracketedAddresses {
        guard let link = u("http://me@\(host):8443/a") else { continue }
        #expect(!URLText(link.absoluteString).hostNamesNoSite, "\(host)")
    }
}

// MARK: The rule

@Test func onlyAnIPv6AddressBelongsInBrackets() {
    for host in bracketedNames {
        #expect(URLText("http://\(host)/a").hostMisusesBrackets, "\(host)")
        #expect(URLText("http://me@\(host):8080/a").hostMisusesBrackets, "\(host)")
        #expect(URLText("http://\(host)").hostNamesNoSite, "\(host)")
    }
    for host in bracketedAddresses {
        #expect(!URLText("http://\(host)/a").hostMisusesBrackets, "\(host)")
        #expect(!URLText("http://me@\(host):8080/a").hostMisusesBrackets, "\(host)")
        #expect(!URLText("http://\(host)").hostNamesNoSite, "\(host)")
    }
    // A bracket anywhere else. Foundation makes no URL of these on macOS 27.
    for host in [
        "[example.com", "example.com]", "[", "]", "[[example.com]]", "[example.com][evil.net]",
        "[example.com]evil.net", "evil.net[example.com]", "[::1].example.com", "[::1].", "[example.com].", "[[::1]]",
        "[::1", "::1]",
    ] {
        #expect(URLText("http://\(host)/a").hostMisusesBrackets, "\(host)")
    }
    // No brackets, nothing misused.
    for host in ["example.com", "EXAMPLE.com.", "localhost", "127.0.0.1", "xn--bcher-kva.de", "", "::1"] {
        #expect(!URLText("http://\(host)/a").hostMisusesBrackets, "\(host)")
    }
    // Brackets anywhere but the host are not the host's.
    #expect(!URLText("https://[::1]@evil.net/a").hostMisusesBrackets)
    #expect(!URLText("https://[example.com]@evil.net/a").hostMisusesBrackets)
    #expect(!URLText("https://evil.net/[example.com]/a?[b]#[c]").hostMisusesBrackets)
}

@Test func anIPv6AddressIsGroupsOfHexDigitsWithAnOptionalIPv4Tail() {
    for address in [
        "::", "::1", "1::", "fe80::1", "FE80::A", "2001:db8::1", "1:2:3:4:5:6:7:8", "1:2:3:4:5:6:7::",
        "::2:3:4:5:6:7:8", "1:2:3::6:7:8", "::ffff:192.0.2.1", "::192.0.2.1", "1:2:3:4:5:6:192.0.2.1",
        "64:ff9b::255.255.255.255",
    ] {
        #expect(URLText.isIPv6Address(Substring(address)), "\(address)")
    }
    for address in [
        "", ":", ":::", "1", "1:2", "1:2:3:4:5:6:7", "1:2:3:4:5:6:7:8:9", "::1:2:3:4:5:6:7:8", "1::2::3", "1:::2",
        ":1::", "::1:", "12345::1", "::g", "::-1", "::1.2.3", "::1.2.3.4.5", "::256.1.1.1", "::1.2.3.1234",
        "::1.2..4", "1.2.3.4", "1.2.3.4::", "::1.2.3.4:5", "1:2:3:4:5:6:7:1.2.3.4", "cafe::bad.example.com",
        "::1.example.com", "example.com", "a.example.com", "v1.fe80::a+en1", "::1 ", "fe80::1%en0",
    ] {
        #expect(!URLText.isIPv6Address(Substring(address)), "\(address)")
    }
}

// MARK: Domain

@Test func domainDoesNotMatchANameInBrackets() {
    #expect(!domain("example.com", "http://[example.com]/"))
    #expect(!domain("example.com", "http://[a.example.com]/"))
    #expect(!domain("*.example.com", "http://[a.example.com]/"))
    #expect(!domain("example.com", "http://[example.com]"))
    #expect(!domain("example.com", "https://me@[EXAMPLE.com]/a?b#c"))
    // With a port, outside the brackets and inside them.
    #expect(!domain("example.com", "http://[example.com]:8080/"))
    #expect(!domain("example.com:8080", "http://[example.com]:8080/"))
    #expect(!domain("example.com:80", "http://[example.com]/"))
    #expect(!domain("example.com", "http://[example.com:8080]/"))
    #expect(!domain("example.com:8080", "http://[example.com:8080]/"))
    // With a trailing dot, inside the brackets and outside them.
    #expect(!domain("example.com", "http://[example.com.]/"))
    #expect(!domain("example.com", "http://[example.com]./"))
    // A pattern typed with the brackets names the site without them, and matches no such link.
    #expect(!domain("[example.com]", "http://[example.com]/"))
    #expect(domain("[example.com]", "http://example.com/"))
    // Other things that are not IPv6 addresses.
    #expect(!domain("127.0.0.1", "http://[127.0.0.1]/"))
    #expect(!domain("example.com", "http://[cafe::bad.example.com]/"))
    #expect(!domain("bad.example.com", "http://[cafe::bad.example.com]/"))
    #expect(!domain("example.com", "http://[::1.example.com]/"))
    #expect(!domain("en1", "http://[v1.fe80::a+en1]/"))
    #expect(!domain("de", "http://[b%C3%BCcher.de]/"))
    #expect(!domain("1::2::3", "http://[1::2::3]/"))
    // The sites themselves.
    #expect(domain("example.com", "http://example.com/"))
    #expect(domain("example.com", "http://a.example.com:8080/"))
    #expect(domain("127.0.0.1", "http://127.0.0.1/"))
}

@Test func domainStillMatchesAnIPv6Address() {
    #expect(domain("[::1]", "http://[::1]/a"))
    #expect(domain("::1", "http://[::1]/a"))
    #expect(domain("[::1]", "http://[::1]:8080/a"))
    #expect(domain("[::1]:8080", "http://[::1]:8080/a"))
    #expect(!domain("[::1]:8080", "http://[::1]:9090/a"))
    #expect(domain("[::1]:80", "http://[::1]/a"))
    #expect(domain("[::1]", "http://me@[::1]:8080/a"))
    #expect(domain("[fe80::1%en0]", "http://[fe80::1%25en0]/"))
    #expect(domain("[fe80::1%en0]:8080", "http://[fe80::1%25en0]:8080/a"))
    #expect(!domain("[fe80::1%en1]", "http://[fe80::1%25en0]/"))
    #expect(domain("[2001:db8::1]", "https://[2001:DB8::1]/"))
    #expect(domain("[::ffff:192.0.2.1]", "http://[::ffff:192.0.2.1]:8080/"))
    #expect(domain("[1:2:3:4:5:6:7:8]", "http://[1:2:3:4:5:6:7:8]/"))
    #expect(!domain("[::2]", "http://[::1]/a"))
}

// MARK: Wildcard

@Test func wildcardForANameDoesNotMatchANameInBrackets() {
    // Only a host.
    #expect(!wildcard("*.example.com", "http://[a.example.com]/"))
    #expect(!wildcard("*.EXAMPLE.com", "http://[a.example.com]:8080/a"))
    #expect(!wildcard("*.example.com", "http://[a.example.com.]/"))
    #expect(!wildcard("*.example.com", "http://[a.example.com]./"))
    #expect(!wildcard("example.com", "http://[example.com]/"))
    #expect(!wildcard("example.com", "http://[EXAMPLE.com]/"))
    #expect(!wildcard("example.*", "http://[example.com]/"))
    #expect(!wildcard("example.com*", "http://[example.com]/"))
    #expect(!wildcard("*example.com", "http://[example.com]/"))
    #expect(!wildcard("*.example.*", "http://[a.example.com]/"))
    #expect(!wildcard("*.example.com*", "http://[a.example.com]/"))
    #expect(!wildcard("*example*", "http://[example.com]/"))
    #expect(!wildcard("*.com", "http://[example.com]/"))
    #expect(!wildcard("*.example.com", "http://[cafe::bad.example.com]/"))
    #expect(!wildcard("*.example.com", "http://[::1.example.com]/"))
    #expect(!wildcard("127.*", "http://[127.0.0.1]/"))
    // A host and a path.
    #expect(!wildcard("*.example.com/*", "http://[a.example.com]/a"))
    #expect(!wildcard("*.example.com/*", "http://[a.example.com]"))
    #expect(!wildcard("*.example.com/*", "http://me@[a.example.com]:8080/a"))
    #expect(!wildcard("*.example.com:8080/*", "http://[a.example.com]:8080/a"))
    #expect(!wildcard("*.example.com:8080/*", "http://[a.example.com:8080]/a"))
    #expect(!wildcard("example.com/*", "http://[example.com]/a"))
    #expect(!wildcard("example.*/*", "http://[example.com]/a"))
    #expect(!wildcard("http://*.example.com/*", "http://[a.example.com]/a"))
    #expect(!wildcard("*://*.example.com/*", "http://[a.example.com]/a"))
    #expect(!wildcard("*@*.example.com/*", "http://me@[a.example.com]/a"))
    // A `*` of the host takes in no bracket, wherever it stands.
    #expect(!wildcard("*.example.com*/a", "http://[a.example.com]/a"))
    #expect(!wildcard("*example*/a", "http://[a.example.com]/a"))
    #expect(!wildcard("*.com*/a", "http://[a.example.com]/a"))
    #expect(!wildcard("*a.example.com*/a", "http://[a.example.com]/a"))
    #expect(!wildcard("http://*.example.com*", "http://[a.example.com]/a"))
    // The sites themselves.
    #expect(wildcard("*.example.com", "http://a.example.com/"))
    #expect(wildcard("*.example.com/*", "http://a.example.com/a"))
    #expect(wildcard("example.*", "http://example.com/"))
}

@Test func wildcardShapesThatNameNoSiteStillTakeANameInBrackets() {
    let link = "http://[a.example.com]/admin/x"
    // A host part that is only `*`.
    #expect(wildcard("*", link))
    #expect(wildcard("**", link))
    #expect(wildcard("*/admin/*", link))
    #expect(wildcard("http://*/admin/*", link))
    #expect(wildcard("*://*", link))
    // A `*` that ends a pattern with no path says how the link starts.
    #expect(wildcard("http://[a.example*", link))
    #expect(wildcard("http://[*", link))
    #expect(wildcard("[a.example.*", link))
    #expect(wildcard("http://*", link))
    // A pattern that writes the brackets itself means that host.
    #expect(wildcard("[a.example.com]", link))
    #expect(wildcard("[A.Example.com]", link))
    #expect(wildcard("[*.example.com]", link))
    #expect(wildcard("[*]", link))
    #expect(wildcard("[a.example.com]/*", link))
    #expect(wildcard("[*.example.com]/admin/*", link))
    #expect(wildcard("[*]/admin/*", link))
    #expect(wildcard("[*]:8080/a", "http://[a.example.com]:8080/a"))
    // Text matching does not look at the host at all.
    #expect(Matcher.matches(URLPattern(kind: .prefix, value: "http://[a.example.com]/"), url: URL(string: link)!))
    #expect(Matcher.matches(URLPattern(kind: .contains, value: "example.com"), url: URL(string: link)!))
    #expect(Matcher.matches(URLPattern(kind: .regex, value: #"^http://\[a\.example\.com\]/"#), url: URL(string: link)!))
}

@Test func wildcardStillMatchesAnIPv6Address() {
    // Only a host: compared with the address without its brackets, as before.
    #expect(wildcard("::1", "http://[::1]:8080/a"))
    #expect(wildcard("fe80::*", "http://[fe80::1]/a"))
    #expect(wildcard("fe80::*", "http://[fe80::1%25en0]/a"))
    #expect(wildcard("*en0", "http://[fe80::1%25en0]/a"))
    #expect(wildcard("*::1", "http://[::1]/a"))
    #expect(wildcard("2001:db8:*", "http://[2001:db8::1]/a"))
    #expect(wildcard("*.2.1", "http://[::ffff:192.0.2.1]/a"))
    #expect(!wildcard("[::1]", "http://[::1]/a"))
    // A host and a path: compared with the link's text, brackets and all.
    #expect(wildcard("[fe80::*]/*", "http://[fe80::1%25en0]/a"))
    #expect(wildcard("[fe80::*]/*", "http://[fe80::1]/a"))
    #expect(wildcard("[*]:8080/a", "http://[fe80::1%25en0]:8080/a"))
    #expect(wildcard("[*]:8080/a", "http://[::1]:8080/a"))
    #expect(wildcard("[*]:8080/a", "http://me@[::1]:8080/a"))
    #expect(wildcard("[*]/a", "http://[::1]:8080/a"))
    #expect(wildcard("[::1]:*/a", "http://[::1]:8080/a"))
    #expect(wildcard("[::*/a", "http://[::1]:8080/a"))
    #expect(wildcard("*::1]/a", "http://[::1]/a"))
    #expect(wildcard("*:8080/a", "http://[::1]:8080/a"))
    #expect(wildcard("http://[fe80::*", "http://[fe80::1%25en0]/a"))
    #expect(wildcard("http://[*]/*", "http://[2001:db8::1]/a"))
    #expect(!wildcard("[::1*/a", "http://[::2]:8080/a"))
}

// MARK: Handoff

@Test func handoffIgnoresANameInBrackets() {
    let channel = "/channels/123456789012345678/234567890123456789"
    #expect(handoff("https://discord.com" + channel)?.app == .discord)
    #expect(handoff("https://[discord.com]/channels/1/2") == nil)
    for host in [
        "[discord.com]", "[www.discord.com]", "[DISCORD.com]", "[discordapp.com]", "[ptb.discord.com]",
        "[canary.discord.com]",
    ] {
        #expect(handoff("https://\(host)\(channel)") == nil, "\(host)")
    }
    let track = "/track/4uLU6hMCjMI75M1A2tKUQC"
    #expect(handoff("https://open.spotify.com" + track)?.app == .spotify)
    #expect(handoff("https://[open.spotify.com]" + track) == nil)
    let album = "/us/album/abbey-road/1441164426?i=1441164589"
    #expect(handoff("https://music.apple.com" + album)?.app == .appleMusic)
    #expect(handoff("https://[music.apple.com]" + album) == nil)
    let app = "/us/app/xcode/id497799835?mt=12"
    #expect(handoff("https://apps.apple.com" + app)?.app == .appStore)
    #expect(handoff("https://[apps.apple.com]" + app) == nil)
    #expect(handoff("https://wa.me/15551234567")?.app == .whatsApp)
    #expect(handoff("https://[wa.me]/15551234567") == nil)
    #expect(handoff("https://api.whatsapp.com/send?phone=15551234567")?.app == .whatsApp)
    #expect(handoff("https://[api.whatsapp.com]/send?phone=15551234567") == nil)
    #expect(handoff("https://[www.wa.me]/15551234567") == nil)
}

// MARK: What changed, pair by pair

/// Domain and Wildcard matching as they were while a link's host was taken out of its brackets
/// whatever stood in them: copies of `Matcher.domainMatches` and `Matcher.wildcardMatches` from
/// when only a percent-encoded character in the host (`URLText.hostHoldsEscape`) was looked for.
private func matchedWithTheBracketsDropped(_ pattern: URLPattern, _ url: URL) -> Bool {
    func regex(_ text: String, star: String = ".*", lastStar: String? = nil, anchoredAtEnd: Bool = true) -> String {
        var pieces = text.components(separatedBy: "*").map(NSRegularExpression.escapedPattern(for:))
        var tail = ""
        if let lastStar, pieces.count > 1, pieces.last == "" {
            pieces.removeLast()
            tail = lastStar
        }
        return "^" + pieces.joined(separator: star) + tail + (anchoredAtEnd ? "$" : "")
    }
    func domainMatches(_ value: String) -> Bool {
        guard !URLText(url.absoluteString).hostHoldsEscape else { return false }
        guard let host = url.host.map({ URLText.canonicalHost($0) }), !host.isEmpty else { return false }
        let (domain, port) = Matcher.domainAndPort(value)
        guard !domain.isEmpty, host == domain || host.hasSuffix("." + domain) else { return false }
        guard let port else { return true }
        let implied = ["http": 80, "https": 443][url.scheme?.lowercased() ?? ""]
        return port == (url.port ?? implied)
    }
    func wildcardMatches(_ pattern: String) -> Bool {
        let parts = URLText(pattern)
        let linkText = URLText(url.absoluteString)
        let hostStar = linkText.hostHoldsEscape ? "[^%]*" : ".*"
        if parts.scheme.isEmpty, parts.rest.isEmpty {
            let onlyStars = pattern.allSatisfy { $0 == "*" }
            let escaped = linkText.hostHoldsEscape && !onlyStars
            let host = escaped ? linkText.host : url.host ?? ""
            let whole = regex(pattern, star: escaped ? hostStar : ".*", lastStar: ".*")
            return [host, URLText.canonicalHost(host)].contains { RegexSearch.matches(whole, in: $0) }
        }
        let site = parts.host + parts.port
        let authority = parts.userInfo + site
        let anyHost = !authority.isEmpty && authority.allSatisfy { $0 == "*" }
        let whole = regex(pattern)
        let login = parts.userInfo.isEmpty ? nil : regex(parts.scheme + parts.userInfo)
        let host = regex(
            login == nil ? parts.scheme + site : site, star: hostStar, lastStar: parts.rest.isEmpty ? ".*" : hostStar)
        let rest = parts.rest.isEmpty && authority.hasSuffix("*") ? nil : regex(parts.rest)
        let runningOn =
            rest == nil && login == nil
            ? regex(String((parts.scheme + site).dropLast()), star: "[^@]*", anchoredAtEnd: false) : nil
        let fromScheme = pattern.contains("://")
        let fromHost = parts.scheme.isEmpty
        return linkText.spellingParts().contains { link in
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

private let bracketGridLinks = [
    // Something in brackets that is not an IPv6 address.
    "http://[example.com]/a", "http://[a.example.com]/a", "http://[example.com]", "http://[example.com]:8080/a",
    "http://[example.com:8080]/a", "http://[example.com.]/a", "http://[EXAMPLE.com]/a",
    "http://me@[a.example.com]:8443/a", "http://[127.0.0.1]/a", "http://[cafe::bad.example.com]/a",
    "http://[::1.example.com]/a", "http://[v1.fe80::a+en1]/a", "http://[]/a", "http://[1::2::3]/a",
    "http://[b%C3%BCcher.de]/a",
    // The same with a percent-encoded character as well, which already matched no name.
    "http://[evil.net%252F.example.com]/a", "http://[fe80::1%25.example.com]/a",
    // IPv6 addresses.
    "http://[::1]/a", "http://[::1]:8080/a", "http://me@[::1]:8080/a", "http://[fe80::1]/a", "http://[FE80::1]/a",
    "http://[fe80::1%25en0]/a", "http://[fe80::1%25en0]:8080/a", "http://[::ffff:192.0.2.1]/a",
    "http://[2001:db8::1]:8080/a", "https://[1:2:3:4:5:6:7:8]",
    // Hosts with no brackets, and brackets that are not in the host.
    "http://example.com/a", "http://a.example.com/a", "http://WWW.EXAMPLE.COM./a", "http://example.com",
    "http://me@a.example.com:8443/a", "http://example.com:8080/a", "http://example.com.evil.net/a",
    "http://evil.net/a", "https://[::1]@evil.net/a", "https://[example.com]@evil.net/a", "http://127.0.0.1:8080/a",
    "https://evil.net%2F.example.com/a", "https://xn--bcher-kva.de/a", "file:///Users/me/a.html",
]

private let bracketGridPatterns: [URLPattern] =
    [
        "example.com", "*.example.com", "a.example.com", "[example.com]", "example.com:80", "example.com:8080",
        "example.com:8443", "http://example.com/a", "com", "de", "bad.example.com", "evil.net", "en1", "127.0.0.1",
        "0.1", "2.1", "[::1]", "::1", "[::1]:8080", "[fe80::1]", "fe80::1", "[fe80::1%en0]", "[fe80::1%25en0]",
        "[::ffff:192.0.2.1]", "[2001:db8::1]", "1::2::3", "[1:2:3:4:5:6:7:8]",
    ].map { URLPattern(kind: .domain, value: $0) }
    + [
        // Only a host.
        "example.com", "*.example.com", "*example.com", "*.example.*", "example.*", "example.com*", "*example*",
        "*.example.com*", "*.com", "*.de", "*", "**", "*:*", "127.*", "*.0.1", "*.2.1", "cafe::*", "v1.*", "fe80::*",
        "*en0", "::1", "*::1", "[::1]", "[fe80::*", "[*]", "[*", "*]", "[example.com]", "[*.example.com]",
        "[example.*",
        // A host and a path.
        "*.example.com/*", "*example.com/*", "example.com/*", "example.*/*", "example.com*/a", "*.com/*",
        "http://*.example.com/*", "*://*.example.com/*", "*.example.com:8443/*", "*@*.example.com:*/*",
        "*.example.com*/a", "*example*/a", "*.0.1/*", "*:8080/a", "[fe80::*]/*", "[*]:8080/a", "[*]/a", "[::*/a",
        "[::1]:*/a", "*::1]/a", "[example.com]/*", "[*.example.com]/*", "[*example.com]/*", "*.com]/*", "*]/a",
        "[*/a",
        // The host part is only `*`.
        "*/a", "*/*", "http://*/a", "*://*",
        // The pattern ends in its host part with a `*`.
        "http://example.com*", "http://*.example.com*", "http://example.*", "http://*.com*", "http://[fe80::*",
        "http://[*", "http://[example.*", "http://*",
    ].map { URLPattern(kind: .wildcard, value: $0) }

private func label(_ pattern: URLPattern, _ link: String) -> String {
    "\(pattern.kind == .domain ? "domain" : "wildcard")  \(pattern.value)  \(link)"
}

@Test func answersChangeOnlyForLinksWithSomethingButAnAddressInBrackets() {
    // A link Foundation makes no URL of never arrives; on macOS 27 it makes one of each of these.
    let links = bracketGridLinks.filter { u($0) != nil }
    var lost: [String] = []
    var gained: [String] = []
    var same = 0
    for pattern in bracketGridPatterns {
        for link in links {
            guard let url = u(link) else { continue }
            let before = matchedWithTheBracketsDropped(pattern, url)
            let now = Matcher.matches(pattern, url: url)
            if before == now {
                same += 1
            } else if before {
                lost.append(label(pattern, link))
            } else {
                gained.append(label(pattern, link))
            }
        }
    }
    func arrives(_ pair: String) -> Bool { links.contains(pair.components(separatedBy: "  ")[2]) }
    #expect(lost == expectedLost.filter(arrives), "\(lost.joined(separator: "\n"))")
    #expect(gained == expectedGained.filter(arrives), "\(gained.joined(separator: "\n"))")
    // Every link whose answer changed has brackets around something that is not an IPv6 address.
    for pair in lost + gained {
        let link = pair.components(separatedBy: "  ")[2]
        #expect(URLText(link).hostMisusesBrackets, "\(pair)")
    }
    // No pattern gained a link unless it writes a bracket itself.
    #expect(gained.allSatisfy { $0.components(separatedBy: "  ")[1].contains(where: { "[]".contains($0) }) })
    #expect(same == bracketGridPatterns.count * links.count - lost.count - gained.count)
    if links.count == bracketGridLinks.count {
        #expect(lost.count == expectedLost.count)
        #expect(gained.count == expectedGained.count)
        #expect(same > 3000)
    }
}

/// Every pair the grid stopped matching. In each the link's host is in brackets and is not an
/// IPv6 address. A Domain pattern lost the link because it had been compared with the host
/// without its brackets. A Wildcard pattern lost it because a host-only pattern had been compared
/// with the host without its brackets and is now compared with the host as the link writes it, or
/// because a `*` of its host had to take in a "[" or a "]" ("*.example.com*/a", "*]/a", "[*/a").
private let expectedLost: [String] = [
    "domain  example.com  http://[example.com]/a",
    "domain  example.com  http://[a.example.com]/a",
    "domain  example.com  http://[example.com]",
    "domain  example.com  http://[example.com]:8080/a",
    "domain  example.com  http://[example.com.]/a",
    "domain  example.com  http://[EXAMPLE.com]/a",
    "domain  example.com  http://me@[a.example.com]:8443/a",
    "domain  example.com  http://[cafe::bad.example.com]/a",
    "domain  example.com  http://[::1.example.com]/a",
    "domain  *.example.com  http://[example.com]/a",
    "domain  *.example.com  http://[a.example.com]/a",
    "domain  *.example.com  http://[example.com]",
    "domain  *.example.com  http://[example.com]:8080/a",
    "domain  *.example.com  http://[example.com.]/a",
    "domain  *.example.com  http://[EXAMPLE.com]/a",
    "domain  *.example.com  http://me@[a.example.com]:8443/a",
    "domain  *.example.com  http://[cafe::bad.example.com]/a",
    "domain  *.example.com  http://[::1.example.com]/a",
    "domain  a.example.com  http://[a.example.com]/a",
    "domain  a.example.com  http://me@[a.example.com]:8443/a",
    "domain  [example.com]  http://[example.com]/a",
    "domain  [example.com]  http://[a.example.com]/a",
    "domain  [example.com]  http://[example.com]",
    "domain  [example.com]  http://[example.com]:8080/a",
    "domain  [example.com]  http://[example.com.]/a",
    "domain  [example.com]  http://[EXAMPLE.com]/a",
    "domain  [example.com]  http://me@[a.example.com]:8443/a",
    "domain  [example.com]  http://[cafe::bad.example.com]/a",
    "domain  [example.com]  http://[::1.example.com]/a",
    "domain  example.com:80  http://[example.com]/a",
    "domain  example.com:80  http://[a.example.com]/a",
    "domain  example.com:80  http://[example.com]",
    "domain  example.com:80  http://[example.com.]/a",
    "domain  example.com:80  http://[EXAMPLE.com]/a",
    "domain  example.com:80  http://[cafe::bad.example.com]/a",
    "domain  example.com:80  http://[::1.example.com]/a",
    "domain  example.com:8080  http://[example.com]:8080/a",
    "domain  example.com:8443  http://me@[a.example.com]:8443/a",
    "domain  http://example.com/a  http://[example.com]/a",
    "domain  http://example.com/a  http://[a.example.com]/a",
    "domain  http://example.com/a  http://[example.com]",
    "domain  http://example.com/a  http://[example.com]:8080/a",
    "domain  http://example.com/a  http://[example.com.]/a",
    "domain  http://example.com/a  http://[EXAMPLE.com]/a",
    "domain  http://example.com/a  http://me@[a.example.com]:8443/a",
    "domain  http://example.com/a  http://[cafe::bad.example.com]/a",
    "domain  http://example.com/a  http://[::1.example.com]/a",
    "domain  com  http://[example.com]/a",
    "domain  com  http://[a.example.com]/a",
    "domain  com  http://[example.com]",
    "domain  com  http://[example.com]:8080/a",
    "domain  com  http://[example.com.]/a",
    "domain  com  http://[EXAMPLE.com]/a",
    "domain  com  http://me@[a.example.com]:8443/a",
    "domain  com  http://[cafe::bad.example.com]/a",
    "domain  com  http://[::1.example.com]/a",
    "domain  127.0.0.1  http://[127.0.0.1]/a",
    "domain  0.1  http://[127.0.0.1]/a",
    "domain  1::2::3  http://[1::2::3]/a",
    "wildcard  example.com  http://[example.com]/a",
    "wildcard  example.com  http://[example.com]",
    "wildcard  example.com  http://[example.com]:8080/a",
    "wildcard  example.com  http://[example.com.]/a",
    "wildcard  example.com  http://[EXAMPLE.com]/a",
    "wildcard  *.example.com  http://[a.example.com]/a",
    "wildcard  *.example.com  http://me@[a.example.com]:8443/a",
    "wildcard  *.example.com  http://[cafe::bad.example.com]/a",
    "wildcard  *.example.com  http://[::1.example.com]/a",
    "wildcard  *example.com  http://[example.com]/a",
    "wildcard  *example.com  http://[a.example.com]/a",
    "wildcard  *example.com  http://[example.com]",
    "wildcard  *example.com  http://[example.com]:8080/a",
    "wildcard  *example.com  http://[example.com.]/a",
    "wildcard  *example.com  http://[EXAMPLE.com]/a",
    "wildcard  *example.com  http://me@[a.example.com]:8443/a",
    "wildcard  *example.com  http://[cafe::bad.example.com]/a",
    "wildcard  *example.com  http://[::1.example.com]/a",
    "wildcard  *.example.*  http://[a.example.com]/a",
    "wildcard  *.example.*  http://me@[a.example.com]:8443/a",
    "wildcard  *.example.*  http://[cafe::bad.example.com]/a",
    "wildcard  *.example.*  http://[::1.example.com]/a",
    "wildcard  example.*  http://[example.com]/a",
    "wildcard  example.*  http://[example.com]",
    "wildcard  example.*  http://[example.com]:8080/a",
    "wildcard  example.*  http://[example.com:8080]/a",
    "wildcard  example.*  http://[example.com.]/a",
    "wildcard  example.*  http://[EXAMPLE.com]/a",
    "wildcard  example.com*  http://[example.com]/a",
    "wildcard  example.com*  http://[example.com]",
    "wildcard  example.com*  http://[example.com]:8080/a",
    "wildcard  example.com*  http://[example.com:8080]/a",
    "wildcard  example.com*  http://[example.com.]/a",
    "wildcard  example.com*  http://[EXAMPLE.com]/a",
    "wildcard  *example*  http://[example.com]/a",
    "wildcard  *example*  http://[a.example.com]/a",
    "wildcard  *example*  http://[example.com]",
    "wildcard  *example*  http://[example.com]:8080/a",
    "wildcard  *example*  http://[example.com:8080]/a",
    "wildcard  *example*  http://[example.com.]/a",
    "wildcard  *example*  http://[EXAMPLE.com]/a",
    "wildcard  *example*  http://me@[a.example.com]:8443/a",
    "wildcard  *example*  http://[cafe::bad.example.com]/a",
    "wildcard  *example*  http://[::1.example.com]/a",
    "wildcard  *.example.com*  http://[a.example.com]/a",
    "wildcard  *.example.com*  http://me@[a.example.com]:8443/a",
    "wildcard  *.example.com*  http://[cafe::bad.example.com]/a",
    "wildcard  *.example.com*  http://[::1.example.com]/a",
    "wildcard  *.com  http://[example.com]/a",
    "wildcard  *.com  http://[a.example.com]/a",
    "wildcard  *.com  http://[example.com]",
    "wildcard  *.com  http://[example.com]:8080/a",
    "wildcard  *.com  http://[example.com.]/a",
    "wildcard  *.com  http://[EXAMPLE.com]/a",
    "wildcard  *.com  http://me@[a.example.com]:8443/a",
    "wildcard  *.com  http://[cafe::bad.example.com]/a",
    "wildcard  *.com  http://[::1.example.com]/a",
    "wildcard  *:*  http://[example.com:8080]/a",
    "wildcard  *:*  http://[cafe::bad.example.com]/a",
    "wildcard  *:*  http://[::1.example.com]/a",
    "wildcard  *:*  http://[v1.fe80::a+en1]/a",
    "wildcard  *:*  http://[1::2::3]/a",
    "wildcard  *:*  http://[fe80::1%25.example.com]/a",
    "wildcard  127.*  http://[127.0.0.1]/a",
    "wildcard  *.0.1  http://[127.0.0.1]/a",
    "wildcard  cafe::*  http://[cafe::bad.example.com]/a",
    "wildcard  v1.*  http://[v1.fe80::a+en1]/a",
    "wildcard  fe80::*  http://[fe80::1%25.example.com]/a",
    "wildcard  *.example.com*/a  http://[a.example.com]/a",
    "wildcard  *.example.com*/a  http://me@[a.example.com]:8443/a",
    "wildcard  *.example.com*/a  http://[cafe::bad.example.com]/a",
    "wildcard  *.example.com*/a  http://[::1.example.com]/a",
    "wildcard  *example*/a  http://[example.com]/a",
    "wildcard  *example*/a  http://[a.example.com]/a",
    "wildcard  *example*/a  http://[example.com]:8080/a",
    "wildcard  *example*/a  http://[example.com:8080]/a",
    "wildcard  *example*/a  http://[example.com.]/a",
    "wildcard  *example*/a  http://[EXAMPLE.com]/a",
    "wildcard  *example*/a  http://me@[a.example.com]:8443/a",
    "wildcard  *example*/a  http://[cafe::bad.example.com]/a",
    "wildcard  *example*/a  http://[::1.example.com]/a",
    "wildcard  *:8080/a  http://[example.com]:8080/a",
    "wildcard  [::*/a  http://[::1.example.com]/a",
    "wildcard  *.com]/*  http://[example.com]/a",
    "wildcard  *.com]/*  http://[a.example.com]/a",
    "wildcard  *.com]/*  http://[example.com]",
    "wildcard  *.com]/*  http://[example.com]:8080/a",
    "wildcard  *.com]/*  http://[EXAMPLE.com]/a",
    "wildcard  *.com]/*  http://me@[a.example.com]:8443/a",
    "wildcard  *.com]/*  http://[cafe::bad.example.com]/a",
    "wildcard  *.com]/*  http://[::1.example.com]/a",
    "wildcard  *]/a  http://[example.com]/a",
    "wildcard  *]/a  http://[a.example.com]/a",
    "wildcard  *]/a  http://[example.com]:8080/a",
    "wildcard  *]/a  http://[example.com:8080]/a",
    "wildcard  *]/a  http://[example.com.]/a",
    "wildcard  *]/a  http://[EXAMPLE.com]/a",
    "wildcard  *]/a  http://me@[a.example.com]:8443/a",
    "wildcard  *]/a  http://[127.0.0.1]/a",
    "wildcard  *]/a  http://[cafe::bad.example.com]/a",
    "wildcard  *]/a  http://[::1.example.com]/a",
    "wildcard  *]/a  http://[v1.fe80::a+en1]/a",
    "wildcard  *]/a  http://[]/a",
    "wildcard  *]/a  http://[1::2::3]/a",
    "wildcard  [*/a  http://[example.com]/a",
    "wildcard  [*/a  http://[a.example.com]/a",
    "wildcard  [*/a  http://[example.com]:8080/a",
    "wildcard  [*/a  http://[example.com:8080]/a",
    "wildcard  [*/a  http://[example.com.]/a",
    "wildcard  [*/a  http://[EXAMPLE.com]/a",
    "wildcard  [*/a  http://me@[a.example.com]:8443/a",
    "wildcard  [*/a  http://[127.0.0.1]/a",
    "wildcard  [*/a  http://[cafe::bad.example.com]/a",
    "wildcard  [*/a  http://[::1.example.com]/a",
    "wildcard  [*/a  http://[v1.fe80::a+en1]/a",
    "wildcard  [*/a  http://[]/a",
    "wildcard  [*/a  http://[1::2::3]/a",
    "wildcard  http://*.example.com*  http://[a.example.com]/a",
    "wildcard  http://*.example.com*  http://me@[a.example.com]:8443/a",
    "wildcard  http://*.example.com*  http://[cafe::bad.example.com]/a",
    "wildcard  http://*.example.com*  http://[::1.example.com]/a",
    "wildcard  http://*.com*  http://[example.com]/a",
    "wildcard  http://*.com*  http://[a.example.com]/a",
    "wildcard  http://*.com*  http://[example.com]",
    "wildcard  http://*.com*  http://[example.com]:8080/a",
    "wildcard  http://*.com*  http://[example.com:8080]/a",
    "wildcard  http://*.com*  http://[example.com.]/a",
    "wildcard  http://*.com*  http://[EXAMPLE.com]/a",
    "wildcard  http://*.com*  http://me@[a.example.com]:8443/a",
    "wildcard  http://*.com*  http://[cafe::bad.example.com]/a",
    "wildcard  http://*.com*  http://[::1.example.com]/a",
]

/// Every pair the grid started matching: a host-only pattern that writes a bracket itself,
/// against a link whose host is written that way. A host-only pattern used to see such a host
/// without its brackets; with a path after it ("[*]/a") the same pattern already matched.
private let expectedGained: [String] = [
    "wildcard  [*]  http://[example.com]/a",
    "wildcard  [*]  http://[a.example.com]/a",
    "wildcard  [*]  http://[example.com]",
    "wildcard  [*]  http://[example.com]:8080/a",
    "wildcard  [*]  http://[example.com:8080]/a",
    "wildcard  [*]  http://[example.com.]/a",
    "wildcard  [*]  http://[EXAMPLE.com]/a",
    "wildcard  [*]  http://me@[a.example.com]:8443/a",
    "wildcard  [*]  http://[127.0.0.1]/a",
    "wildcard  [*]  http://[cafe::bad.example.com]/a",
    "wildcard  [*]  http://[::1.example.com]/a",
    "wildcard  [*]  http://[v1.fe80::a+en1]/a",
    "wildcard  [*]  http://[]/a",
    "wildcard  [*]  http://[1::2::3]/a",
    "wildcard  [*  http://[example.com]/a",
    "wildcard  [*  http://[a.example.com]/a",
    "wildcard  [*  http://[example.com]",
    "wildcard  [*  http://[example.com]:8080/a",
    "wildcard  [*  http://[example.com:8080]/a",
    "wildcard  [*  http://[example.com.]/a",
    "wildcard  [*  http://[EXAMPLE.com]/a",
    "wildcard  [*  http://me@[a.example.com]:8443/a",
    "wildcard  [*  http://[127.0.0.1]/a",
    "wildcard  [*  http://[cafe::bad.example.com]/a",
    "wildcard  [*  http://[::1.example.com]/a",
    "wildcard  [*  http://[v1.fe80::a+en1]/a",
    "wildcard  [*  http://[]/a",
    "wildcard  [*  http://[1::2::3]/a",
    "wildcard  [example.com]  http://[example.com]/a",
    "wildcard  [example.com]  http://[example.com]",
    "wildcard  [example.com]  http://[example.com]:8080/a",
    "wildcard  [example.com]  http://[EXAMPLE.com]/a",
    "wildcard  [*.example.com]  http://[a.example.com]/a",
    "wildcard  [*.example.com]  http://me@[a.example.com]:8443/a",
    "wildcard  [*.example.com]  http://[cafe::bad.example.com]/a",
    "wildcard  [*.example.com]  http://[::1.example.com]/a",
    "wildcard  [example.*  http://[example.com]/a",
    "wildcard  [example.*  http://[example.com]",
    "wildcard  [example.*  http://[example.com]:8080/a",
    "wildcard  [example.*  http://[example.com:8080]/a",
    "wildcard  [example.*  http://[example.com.]/a",
    "wildcard  [example.*  http://[EXAMPLE.com]/a",
]
