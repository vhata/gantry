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
    static func domainMatches(_ pattern: String, url: URL) -> Bool {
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

    /// `*` matches any run of characters.
    /// - Pattern that starts with a scheme ("https://*.x.com/*"): matched against the whole URL.
    /// - Pattern with a slash ("x.com/admin/*"): matched against the URL minus its scheme.
    /// - Otherwise ("*.x.com"): matched against the host only.
    ///
    /// The first two are tried against each spelling of the URL (`URLText.spellings`).
    static func wildcardMatches(_ pattern: String, url: URL) -> Bool {
        let link = URLText(url.absoluteString)
        var subjects: [String] = []
        if !pattern.contains("/") {
            let host = url.host ?? ""
            subjects = [host, URLText.canonicalHost(host)]
        } else {
            // "://" after the path has started ("x.com/login?next=https://*") is not a scheme.
            // Such a pattern is still tried against the whole URL, as it was before the two were
            // told apart, in case it begins with a wildcard that took in the scheme.
            if pattern.contains("://") { subjects += link.spellings() }
            if URLText(pattern).scheme.isEmpty { subjects += link.spellings(withScheme: false) }
        }
        let body = pattern.components(separatedBy: "*")
            .map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: ".*")
        return subjects.contains { RegexSearch.matches("^" + body + "$", in: $0) }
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
        // A default action of `.fallback` would point at itself; treat it as asking.
        let fallback = config.defaultAction == .fallback ? .prompt : config.defaultAction
        if let rule = config.rules.first(where: { Matcher.matches($0, url: url, sourceApp: sourceApp) }) {
            return Resolution(action: rule.action == .fallback ? fallback : rule.action, rule: rule)
        }
        return Resolution(action: fallback, rule: nil)
    }
}
