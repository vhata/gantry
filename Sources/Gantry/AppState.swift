import AppKit
import GantryCore

final class AppState: ObservableObject {
    @Published var config: Config {
        didSet { if config != oldValue && !isReloading { save() } }
    }
    /// Installed browsers and profiles as last scanned: apps by name, each followed by its profiles.
    @Published private(set) var catalog: [BrowserOption] = []
    @Published private(set) var isDefaultBrowser = false
    let isFirstRun: Bool

    /// Bytes of config.json as we last read or wrote them, to tell outside edits from our own saves.
    private var lastSeenData: Data?
    private var isReloading = false
    private var watcher: DirectoryWatcher?

    /// `GANTRY_CONFIG_DIR` points a test run at a scratch directory instead of the real settings.
    static let configURL: URL = {
        let directory =
            ProcessInfo.processInfo.environment["GANTRY_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Gantry")
        return directory.appendingPathComponent("config.json")
    }()

    /// Where settings lived when the app was called Switchyard.
    private static let legacyConfigURL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Switchyard/config.json")

    /// Copies settings from the old location the first time the renamed app runs.
    private static func migrateLegacyConfig() {
        let fm = FileManager.default
        guard ProcessInfo.processInfo.environment["GANTRY_CONFIG_DIR"] == nil,
            !fm.fileExists(atPath: configURL.path), fm.fileExists(atPath: legacyConfigURL.path)
        else { return }
        do {
            try fm.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: legacyConfigURL, to: configURL)
            NSLog("Gantry: copied settings from \(legacyConfigURL.path)")
        } catch {
            NSLog("Gantry: could not copy old settings: \(error.localizedDescription)")
        }
    }

    init() {
        Self.migrateLegacyConfig()
        let url = Self.configURL
        if let data = try? Data(contentsOf: url) {
            isFirstRun = false
            if let loaded = try? JSONDecoder().decode(Config.self, from: data) {
                config = loaded
                lastSeenData = data
            } else {
                // Keep the unreadable file around rather than silently overwriting it.
                let backup = url.deletingLastPathComponent().appendingPathComponent("config.unreadable.json")
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.moveItem(at: url, to: backup)
                NSLog("Gantry: config.json could not be read; moved to \(backup.path)")
                config = Config()
            }
        } else {
            isFirstRun = true
            var fresh = Config()
            // Start out sending everything to whatever the default browser was before us, unless
            // that was another link router (such as this app under its old name).
            if let current = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!),
                let id = Bundle(url: current)?.bundleIdentifier, id != BrowserCatalog.ownBundleID,
                AppClassifier.looksLikeBrowser(declaredSchemes: BrowserCatalog.declaredSchemes(at: current))
            {
                fresh.defaultAction = .open(Target(bundleID: id))
            }
            config = fresh
            save()
        }
        refresh()
        watcher = DirectoryWatcher(directory: url.deletingLastPathComponent()) { [weak self] in
            self?.reloadIfChangedOnDisk()
        }
    }

    /// Picks up edits made to config.json by something other than this app (an editor, a script,
    /// a sync tool). Called when the directory changes and before the config is used.
    func reloadIfChangedOnDisk() {
        guard let data = try? Data(contentsOf: Self.configURL), data != lastSeenData else { return }
        lastSeenData = data
        guard let loaded = try? JSONDecoder().decode(Config.self, from: data) else {
            NSLog("Gantry: config.json was changed but can't be read; keeping the settings in memory")
            return
        }
        guard loaded != config else { return }
        isReloading = true
        config = loaded
        isReloading = false
        NSLog("Gantry: reloaded config.json after an outside change")
        refresh()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(
                at: Self.configURL.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            let data = try encoder.encode(config)
            try data.write(to: Self.configURL, options: .atomic)
            lastSeenData = data
        } catch {
            NSLog("Gantry: could not save config: \(error.localizedDescription)")
        }
    }

    /// Re-scan installed browsers/profiles and the system default-browser setting.
    func refresh() {
        // Apps the user switched on by hand are listed even if they don't look like browsers.
        let added = Set(
            config.pickerOverrides.filter(\.value).keys
                .map { String($0.split(separator: "#", maxSplits: 1)[0]) })
        catalog = BrowserCatalog.options(alsoInclude: added)
        let current = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)
        isDefaultBrowser = current.flatMap { Bundle(url: $0)?.bundleIdentifier } == BrowserCatalog.ownBundleID
    }

    func makeDefaultBrowser() {
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "http") {
            [weak self] error in
            if let error { NSLog("Gantry: set default failed: \(error.localizedDescription)") }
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

    /// Every browser and profile, in the order the user arranged them (`Config.pickerOrder`).
    var options: [BrowserOption] {
        let byKey = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return PickerOrder.arrange(available: catalog.map(\.id), saved: config.pickerOrder)
            .compactMap { byKey[$0] }
    }

    /// The entries switched on for the picker and the menu-bar menu. Hidden entries keep their
    /// place in `options`, so switching one back on does not move it.
    var pickerOptions: [BrowserOption] { options.filter { isShownInPicker($0.target) } }

    /// Saves the order the user dragged the entries into. `keys` are `Target.key`s.
    func setOrder(_ keys: [String]) {
        config.pickerOrder = PickerOrder.saving(shown: keys, previous: config.pickerOrder)
    }

    /// Goes back to apps by name, each followed by its profiles.
    func resetOrder() {
        config.pickerOrder = []
    }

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
        case .fallback:
            return "Default (\(name(for: config.defaultAction == .fallback ? .prompt : config.defaultAction)))"
        case .open(let target): return name(for: target)
        }
    }
}

/// Calls back on the main queue shortly after anything inside a directory changes.
private final class DirectoryWatcher {
    private var stream: FSEventStreamRef?
    private let onChange: () -> Void

    init(directory: URL, onChange: @escaping () -> Void) {
        self.onChange = onChange
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<DirectoryWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
        }
        // File-level events, so edits made in place are seen as well as atomic replacements.
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        guard
            let stream = FSEventStreamCreate(
                nil, callback, &context, [directory.path] as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3, flags)
        else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
