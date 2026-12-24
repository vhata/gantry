import AppKit
import GantryCore

/// One choice in the picker / target menus: an app, or a profile within a Chromium browser.
struct BrowserOption: Identifiable, Hashable {
    let target: Target
    let name: String
    let appURL: URL

    var id: String { target.key }
    var icon: NSImage { NSWorkspace.shared.icon(forFile: appURL.path) }
}

enum BrowserCatalog {
    static let ownBundleID = Bundle.main.bundleIdentifier ?? "net.vhata.gantry"

    /// Where Chromium-family browsers keep their profiles, relative to ~/Library/Application Support.
    private static let chromiumDataDirs: [String: String] = [
        "com.google.Chrome": "Google/Chrome",
        "com.google.Chrome.beta": "Google/Chrome Beta",
        "com.google.Chrome.dev": "Google/Chrome Dev",
        "com.google.Chrome.canary": "Google/Chrome Canary",
        "org.chromium.Chromium": "Chromium",
        "com.brave.Browser": "BraveSoftware/Brave-Browser",
        "com.microsoft.edgemac": "Microsoft Edge",
        "com.vivaldi.Vivaldi": "Vivaldi",
    ]

    static func supportsProfiles(_ bundleID: String) -> Bool { chromiumDataDirs[bundleID] != nil }

    static func appName(at url: URL) -> String {
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    static func appURL(bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    /// URL schemes an app declares in its Info.plist.
    static func declaredSchemes(at url: URL) -> Set<String> {
        let types = (Bundle(url: url)?.infoDictionary?["CFBundleURLTypes"] as? [[String: Any]]) ?? []
        return Set(types.flatMap { ($0["CFBundleURLSchemes"] as? [String]) ?? [] })
    }

    /// Apps registered for http and https that look like real browsers, plus any app in `extra`
    /// (bundle IDs the user added by hand). Never includes ourselves.
    static func installedBrowsers(alsoInclude extra: Set<String> = []) -> [(bundleID: String, url: URL)] {
        let ws = NSWorkspace.shared
        let httpIDs = Set(
            ws.urlsForApplications(toOpen: URL(string: "http://example.com")!)
                .compactMap { Bundle(url: $0)?.bundleIdentifier })
        var seen: Set<String> = [ownBundleID]
        var result: [(String, URL)] = []
        for url in ws.urlsForApplications(toOpen: URL(string: "https://example.com")!) {
            guard let id = Bundle(url: url)?.bundleIdentifier, httpIDs.contains(id), !seen.contains(id),
                extra.contains(id) || AppClassifier.looksLikeBrowser(declaredSchemes: declaredSchemes(at: url))
            else { continue }
            seen.insert(id)
            // Prefer the copy LaunchServices would actually launch for this bundle ID.
            result.append((id, appURL(bundleID: id) ?? url))
        }
        for id in extra where !seen.contains(id) {
            guard let url = appURL(bundleID: id) else { continue }
            seen.insert(id)
            result.append((id, url))
        }
        return result.sorted {
            appName(at: $0.1).localizedCaseInsensitiveCompare(appName(at: $1.1)) == .orderedAscending
        }
    }

    /// (directory name, display name) for each profile of a Chromium-family browser.
    static func chromiumProfiles(bundleID: String) -> [(dir: String, name: String)] {
        guard let rel = chromiumDataDirs[bundleID] else { return [] }
        let localState = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(rel).appendingPathComponent("Local State")
        guard let data = try? Data(contentsOf: localState),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let profile = json["profile"] as? [String: Any],
            let cache = profile["info_cache"] as? [String: Any]
        else { return [] }
        return cache.map { dir, info in
            (dir, ((info as? [String: Any])?["name"] as? String) ?? dir)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func options(alsoInclude extra: Set<String> = []) -> [BrowserOption] {
        var result: [BrowserOption] = []
        for (id, url) in installedBrowsers(alsoInclude: extra) {
            let name = appName(at: url)
            result.append(BrowserOption(target: Target(bundleID: id), name: name, appURL: url))
            let profiles = chromiumProfiles(bundleID: id)
            if profiles.count > 1 {
                for p in profiles {
                    result.append(
                        BrowserOption(
                            target: Target(bundleID: id, profile: p.dir),
                            name: "\(name) — \(p.name)", appURL: url))
                }
            }
        }
        return result
    }
}

enum Launcher {
    /// Asks the target app to open the link. Returns false if the app can't be found, in which
    /// case nothing was started and `completion` is never called (the caller should fall back
    /// to the picker).
    ///
    /// Finding the app is not the same as opening the link: the launch itself can still fail
    /// (a damaged or blocked app, a volume that went away). `completion` runs on the main thread
    /// once the system reports the outcome, with the error if there was one.
    static func open(_ url: URL, target: Target, completion: @escaping (Error?) -> Void) -> Bool {
        guard target.bundleID != BrowserCatalog.ownBundleID,
            let appURL = BrowserCatalog.appURL(bundleID: target.bundleID)
        else { return false }
        let config = NSWorkspace.OpenConfiguration()
        let finished: (NSRunningApplication?, Error?) -> Void = { _, error in
            DispatchQueue.main.async { completion(error) }
        }

        if let profile = target.profile, BrowserCatalog.supportsProfiles(target.bundleID) {
            // Same as `open -na Chrome --args --profile-directory=… URL`: the short-lived second
            // instance hands the URL to the running browser, which opens it in that profile.
            config.arguments = ["--profile-directory=\(profile)", url.absoluteString]
            config.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: finished)
        } else {
            NSWorkspace.shared.open(
                [url], withApplicationAt: appURL, configuration: config, completionHandler: finished)
        }
        return true
    }
}

enum AppChooser {
    /// Lets the user pick any .app; returns its bundle ID.
    static func chooseApp() -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return Bundle(url: url)?.bundleIdentifier
    }
}

extension ModifierKey {
    var isHeld: Bool {
        let flags = NSEvent.modifierFlags
        switch self {
        case .none: return false
        case .function: return flags.contains(.function)
        case .shift: return flags.contains(.shift)
        case .option: return flags.contains(.option)
        case .control: return flags.contains(.control)
        case .command: return flags.contains(.command)
        }
    }
}
