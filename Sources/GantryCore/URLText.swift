import Foundation

/// The text of a URL, or of a pattern written like one, cut into the pieces patterns care about.
/// Nothing is decoded or re-encoded, so the pieces always join back into the original text.
struct URLText: Equatable {
    /// The scheme with its "://", or empty when the text has none.
    var scheme = ""
    /// The user and password with their "@", or empty.
    var userInfo = ""
    var host = ""
    /// The port with its ":", or empty. A bare ":" counts, so a pattern can end there.
    var port = ""
    /// The path, query and fragment: everything from the first "/", "?" or "#" after the host.
    var rest = ""

    init(_ text: String) {
        var remainder = Substring(text)
        // "://" is a scheme separator only before the path starts. In
        // "example.com/login?next=https://a" it belongs to the query.
        if let separator = remainder.range(of: "://"),
            !remainder[..<separator.lowerBound].contains(where: Self.endsAuthority)
        {
            scheme = String(remainder[..<separator.upperBound])
            remainder = remainder[separator.upperBound...]
        }
        var authority = remainder
        if let end = remainder.firstIndex(where: Self.endsAuthority) {
            authority = remainder[..<end]
            rest = String(remainder[end...])
        }
        if let at = authority.lastIndex(of: "@") {
            userInfo = String(authority[...at])
            authority = authority[authority.index(after: at)...]
        }
        // A colon is a port separator when digits (or nothing) follow it and the host before it
        // is a name or a bracketed IPv6 address, not the middle of a bare "::1".
        if let colon = authority.lastIndex(of: ":"),
            authority[authority.index(after: colon)...].allSatisfy(Self.isDigit),
            authority[..<colon].hasSuffix("]") || !authority[..<colon].contains(":")
        {
            port = String(authority[colon...])
            authority = authority[..<colon]
        }
        host = String(authority)
    }

    static func endsAuthority(_ character: Character) -> Bool {
        character == "/" || character == "?" || character == "#"
    }

    static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    /// Whether the host holds a percent-encoded character that no host name is written with
    /// ("evil.net%2F.example.com"). Foundation's `URL.host` decodes it ("evil.net/.example.com"),
    /// so such a host must not be read as a name or as a subdomain of one.
    ///
    /// Two uses of "%" are a host's own and do not count:
    /// - the letters, marks and digits of an internationalised name written as percent-encoded
    ///   UTF-8 ("b%C3%BCcher.de"), which is how RFC 3986 spells one. An escape for an ASCII
    ///   character, for any other character, or one that is not UTF-8 does count;
    /// - the zone of an IPv6 address ("[fe80::1%25en0]"): inside brackets, an address of hex
    ///   digits, colons and dots, then "%" and a zone of letters, digits, "-" and "_". A zone
    ///   has no dot, so it cannot spell a domain.
    var hostHoldsEscape: Bool {
        guard let percent = host.firstIndex(of: "%") else { return false }
        if host.hasPrefix("["), host.hasSuffix("]") {
            let address = host[host.index(after: host.startIndex)..<percent]
            let zone = host[host.index(after: percent)...].dropLast()
            let isAddress =
                address.contains(":") && address.allSatisfy { $0.isASCII && ($0.isHexDigit || $0 == ":" || $0 == ".") }
            let isZone =
                !zone.isEmpty
                && zone.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
            if isAddress && isZone { return false }
        }
        // Each run of escapes must be the UTF-8 of letters, marks and digits beyond ASCII.
        let text = Array(host.utf8)
        var run: [UInt8] = []
        var index = 0
        while index <= text.count {
            if index < text.count, text[index] == UInt8(ascii: "%") {
                guard index + 2 < text.count,
                    let byte = UInt8(String(decoding: text[(index + 1)...(index + 2)], as: UTF8.self), radix: 16),
                    byte >= 0x80
                else { return true }
                run.append(byte)
                index += 3
                continue
            }
            if !run.isEmpty {
                guard let decoded = String(bytes: run, encoding: .utf8),
                    decoded.unicodeScalars.allSatisfy(CharacterSet.alphanumerics.contains)
                else { return true }
                run = []
            }
            index += 1
        }
        return false
    }

    /// The host as rules compare it: lowercased, without the trailing dot of a fully qualified
    /// name and without the brackets of an IPv6 address.
    static func canonicalHost(_ host: String) -> String {
        var s = Substring(host.lowercased())
        while s.hasSuffix(".") { s.removeLast() }
        if s.hasPrefix("["), s.hasSuffix("]") { s = s.dropFirst().dropLast() }
        return String(s)
    }

    /// One way of writing an address, cut where its host part ends.
    struct Spelling: Equatable {
        var scheme: String
        /// The user and password with their "@", or empty.
        var login: String
        /// The host and port.
        var site: String
        var rest: String

        /// The user, host and port: everything between the scheme and the first "/", "?" or "#".
        var authority: String { login + site }
    }

    /// Other ways of writing the same address, for patterns that are compared with the URL's
    /// text: as written first, then without the user and the host's trailing dot, then without
    /// the port as well, each also with the "/" that an empty path stands for.
    ///
    /// A pattern is tried against every one, so these only ever add matches.
    func spellingParts() -> [Spelling] {
        var bareHost = Substring(host)
        while bareHost.hasSuffix(".") { bareHost.removeLast() }
        let paths = rest.hasPrefix("/") ? [rest] : [rest, "/" + rest]

        var result = [Spelling(scheme: scheme, login: userInfo, site: host + port, rest: rest)]
        for path in paths {
            for site in [bareHost + port, String(bareHost)] {
                let candidate = Spelling(scheme: scheme, login: "", site: site, rest: path)
                if !result.contains(candidate) { result.append(candidate) }
            }
        }
        return result
    }

    /// `spellingParts` as text, with or without the scheme.
    func spellings(withScheme: Bool = true) -> [String] {
        spellingParts().map { (withScheme ? $0.scheme : "") + $0.authority + $0.rest }
    }

    /// A pattern as typed and, if it holds characters a URL cannot (a space, an accented
    /// letter), also as a URL would carry them, percent-encoded. Characters a URL can hold are
    /// left alone, so "%2F" and "/" stay different.
    static func patternSpellings(_ pattern: String) -> [String] {
        let encoded = pattern.addingPercentEncoding(withAllowedCharacters: urlCharacters) ?? pattern
        return encoded == pattern ? [pattern] : [pattern, encoded]
    }

    /// Printable ASCII apart from the space.
    private static let urlCharacters = CharacterSet(charactersIn: "\u{21}"..."\u{7E}")
}
