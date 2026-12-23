import AppKit
import SwitchyardCore

final class AppState: ObservableObject {
    @Published var config: Config {
        didSet { if config != oldValue { save() } }
    }
    @Published private(set) var options: [BrowserOption] = []
    @Published private(set) var isDefaultBrowser = false
    let isFirstRun: Bool

    static let configURL: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Switchyard/config.json")

    init() {
        let url = Self.configURL
        if let data = try? Data(contentsOf: url) {
            isFirstRun = false
            if let loaded = try? JSONDecoder().decode(Config.self, from: data) {
                config = loaded
            } else {
                // Keep the unreadable file around rather than silently overwriting it.
                let backup = url.deletingLastPathComponent().appendingPathComponent("config.unreadable.json")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.moveItem(at: url, to: backup)
                NSLog("Switchyard: config.json could not be read; moved to \(backup.path)")
                config = Config()
            }
        } else {
            isFirstRun = true
            var fresh = Config()
            // Start out sending everything to whatever the default browser was before us.
            if let current = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!),
                let id = Bundle(url: current)?.bundleIdentifier, id != BrowserCatalog.ownBundleID
            {
                fresh.defaultAction = .open(Target(bundleID: id))
            }
            config = fresh
            save()
        }
        refresh()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(
                at: Self.configURL.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try encoder.encode(config).write(to: Self.configURL, options: .atomic)
        } catch {
            NSLog("Switchyard: could not save config: \(error.localizedDescription)")
        }
    }

    /// Re-scan installed browsers/profiles and the system default-browser setting.
    func refresh() {
        // Apps the user switched on by hand are listed even if they don't look like browsers.
        let added = Set(
            config.pickerOverrides.filter(\.value).keys
                .map { String($0.split(separator: "#", maxSplits: 1)[0]) })
        options = BrowserCatalog.options(alsoInclude: added)
        let current = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)
        isDefaultBrowser = current.flatMap { Bundle(url: $0)?.bundleIdentifier } == BrowserCatalog.ownBundleID
    }

    func makeDefaultBrowser() {
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "http") {
            [weak self] error in
            if let error { NSLog("Switchyard: set default failed: \(error.localizedDescription)") }
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    /// Lists an app that wasn't detected as a browser, and shows it in the picker.
    func addToPicker(bundleID: String) {
        config.pickerOverrides[bundleID] = true
        refresh()
    }

    func isShownInPicker(_ target: Target) -> Bool {
        config.pickerOverrides[target.key] ?? (target.profile == nil)
    }

    var pickerOptions: [BrowserOption] { options.filter { isShownInPicker($0.target) } }

    func name(for target: Target) -> String {
        if let option = options.first(where: { $0.target == target }) { return option.name }
        guard let url = BrowserCatalog.appURL(bundleID: target.bundleID) else {
            return "Missing app (\(target.bundleID))"
        }
        let app = BrowserCatalog.appName(at: url)
        return target.profile.map { "\(app) — \($0)" } ?? app
    }

    func name(for action: Action) -> String {
        switch action {
        case .prompt: return "Ask me each time"
        case .open(let target): return name(for: target)
        }
    }
}
