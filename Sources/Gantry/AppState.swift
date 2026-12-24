import AppKit
import GantryCore

final class AppState: ObservableObject {
    @Published var config: Config {
        didSet { if config != oldValue && !isReloading { save() } }
    }
    /// Installed browsers and profiles as last scanned: apps by name, each followed by its profiles.
    @Published private(set) var catalog: [BrowserOption] = []
    @Published private(set) var isDefaultBrowser = false
    /// Bundle IDs of listed apps that were not detected as browsers, so are there only because
    /// the user added them. These can be removed from the list again.
    @Published private(set) var handAdded: Set<String> = []
    /// True on the launch that should open Settings unasked, because the user has to make Gantry
    /// the default browser: there were no settings yet, or they were just copied from Switchyard.
    let isFirstRun: Bool

    /// Bytes of config.json as we last read or wrote them, to tell outside edits from our own saves.
    private var lastSeenData: Data?
    private var isReloading = false
    private var watcher: DirectoryWatcher?
    /// Set while config.json exists but cannot be opened, so that defaults are never written over
    /// settings we have not seen.
    private var savingSuspended = false
    private var pendingNotices: [(headline: String, details: String)] = []
    private var isShowingNotice = false
    private var lastSaveFailed = false

    /// `GANTRY_CONFIG_DIR` points a test run at a scratch directory instead of the real settings.
    static let configURL: URL = {
        let directory =
            ProcessInfo.processInfo.environment["GANTRY_CONFIG_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Gantry")
        return directory.appendingPathComponent("config.json")
    }()

    /// Where settings lived when the app was called Switchyard. A test run (`GANTRY_CONFIG_DIR`)
    /// has no old settings unless `GANTRY_LEGACY_CONFIG_DIR` names a directory to copy from, so
    /// that it never reads the real ones.
    private static let legacyConfigURL: URL? = {
        let environment = ProcessInfo.processInfo.environment
        if let directory = environment["GANTRY_LEGACY_CONFIG_DIR"] {
            return URL(fileURLWithPath: directory).appendingPathComponent("config.json")
        }
        guard environment["GANTRY_CONFIG_DIR"] == nil else { return nil }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Switchyard/config.json")
    }()

    /// Copies settings from the old location the first time the renamed app runs. Returns
    /// whether it did.
    private static func migrateLegacyConfig() -> Bool {
        guard let legacy = legacyConfigURL else { return false }
        do {
            guard try LegacySettings.copy(from: legacy, to: configURL) else { return false }
            log("copied settings from \(legacy.path)")
            return true
        } catch {
            log("could not copy old settings: \(error.localizedDescription)")
            return false
        }
    }

    /// The settings as read from the file, made safe to edit: Settings finds rules by id, so
    /// rules that share one get new ids here. They are the same ids on every read of the same
    /// file, so a reload does not look like a change. The file keeps its ids until the next save.
    private static func taken(from loaded: Config) -> Config {
        var config = loaded
        config.rules = UniqueIDs.rules(loaded.rules)
        if config.rules != loaded.rules {
            log("config.json has rules or patterns that share an id; the later ones were given new ids")
        }
        return config
    }

    init() {
        // macOS sees the renamed app as a new one, so after a copy the user has to make it the
        // default browser again, as on a first run.
        let copiedOldSettings = Self.migrateLegacyConfig()
        let url = Self.configURL
        var notice: (headline: String, details: String)?
        switch ConfigFile.read(at: url) {
        case .missing:
            isFirstRun = true
            var fresh = Config()
            // Start out sending everything to whatever the default browser was before us, unless
            // that was another link router (such as this app under its old name).
            if let current = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!),
                let id = Bundle(url: current)?.bundleIdentifier, !BrowserCatalog.isOwn(id),
                AppClassifier.looksLikeBrowser(declaredSchemes: BrowserCatalog.declaredSchemes(at: current))
            {
                fresh.defaultAction = .open(Target(bundleID: id))
            }
            config = fresh
            save()
        case .loaded(let load, let data):
            isFirstRun = copiedOldSettings
            config = Self.taken(from: load.config)
            lastSeenData = data
            if !load.problems.isEmpty {
                notice = Self.partlyReadNotice(load.problems, copyKept: Self.keepCopy(of: data))
            }
        case .unreadable(let reason, let data):
            // Something is there, so the file is not ours to replace.
            isFirstRun = copiedOldSettings
            config = Config()
            lastSeenData = data
            if let data {
                notice = (
                    "config.json could not be read",
                    "\(reason)\n\nGantry is using its default settings, so none of your rules apply. "
                        + "Fix the file and it is picked up straight away. Changing a setting in Gantry "
                        + "replaces the file instead." + Self.copySentence(Self.keepCopy(of: data))
                )
            } else {
                savingSuspended = true
                notice = (
                    "config.json could not be opened",
                    "\(reason)\n\nGantry is using its default settings, so none of your rules apply. "
                        + "Changes made in Settings are not saved until the file can be read."
                )
            }
        }
        if let notice { tellUser(notice.headline, notice.details) }
        refresh()
        watcher = DirectoryWatcher(directory: url.deletingLastPathComponent()) { [weak self] in
            self?.reloadIfChangedOnDisk()
        }
    }

    /// Picks up edits made to config.json by something other than this app (an editor, a script,
    /// a sync tool). Called when the directory changes and before the config is used.
    func reloadIfChangedOnDisk() {
        switch ConfigFile.read(at: Self.configURL) {
        case .missing:
            // Deleted: keep what is in memory. The next save writes a new file.
            savingSuspended = false
        case .unreadable(let reason, let data):
            // No bytes means it could not be opened, which may pass (a write in progress).
            guard let data, data != lastSeenData else { return }
            lastSeenData = data
            savingSuspended = false
            tellUser(
                "The change to config.json could not be read",
                "\(reason)\n\nGantry is still using the settings it had. Fix the file and it is picked up "
                    + "straight away. Changing a setting in Gantry replaces the file instead."
                    + Self.copySentence(Self.keepCopy(of: data)))
        case .loaded(let load, let data):
            guard data != lastSeenData else { return }
            lastSeenData = data
            savingSuspended = false
            if !load.problems.isEmpty {
                let notice = Self.partlyReadNotice(load.problems, copyKept: Self.keepCopy(of: data))
                tellUser(notice.headline, notice.details)
            }
            let loaded = Self.taken(from: load.config)
            guard loaded != config else { return }
            isReloading = true
            config = loaded
            isReloading = false
            log("reloaded config.json after an outside change")
            refresh()
        }
    }

    private func save() {
        guard !savingSuspended else {
            log("not saving, because config.json exists but could not be opened")
            return
        }
        do {
            lastSeenData = try ConfigFile.write(config, to: Self.configURL)
            lastSaveFailed = false
        } catch {
            // Say so once, not at every change made while the file cannot be written.
            log("could not save config: \(error.localizedDescription)")
            guard !lastSaveFailed else { return }
            lastSaveFailed = true
            tellUser(
                "Your settings could not be saved",
                "\(error.localizedDescription)\n\nGantry goes on using them until it quits, and tries "
                    + "again at the next change. config.json still holds what was saved before.")
        }
    }

    // MARK: Telling the user about a file that could not be read

    private static let copyName = "config.unreadable.json"

    /// Keeps the file's bytes beside it before anything of ours can replace them.
    private static func keepCopy(of data: Data) -> Bool {
        let copy = configURL.deletingLastPathComponent().appendingPathComponent(copyName)
        do {
            try data.write(to: copy, options: .atomic)
            return true
        } catch {
            log("could not keep a copy of config.json: \(error.localizedDescription)")
            return false
        }
    }

    private static func copySentence(_ kept: Bool) -> String {
        kept ? " A copy of the file as it was has been kept as \(copyName)." : ""
    }

    private static func partlyReadNotice(_ problems: [String], copyKept: Bool) -> (headline: String, details: String) {
        let limit = 8
        var lines = problems.prefix(limit).map { "• \($0)" }
        if problems.count > limit { lines.append("…and \(problems.count - limit) more.") }
        return (
            "Some of config.json could not be read",
            lines.joined(separator: "\n")
                + "\n\nEverything else was loaded. Fix the file and it is picked up straight away. "
                + "A rule that could not be read stays in the file as it is. A setting that could not "
                + "be read uses its default, and stays in the file as it is until you change it in Gantry."
                + copySentence(copyKept)
        )
    }

    /// Shows an alert once the app is running. Alerts queue up rather than stack.
    private func tellUser(_ headline: String, _ details: String) {
        // The text can quote values from the file, so it must not be the format string.
        log("\(headline). \(details)")
        pendingNotices.append((headline, details))
        DispatchQueue.main.async { [weak self] in self?.showNextNotice() }
    }

    private func showNextNotice() {
        guard !isShowingNotice, !pendingNotices.isEmpty else { return }
        let notice = pendingNotices.removeFirst()
        isShowingNotice = true
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = notice.headline
        alert.informativeText = notice.details
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Show in Finder")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([Self.configURL])
        }
        isShowingNotice = false
        showNextNotice()
    }

    /// Re-scan installed browsers/profiles and the system default-browser setting.
    func refresh() {
        // Apps the user added are listed even if they don't look like browsers, and stay listed
        // when switched off.
        catalog = BrowserCatalog.options(alsoInclude: HandAddedApps.candidates(in: config.pickerOverrides))
        handAdded = HandAddedApps.listedOnlyByHand(
            overrides: config.pickerOverrides,
            detected: Set(BrowserCatalog.installedBrowsers().map(\.bundleID)))
        let current = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)
        isDefaultBrowser = current.flatMap { Bundle(url: $0)?.bundleIdentifier }.map(BrowserCatalog.isOwn) ?? false
    }

    func makeDefaultBrowser() {
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: "http") {
            [weak self] error in
            if let error { log("set default failed: \(error.localizedDescription)") }
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    /// Lists an app that wasn't detected as a browser, and shows it in the picker.
    /// Gantry itself is never added.
    func addToPicker(bundleID: String) {
        guard !BrowserCatalog.isOwn(bundleID) else { return }
        setShownInPicker(Target(bundleID: bundleID), true)
        refresh()
    }

    /// Takes an app added with `addToPicker` off the list again. Rules that open it still work.
    func removeFromPicker(bundleID: String) {
        config.pickerOverrides = HandAddedApps.removing(bundleID, from: config.pickerOverrides)
        refresh()
    }

    /// `pickerOverrides` keys are read without regard to the case of their bundle identifier, so
    /// a switch saved as `com.google.chrome` applies to Chrome.
    func isShownInPicker(_ target: Target) -> Bool {
        TargetKey.value(for: target.key, in: config.pickerOverrides) ?? (target.profile == nil)
    }

    /// Changes the switch under the spelling already saved, if there is one, instead of adding a
    /// second key that differs only in case.
    func setShownInPicker(_ target: Target, _ shown: Bool) {
        TargetKey.set(shown, for: target.key, in: &config.pickerOverrides)
    }

    /// `Config.pickerOrder` with each key spelled the way the installed app spells it, so an
    /// order saved in another case is still followed. The saved file is not touched.
    private var savedOrder: [String] {
        TargetKey.respelled(config.pickerOrder, toMatch: catalog.map(\.id))
    }

    /// The listed target that `action` points at, spelled the way the installed app spells its
    /// identifier, so that menus can match it against `options`. Other actions are returned
    /// unchanged. For display only: the saved action keeps its spelling.
    func listed(_ action: Action) -> Action {
        guard case .open(let target) = action,
            let option = catalog.first(where: { $0.target.isSame(as: target) })
        else { return action }
        return .open(option.target)
    }

    /// Every browser and profile, in the order the user arranged them (`Config.pickerOrder`).
    var options: [BrowserOption] {
        let byKey = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return PickerOrder.arrange(available: catalog.map(\.id), saved: savedOrder)
            .compactMap { byKey[$0] }
    }

    /// The entries switched on for the picker and the menu-bar menu. Hidden entries keep their
    /// place in `options`, so switching one back on does not move it.
    var pickerOptions: [BrowserOption] { options.filter { isShownInPicker($0.target) } }

    /// Saves the order the user dragged the entries into. `keys` are `Target.key`s.
    func setOrder(_ keys: [String]) {
        config.pickerOrder = PickerOrder.saving(shown: keys, previous: savedOrder)
    }

    /// Goes back to apps by name, each followed by its profiles.
    func resetOrder() {
        config.pickerOrder = []
    }

    func name(for target: Target) -> String {
        if let option = options.first(where: { $0.target.isSame(as: target) }) { return option.name }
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
