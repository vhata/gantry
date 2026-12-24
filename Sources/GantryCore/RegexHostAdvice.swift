import Foundation

extension Matcher {
    /// Advice for the rule editor about a pattern that works but may match more than it was
    /// written for, or nil. Unlike `problem(with:)` this never stops a rule being saved, and the
    /// pattern matches the same links whether or not there is advice.
    ///
    /// The one case: a regex that starts with a scheme and a site's name and does not close the
    /// name, so that a link to another site with that name as its user name matches too.
    public static func advice(for pattern: URLPattern) -> String? {
        guard pattern.kind == .regex else { return nil }
        let value = pattern.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let found = RegexHostPin.linkToAnotherSite(matching: value) else { return nil }
        return "This also matches \(found), a link to another site. "
            + "Put \(RegexHostPin.hostEnd) after the site's name."
    }
}

/// Finds a regex that names a site at its start and can still be matched by a link to another
/// site. A regex sees the link as text, so `^https://example\.com` also matches
/// `https://example.com@elsewhere.invalid/`, where `example.com` is only the user name.
///
/// It says nothing unless it is certain. The expression must begin with one of a few plain
/// shapes (`^`, a scheme, an optional `(www\.)?`, a host written out in letters), and then the
/// expression itself is tried against links to another site that have that host as their user
/// name. Only an expression that matches such a link is reported, so the report is never a guess
/// about what the rest of the expression does. An expression that is unsafe in another way, or
/// too involved to read here, is passed over.
enum RegexHostPin {
    /// What ends a host: an optional port, then the path, the query, the fragment or the end.
    static let hostEnd = #"(:\d+)?([/?#]|$)"#

    /// The host of the link the expression is tried against. `.invalid` is reserved and never
    /// resolves.
    static let otherSite = "elsewhere.invalid"

    /// A link to `otherSite` that `expression` matches although it starts with another site's
    /// name, or nil if there is none or the expression is not one of the shapes read here.
    static func linkToAnotherSite(matching expression: String) -> String? {
        guard let start = namedSite(atStartOf: expression) else { return nil }
        // An `@` after the name means the expression is about user names on purpose.
        guard !start.rest.contains("@") else { return nil }
        // The name as a user name, then as a user name with a password, which is what a host
        // closed with a bare `:` lets through.
        let links = ["", ":x"].map { "\(start.scheme)://\(start.host)\($0)@\(otherSite)/" }
        // Not through the shared cache, which would fill with every half-typed expression.
        let cache = RegexCache(capacity: 1)
        return links.first { RegexSearch.search(expression, in: $0, cache: cache) == .matched }
    }

    /// The scheme and host written out at the start of `expression`, and what follows them.
    /// The host needs at least one dot, so that `^https://exam` is not taken for a site.
    static func namedSite(atStartOf expression: String) -> (scheme: String, host: String, rest: Substring)? {
        var rest = Substring(expression)
        guard take("^", from: &rest) else { return nil }
        let scheme: String
        if take("https?", from: &rest) || take("https", from: &rest) {
            scheme = "https"
        } else if take("http", from: &rest) {
            scheme = "http"
        } else {
            return nil
        }
        guard take("://", from: &rest) || take(#":\/\/"#, from: &rest) else { return nil }
        _ = take(#"(www\.)?"#, from: &rest) || take(#"(?:www\.)?"#, from: &rest)

        var labels: [Substring] = []
        while true {
            let label = rest.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
            guard !label.isEmpty else { return nil }
            labels.append(label)
            rest = rest[label.endIndex...]
            // A dot between labels is `\.`, or a bare `.` that a letter or digit follows; a bare
            // `.` before anything else (`.*`, `.+`) belongs to what comes after the host.
            var next = rest
            guard take(#"\."#, from: &next) || take(".", from: &next) else { break }
            guard let first = next.first, first.isASCII, first.isLetter || first.isNumber else { break }
            rest = next
        }
        guard labels.count > 1 else { return nil }
        return (scheme, labels.joined(separator: ".").lowercased(), rest)
    }

    /// Drops `text` from the front of `rest` if it is there, whatever its case.
    private static func take(_ text: String, from rest: inout Substring) -> Bool {
        guard let found = rest.range(of: text, options: [.anchored, .caseInsensitive]) else { return false }
        rest = rest[found.upperBound...]
        return true
    }
}
