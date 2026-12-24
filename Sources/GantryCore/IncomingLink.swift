import Foundation

/// Decides whether something handed to the app is a link it can route at all.
public enum IncomingLink {
    /// Why a link was turned away before routing.
    public enum Rejection: Error, Equatable, Sendable {
        /// The request carried no link text.
        case missing
        /// The text is not a URL.
        case notAURL(String)
        /// The URL has no scheme, or one the app does not route.
        case unsupportedScheme(String)

        /// A sentence fragment for the log: "dropped <link>: <reason>".
        public var reason: String {
            switch self {
            case .missing: return "the request carried no link"
            case .notAURL: return "it is not a valid URL"
            case .unsupportedScheme(let scheme):
                return scheme.isEmpty ? "it has no scheme" : "the \(scheme) scheme is not supported"
            }
        }
    }

    /// The schemes the app routes, lowercased.
    public static let supportedSchemes: Set<String> = ["http", "https", "file"]

    /// The URL in `text`, or why it cannot be routed.
    public static func parse(_ text: String?) -> Result<URL, Rejection> {
        guard let text, !text.isEmpty else { return .failure(.missing) }
        guard let url = URL(string: text) else { return .failure(.notAURL(text)) }
        if let rejection = rejection(for: url) { return .failure(rejection) }
        return .success(url)
    }

    /// Nil when `url` can be routed.
    public static func rejection(for url: URL) -> Rejection? {
        let scheme = url.scheme?.lowercased() ?? ""
        return supportedSchemes.contains(scheme) ? nil : .unsupportedScheme(scheme)
    }

    /// The link as it may be written to the system log: without its query, fragment or login.
    /// Those are where sign-in tokens and personal details travel, and the log outlives the
    /// link and can be read by other software on the Mac. What is left still says which page a
    /// dropped link was for. Text that is not a URL is cut short instead.
    public static func forLog(_ text: String) -> String {
        guard var parts = URLComponents(string: text), parts.scheme != nil else {
            let head = text.prefix { $0 != "?" && $0 != "#" }.prefix(80)
            return head.count < text.count ? head + "…" : text
        }
        let hadQuery = parts.percentEncodedQuery != nil
        let hadFragment = parts.percentEncodedFragment != nil
        parts.percentEncodedQuery = nil
        parts.percentEncodedFragment = nil
        parts.user = nil
        parts.password = nil
        return (parts.string ?? text) + (hadQuery ? "?…" : "") + (hadFragment ? "#…" : "")
    }
}
