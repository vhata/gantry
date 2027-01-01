import Foundation

public struct BrowserProfile: Equatable, Sendable {
    public let directory: String
    public let name: String
}

/// The profile list in a Chromium browser's Local State file. Only a denied
/// read is evidence that changing Gantry's permissions might help.
public enum BrowserProfiles: Equatable, Sendable {
    case loaded([BrowserProfile])
    case missing
    case accessDenied
    case unreadable
    case malformed

    public static func read(from url: URL) -> BrowserProfiles {
        read { try Data(contentsOf: url) }
    }

    static func read(_ load: () throws -> Data) -> BrowserProfiles {
        let data: Data
        do {
            data = try load()
        } catch {
            return failure(error as NSError)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let profile = json["profile"] as? [String: Any],
            let cache = profile["info_cache"] as? [String: Any]
        else { return .malformed }

        let profiles = cache.map { directory, info in
            let name = (info as? [String: Any])?["name"] as? String
            return BrowserProfile(directory: directory, name: name ?? directory)
        }
        return .loaded(profiles.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
    }

    private static func failure(_ error: NSError) -> BrowserProfiles {
        switch (error.domain, error.code) {
        case (NSCocoaErrorDomain, NSFileReadNoPermissionError),
            (NSPOSIXErrorDomain, Int(EACCES)), (NSPOSIXErrorDomain, Int(EPERM)):
            return .accessDenied
        case (NSCocoaErrorDomain, NSFileReadNoSuchFileError), (NSCocoaErrorDomain, NSFileNoSuchFileError),
            (NSPOSIXErrorDomain, Int(ENOENT)):
            return .missing
        default:
            // Foundation can wrap a POSIX denial in a generic file read error.
            guard let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError else { return .unreadable }
            return failure(cause)
        }
    }
}
