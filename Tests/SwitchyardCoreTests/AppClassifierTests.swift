import Testing

@testable import SwitchyardCore

// Scheme lists as declared by the apps named, December 2026.
@Test func browsersDeclareTheFileScheme() {
    #expect(AppClassifier.looksLikeBrowser(declaredSchemes: ["file", "http", "https", "prefs", "x-safari-https"]))
    #expect(AppClassifier.looksLikeBrowser(declaredSchemes: ["file", "google-chrome", "http", "https"]))
    #expect(AppClassifier.looksLikeBrowser(declaredSchemes: ["FILE", "HTTP", "HTTPS"]))
}

@Test func otherLinkHandlersAreNotBrowsers() {
    // iTerm2
    #expect(!AppClassifier.looksLikeBrowser(declaredSchemes: ["ftp", "gopher", "http", "https", "iterm2", "mailto"]))
    // Hammerspoon
    #expect(!AppClassifier.looksLikeBrowser(declaredSchemes: ["hammerspoon", "http", "https", "mailto"]))
    // A link router such as Switchyard itself
    #expect(!AppClassifier.looksLikeBrowser(declaredSchemes: ["http", "https"]))
    #expect(!AppClassifier.looksLikeBrowser(declaredSchemes: ["file"]))
    #expect(!AppClassifier.looksLikeBrowser(declaredSchemes: []))
}
