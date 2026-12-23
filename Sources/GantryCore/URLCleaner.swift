import Foundation

/// Removes well-known tracking query parameters from http(s) URLs.
public enum URLCleaner {
    static let prefixes = ["utm_"]
    static let names: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "yclid",
        "twclid", "ttclid", "igshid", "li_fat_id", "mc_cid", "mc_eid", "mkt_tok",
        "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsctatracking",
        "oly_anon_id", "oly_enc_id", "vero_id", "s_cid", "_openstat",
    ]

    static func isTracking(_ name: String) -> Bool {
        let n = name.lowercased()
        return names.contains(n) || prefixes.contains { n.hasPrefix($0) }
    }

    public static func clean(_ url: URL) -> URL {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            var comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let items = comps.percentEncodedQueryItems
        else { return url }
        let kept = items.filter { !isTracking($0.name) }
        guard kept.count != items.count else { return url }
        comps.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return comps.url ?? url
    }
}
