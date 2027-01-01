import Foundation
import Testing

@testable import GantryCore

struct BrowserProfilesTests {
    @Test func readsLocalStateAndSortsByDisplayName() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(BrowserProfiles.read(from: url) == .missing)
        let json = """
            {"profile":{"info_cache":{
                "Default":{"name":"Work"},
                "Profile 1":{"name":"home"},
                "Profile 2":{},
                "Profile 3":{"name":42},
                "Profile 4":null
            }}}
            """
        try Data(json.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(
            BrowserProfiles.read(from: url)
                == .loaded([
                    BrowserProfile(directory: "Profile 1", name: "home"),
                    BrowserProfile(directory: "Profile 2", name: "Profile 2"),
                    BrowserProfile(directory: "Profile 3", name: "Profile 3"),
                    BrowserProfile(directory: "Profile 4", name: "Profile 4"),
                    BrowserProfile(directory: "Default", name: "Work"),
                ]))
    }

    @Test func emptyCacheIsReadable() {
        #expect(BrowserProfiles.read { Data(#"{"profile":{"info_cache":{}}}"#.utf8) } == .loaded([]))
    }

    @Test(arguments: ["{", "{}", #"{"profile":{}}"#, #"{"profile":{"info_cache":[]}}"#])
    func rejectsMalformedOrUnsupportedState(_ json: String) {
        #expect(BrowserProfiles.read { Data(json.utf8) } == .malformed)
    }

    @Test func detectsDeniedReads() {
        #expect(BrowserProfiles.read { throw CocoaError(.fileReadNoPermission) } == .accessDenied)
        for code in [EACCES, EPERM] {
            let cause = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
            #expect(BrowserProfiles.read { throw cause } == .accessDenied)
            let wrapped = CocoaError(.fileReadUnknown, userInfo: [NSUnderlyingErrorKey: cause])
            #expect(BrowserProfiles.read { throw wrapped } == .accessDenied)
        }
    }

    @Test func distinguishesMissingFilesFromOtherReadErrors() {
        #expect(BrowserProfiles.read { throw CocoaError(.fileNoSuchFile) } == .missing)
        #expect(BrowserProfiles.read { throw POSIXError(.ENOENT) } == .missing)
        #expect(BrowserProfiles.read { throw CocoaError(.fileReadUnknown) } == .unreadable)
        #expect(BrowserProfiles.read { throw POSIXError(.EIO) } == .unreadable)
    }
}
