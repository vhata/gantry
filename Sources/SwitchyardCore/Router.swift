import Foundation

public enum Matcher {
    public static func matches(_ pattern: URLPattern, url: URL) -> Bool {
        let value = pattern.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return false }
        let full = url.absoluteString

        switch pattern.kind {
        case .domain:
            guard let host = url.host?.lowercased() else { return false }
            let domain = normalizedDomain(value)
            return !domain.isEmpty && (host == domain || host.hasSuffix("." + domain))
        case .contains:
            return full.range(of: value, options: .caseInsensitive) != nil
        case .prefix:
            return full.range(of: value, options: [.caseInsensitive, .anchored]) != nil
        case .wildcard:
            return wildcardMatches(value, url: url)
        case .regex:
            guard let re = try? NSRegularExpression(pattern: value, options: [.caseInsensitive]) else { return false }
            return re.firstMatch(in: full, range: NSRange(full.startIndex..., in: full)) != nil
        }
    }

    public static func matches(_ rule: Rule, url: URL, sourceApp: String?) -> Bool {
        guard rule.enabled else { return false }
        let patterns = rule.patterns.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !patterns.isEmpty || !rule.sourceApps.isEmpty else { return false }
        if !rule.sourceApps.isEmpty {
            guard let sourceApp, rule.sourceApps.contains(sourceApp) else { return false }
        }
        return patterns.isEmpty || patterns.contains { matches($0, url: url) }
    }

    public static func isValid(_ pattern: URLPattern) -> Bool {
        guard pattern.kind == .regex else { return true }
        return (try? NSRegularExpression(pattern: pattern.value)) != nil
    }

    /// Accepts "github.com", "*.github.com", or a pasted URL, and returns the bare domain.
    static func normalizedDomain(_ raw: String) -> String {
        var s = raw.lowercased()
        if let r = s.range(of: "://") { s = String(s[r.upperBound...]) }
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        while s.hasPrefix("*.") { s.removeFirst(2) }
        while s.hasPrefix(".") { s.removeFirst() }
        return s
    }

    /// `*` matches any run of characters.
    /// - Pattern with a scheme ("https://*.x.com/*"): matched against the whole URL.
    /// - Pattern with a slash ("x.com/admin/*"): matched against the URL minus its scheme.
    /// - Otherwise ("*.x.com"): matched against the host only.
    static func wildcardMatches(_ pattern: String, url: URL) -> Bool {
        let full = url.absoluteString
        let subject: String
        if pattern.contains("://") {
            subject = full
        } else if pattern.contains("/") {
            subject = full.range(of: "://").map { String(full[$0.upperBound...]) } ?? full
        } else {
            subject = url.host ?? ""
        }
        let body = pattern.components(separatedBy: "*")
            .map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: ".*")
        guard let re = try? NSRegularExpression(pattern: "^" + body + "$", options: [.caseInsensitive]) else {
            return false
        }
        return re.firstMatch(in: subject, range: NSRange(subject.startIndex..., in: subject)) != nil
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
