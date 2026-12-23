import Foundation

/// Decides whether an app registered for web links is an actual browser.
public enum AppClassifier {
    /// Terminals, automation tools and other link routers also register for http and https, and
    /// declare HTML document support, so neither separates them from browsers. What browsers do
    /// and those tools do not is offer to open local files: they declare the `file` URL scheme.
    public static func looksLikeBrowser(declaredSchemes: Set<String>) -> Bool {
        let schemes = Set(declaredSchemes.map { $0.lowercased() })
        return schemes.isSuperset(of: ["http", "https", "file"])
    }
}
