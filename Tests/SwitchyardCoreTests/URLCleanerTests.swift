import Foundation
import Testing

@testable import SwitchyardCore

private func u(_ s: String) -> URL { URL(string: s)! }

@Test func cleanerStripsOnlyTracking() {
    #expect(
        URLCleaner.clean(u("https://e.com/p?utm_source=x&id=5&fbclid=abc#frag")).absoluteString
            == "https://e.com/p?id=5#frag")
    #expect(URLCleaner.clean(u("https://e.com/p?UTM_Medium=x")).absoluteString == "https://e.com/p")
    let untouched = u("https://e.com/p?q=a%20b&redirect=https%3A%2F%2Fx.com%2F%3Futm_source%3D1")
    #expect(URLCleaner.clean(untouched) == untouched)
    #expect(URLCleaner.clean(u("https://e.com/p?q=a%2Bb&gclid=1")).absoluteString == "https://e.com/p?q=a%2Bb")
    let file = u("file:///tmp/a.html?utm_source=x")
    #expect(URLCleaner.clean(file) == file)
}
