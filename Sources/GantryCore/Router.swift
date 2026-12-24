import Foundation

public enum Matcher {
    public static func matches(_ pattern: URLPattern, url: URL) -> Bool {
        let value = pattern.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return false }
        let full = url.absoluteString

        switch pattern.kind {
        case .domain:
            return domainMatches(value, url: url)
        case .contains:
            return URLText.patternSpellings(value).contains { full.range(of: $0, options: .caseInsensitive) != nil }
        case .prefix:
            return URLText.patternSpellings(value).contains { prefixMatches($0, url: url) }
        case .wildcard:
            return URLText.patternSpellings(value).contains { wildcardMatches($0, url: url) }
        case .regex:
            return RegexSearch.matches(value, in: full)
        }
    }

    public static func matches(_ rule: Rule, url: URL, sourceApp: String?) -> Bool {
        guard rule.enabled else { return false }
        let patterns = rule.patterns.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !patterns.isEmpty || !rule.sourceApps.isEmpty else { return false }
        if !rule.sourceApps.isEmpty {
            guard let sourceApp, BundleID.contains(sourceApp, in: rule.sourceApps) else { return false }
        }
        return patterns.isEmpty || patterns.contains { matches($0, url: url) }
    }

    public static func isValid(_ pattern: URLPattern) -> Bool {
        problem(with: pattern) == nil
    }

    /// Why `pattern` can never match any link, as a sentence for the rule editor, or nil if it
    /// can. A blank pattern is not a problem: the matcher skips it.
    public static func problem(with pattern: URLPattern) -> String? {
        let value = pattern.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        switch pattern.kind {
        case .regex:
            // Compiled with the option the matcher uses, and not through the shared cache, which
            // would otherwise fill with every half-typed expression.
            let compiles = (try? NSRegularExpression(pattern: value, options: [.caseInsensitive])) != nil
            return compiles ? nil : "\"\(value)\" isn't a valid regular expression."
        case .prefix:
            // Every link starts with its scheme, so the text has to start with one too, or with
            // the beginning of one ("http" covers both http and https).
            let lowered = value.lowercased()
            let startsAScheme = IncomingLink.supportedSchemes.contains { ($0 + "://").hasPrefix(lowered) }
            if !URLText(value).scheme.isEmpty || startsAScheme { return nil }
            return "\"\(value)\" can't match: \"URL starts with\" needs the scheme, "
                + "as in https://\(value)."
        case .domain:
            return domainAndPort(value).domain.isEmpty ? "\"\(value)\" doesn't name a domain." : nil
        case .contains, .wildcard:
            return nil
        }
    }

    /// The host is the domain or one of its subdomains. A port in the pattern must be the
    /// link's port, where http and https imply 80 and 443; without one the port is not looked at.
    ///
    /// A link whose host is not one a name may be compared with matches no domain
    /// (`URLText.hostNamesNoSite`). `url.host` is decoded and has its brackets removed, so
    /// "https://evil.net%2F.example.com/" would otherwise read as a subdomain of example.com
    /// and "http://[example.com]/" as example.com itself. An IPv6 address in brackets is still
    /// compared.
    static func domainMatches(_ pattern: String, url: URL) -> Bool {
        guard !URLText(url.absoluteString).hostNamesNoSite else { return false }
        guard let host = url.host.map(URLText.canonicalHost), !host.isEmpty else { return false }
        let (domain, port) = domainAndPort(pattern)
        guard !domain.isEmpty, host == domain || host.hasSuffix("." + domain) else { return false }
        guard let port else { return true }
        let implied = ["http": 80, "https": 443][url.scheme?.lowercased() ?? ""]
        return port == (url.port ?? implied)
    }

    /// Accepts "github.com", "*.github.com", or a pasted URL, and returns the bare domain.
    static func normalizedDomain(_ raw: String) -> String {
        domainAndPort(raw).domain
    }

    /// The domain a pattern names, and its port if it gives one. The pattern may be a bare
    /// domain, "*.github.com", or anything pasted from an address bar: the scheme, user, path,
    /// query and fragment are dropped, as is the trailing dot of a fully qualified name.
    static func domainAndPort(_ raw: String) -> (domain: String, port: Int?) {
        let text = URLText(raw.lowercased())
        var s = text.host
        while s.hasPrefix("*.") { s.removeFirst(2) }
        while s.hasPrefix(".") { s.removeFirst() }
        s = URLText.canonicalHost(s)
        // Links arrive with an internationalised host in its ASCII (punycode) form. Foundation
        // does that conversion when it parses a URL, so let it convert the pattern the same way.
        // Where it cannot (before macOS 14 it refuses such a URL), the text is used as typed.
        if !s.isEmpty, !s.allSatisfy(\.isASCII), let converted = URL(string: "https://" + s)?.host {
            s = URLText.canonicalHost(converted)
        }
        return (s, Int(text.port.dropFirst()))
    }

    /// The URL begins with the pattern. A pattern that stops inside the host part
    /// ("https://example.com") must also stop where the link's host does, so that it does not
    /// match "https://example.com.evil.net/" or "https://example.com@evil.net/".
    static func prefixMatches(_ pattern: String, url: URL) -> Bool {
        let parts = URLText(pattern)
        let stopsInAuthority = !parts.scheme.isEmpty && parts.rest.isEmpty
        return URLText(url.absoluteString).spellings().contains { subject in
            guard let found = subject.range(of: pattern, options: [.caseInsensitive, .anchored]) else { return false }
            guard stopsInAuthority else { return true }
            let after = subject[found.upperBound...]
            let remaining = after.prefix { !URLText.endsAuthority($0) }
            return authorityMayContinue(after: parts, with: remaining)
        }
    }

    /// Whether a link whose host part goes on with `remaining` after the pattern's text is still
    /// the site the pattern names.
    private static func authorityMayContinue(after pattern: URLText, with remaining: Substring) -> Bool {
        // An "@" further on means the pattern's text sat in the link's user name, not its host.
        if remaining.contains("@") { return false }
        if remaining.isEmpty { return true }
        // "https://localhost:" asks for any port; a port that is written out must be complete.
        if !pattern.port.isEmpty { return pattern.port == ":" && remaining.allSatisfy(URLText.isDigit) }
        // "https://", "https://docs." and "https://me@" ask for any host that starts that way.
        return pattern.host.isEmpty || pattern.host.hasSuffix(".")
    }

    /// `*` matches any run of characters. How far it may run depends on where it is written.
    ///
    /// A pattern that is only a host ("*.x.com") is matched against the link's host alone.
    /// Any other pattern is cut where its host part ends, at the first "/", "?" or "#" after any
    /// scheme, and so is the link. The part before the cut is matched against the link's host
    /// part and the part after it against the link's path, query and fragment, so a `*` written
    /// in the host cannot take in another host and the start of its path: "*.x.com/*" does not
    /// match "https://evil.net/a.x.com/".
    ///
    /// The host part is cut again at its "@", into the login and the host with its port:
    /// - a pattern that writes no login is matched against the link's host and port, and the
    ///   link's login is not looked at. A `*` in its host or scheme therefore cannot take in an
    ///   "@": "x.*/admin/*" does not match "https://x.com@evil.net/admin/a", whose host is
    ///   evil.net;
    /// - a pattern that writes one ("*@x.com/*") has what is before its "@" matched against the
    ///   link's login and what is after it against the link's host and port, so the link must
    ///   have a login and no `*` crosses from one to the other.
    ///
    /// Two shapes are let past these cuts:
    /// - a host part that is only `*` ("*/admin/*", "https://*/pull/*") names no site, so it
    ///   stands for any host, with or without a login, and may go on into the path;
    /// - a `*` that is the last character of a pattern with no path ("https://x.com*") runs to
    ///   the end of the link, through an "@" as well. Such a pattern says how a link starts, not
    ///   which site it is on: it matches "https://x.com.evil.net/" and "https://x.com@evil.net/".
    ///   The `*`s before that last one still stop at an "@".
    ///
    /// A link's host may be one that no name is to be compared with (`URLText.hostNamesNoSite`):
    /// it holds a percent-encoded character that no host name is written with
    /// ("https://evil.net%2F.x.com/a"), or brackets around something that is not an IPv6 address
    /// ("http://[a.x.com]/a"). For such a link a `*` in the pattern's host does not take in a
    /// "%", a "[" or a "]", so "*.x.com" and "*.x.com/*" match neither, and a host-only pattern
    /// is matched against the host as the link writes it, brackets included, not as `URL.host`
    /// decodes and unwraps it. A pattern that writes the escape or the brackets itself
    /// ("[*]/a") still means that host. The two shapes above are let past this as well: a host
    /// part that is only `*`, and the `*` that ends a pattern with no path.
    ///
    /// A pattern with a scheme ("https://*.x.com/*", "*://x.com/*") has the scheme matched along
    /// with the host. Without one the link's scheme is not looked at. Each spelling of the link
    /// is tried (`URLText.spellingParts`).
    static func wildcardMatches(_ pattern: String, url: URL) -> Bool {
        let parts = URLText(pattern)
        let linkText = URLText(url.absoluteString)
        // What a `*` in the pattern's host may stand for.
        let hostStar = linkText.hostNamesNoSite ? #"[^%\[\]]*"# : ".*"
        if parts.scheme.isEmpty, parts.rest.isEmpty {
            let onlyStars = pattern.allSatisfy { $0 == "*" }
            let asWritten = linkText.hostNamesNoSite && !onlyStars
            let host = asWritten ? linkText.host : url.host ?? ""
            let regex = wildcardRegex(pattern, star: asWritten ? hostStar : ".*", lastStar: ".*")
            // Brackets that hold no address are part of what the link writes, and stay.
            let tidied = asWritten ? URLText.tidiedHost(host) : URLText.canonicalHost(host)
            return [host, tidied].contains { RegexSearch.matches(regex, in: $0) }
        }

        let site = parts.host + parts.port
        let authority = parts.userInfo + site
        let anyHost = !authority.isEmpty && authority.allSatisfy { $0 == "*" }
        let whole = wildcardRegex(pattern)
        // The pattern's login, if it writes one, and its host and port. Without a login the
        // scheme goes with the host, as there is nothing between them.
        let login = parts.userInfo.isEmpty ? nil : wildcardRegex(parts.scheme + parts.userInfo)
        // A `*` that ends a pattern with no path runs on, whatever it meets.
        let host = wildcardRegex(
            login == nil ? parts.scheme + site : site, star: hostStar, lastStar: parts.rest.isEmpty ? ".*" : hostStar)
        // Nil when the pattern ends in the host part with a `*`, which then covers the rest.
        let rest = parts.rest.isEmpty && authority.hasSuffix("*") ? nil : wildcardRegex(parts.rest)
        // For such a pattern with no login: the same text over a link with its login left in,
        // where only that last `*` may cross the "@".
        let runningOn =
            rest == nil && login == nil
            ? wildcardRegex(String((parts.scheme + site).dropLast()), star: "[^@]*", anchoredAtEnd: false) : nil

        // Which of the link's scheme and nothing the pattern is lined up after. "://" after the
        // path has started ("x.com/login?next=https://*") is not a scheme, but such a pattern is
        // still tried from the link's scheme as well, as it was before the two were told apart,
        // in case it begins with a wildcard that took in the scheme ("http*/login?next=https://*").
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

    /// The regular expression for wildcard text, anchored at the start and, unless told
    /// otherwise, at the end: `*` is any run of characters (or what `star` allows) and everything
    /// else stands for itself. `lastStar`, if given, is what a `*` that is the text's last
    /// character allows.
    private static func wildcardRegex(
        _ text: String, star: String = ".*", lastStar: String? = nil, anchoredAtEnd: Bool = true
    ) -> String {
        var pieces = text.components(separatedBy: "*").map(NSRegularExpression.escapedPattern(for:))
        var tail = ""
        if let lastStar, pieces.count > 1, pieces.last == "" {
            pieces.removeLast()
            tail = lastStar
        }
        return "^" + pieces.joined(separator: star) + tail + (anchoredAtEnd ? "$" : "")
    }
}

public struct Resolution: Equatable, Sendable {
    /// What to do: always `.prompt` or `.open`, never `.fallback`.
    public var action: Action
    /// The rule that decided it, if any.
    public var rule: Rule?
}

public enum Router {
    /// First enabled matching rule wins; otherwise the default action. A rule whose action is
    /// `.fallback` hands the link to the default action. `forcePrompt` (modifier key held)
    /// overrides everything.
    public static func resolve(url: URL, sourceApp: String?, forcePrompt: Bool = false, config: Config) -> Resolution {
        if forcePrompt { return Resolution(action: .prompt, rule: nil) }
        return resolution(matched: firstMatchingRule(url: url, sourceApp: sourceApp, config: config), config: config)
    }

    /// The rule that decides `url`, or nil when none matches. This is the only walk through the
    /// rules, and `Router.plan` makes it once for a link: a regex rule that runs out of time costs
    /// its whole budget on every walk.
    static func firstMatchingRule(url: URL, sourceApp: String?, config: Config) -> Rule? {
        config.rules.first { Matcher.matches($0, url: url, sourceApp: sourceApp) }
    }

    /// What `resolve` answers when the picker is not forced and `matched` is the rule from
    /// `firstMatchingRule`.
    static func resolution(matched: Rule?, config: Config) -> Resolution {
        // A default action of `.fallback` would point at itself; treat it as asking.
        let fallback = config.defaultAction == .fallback ? .prompt : config.defaultAction
        guard let matched else { return Resolution(action: fallback, rule: nil) }
        return Resolution(action: matched.action == .fallback ? fallback : matched.action, rule: matched)
    }
}
