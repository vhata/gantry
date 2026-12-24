import Foundation
import Testing

@testable import GantryCore

@Test func webAndFileLinksAreAccepted() {
    for text in ["http://example.com/", "https://example.com/a?b=c#d", "HTTPS://EXAMPLE.COM", "file:///tmp/a.html"] {
        #expect(IncomingLink.parse(text) == .success(URL(string: text)!))
    }
}

@Test func aRequestWithoutALinkIsRejected() {
    #expect(IncomingLink.parse(nil) == .failure(.missing))
    #expect(IncomingLink.parse("") == .failure(.missing))
}

@Test func textThatIsNotAURLIsRejectedAndKept() {
    // An unclosed IPv6 bracket is refused by URL(string:) even where it repairs spaces and
    // other stray characters by percent-encoding them.
    let text = "http://[::1"
    #expect(IncomingLink.parse(text) == .failure(.notAURL(text)))
}

@Test func otherSchemesAreRejectedByName() {
    #expect(IncomingLink.parse("mailto:someone@example.com") == .failure(.unsupportedScheme("mailto")))
    #expect(IncomingLink.parse("FTP://example.com/file") == .failure(.unsupportedScheme("ftp")))
    #expect(IncomingLink.rejection(for: URL(string: "discord://channels/1")!) == .unsupportedScheme("discord"))
}

@Test func aLinkWithoutASchemeIsRejected() {
    #expect(IncomingLink.parse("example.com/page") == .failure(.unsupportedScheme("")))
}

@Test func everyRejectionGivesAReason() {
    #expect(IncomingLink.Rejection.missing.reason == "the request carried no link")
    #expect(IncomingLink.Rejection.notAURL("x").reason == "it is not a valid URL")
    #expect(IncomingLink.Rejection.unsupportedScheme("mailto").reason == "the mailto scheme is not supported")
    #expect(IncomingLink.Rejection.unsupportedScheme("").reason == "it has no scheme")
}

@Test func aLoggedLinkKeepsItsPageAndLosesItsSecrets() {
    #expect(IncomingLink.forLog("https://example.com/reset") == "https://example.com/reset")
    #expect(IncomingLink.forLog("https://example.com/reset?token=abc123") == "https://example.com/reset?…")
    #expect(IncomingLink.forLog("https://example.com/app#access_token=abc123") == "https://example.com/app#…")
    #expect(IncomingLink.forLog("https://example.com/a%20b?x=1#y") == "https://example.com/a%20b?…#…")
    #expect(IncomingLink.forLog("https://me:hunter2@example.com:8443/x") == "https://example.com:8443/x")
    #expect(IncomingLink.forLog("mailto:a@example.com?subject=hello") == "mailto:a@example.com?…")
}

@Test func loggedTextThatIsNotALinkIsCutShort() {
    #expect(IncomingLink.forLog("a request from com.example.app") == "a request from com.example.app")
    #expect(IncomingLink.forLog("not a link?secret=1") == "not a link…")
    let long = String(repeating: "x", count: 200)
    #expect(IncomingLink.forLog(long) == String(repeating: "x", count: 80) + "…")
}
