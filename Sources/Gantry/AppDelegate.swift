import AppKit
import GantryCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let state = AppState()
    private let picker = PickerController()
    private lazy var settings = SettingsWindowController(state: state)
    private var statusItem: NSStatusItem!
    private var pending: [URL] = []
    private var menuActions: [Action] = []

    // MARK: Lifecycle

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Handle the raw Apple Event (rather than application(_:open:)) so we can see which app sent the link.
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:withReply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(
            systemSymbolName: "arrow.triangle.branch",
            accessibilityDescription: "Gantry")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        if state.isFirstRun { settings.show() }
    }

    /// Launching the app again (Finder, Spotlight) while it's running opens Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings.show()
        return false
    }

    // MARK: Incoming links

    @objc private func handleGetURL(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
            let url = URL(string: string)
        else { return }
        let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value
        let source = pid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
        route(url, source: source)
    }

    /// Local .html files opened with Gantry.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { route(url, source: nil) }
    }

    private func route(_ original: URL, source: String?) {
        guard let scheme = original.scheme?.lowercased(), ["http", "https", "file"].contains(scheme) else { return }
        state.reloadIfChangedOnDisk()
        let config = state.config
        let url = config.stripTracking ? URLCleaner.clean(original) : original
        let forcePrompt = config.promptModifier.isHeld
        // A desktop app takes its own links when no rule claims them; if it isn't installed the
        // link is routed as usual.
        if let handoff = Router.handoff(url: url, sourceApp: source, forcePrompt: forcePrompt, config: config),
            HandoffLauncher.open(handoff)
        {
            return
        }
        let resolution = Router.resolve(url: url, sourceApp: source, forcePrompt: forcePrompt, config: config)
        if case .open(let target) = resolution.action, Launcher.open(url, target: target) { return }
        // Asked to prompt, or the chosen app is gone.
        pending.append(url)
        showNextPicker()
    }

    private func showNextPicker() {
        guard !picker.isShowing, !pending.isEmpty else { return }
        let url = pending.removeFirst()
        state.refresh()
        let options = state.pickerOptions
        guard !options.isEmpty else {
            NSSound.beep()
            settings.show()
            return
        }
        picker.show(url: url, options: options) { [weak self] choice in
            guard let self else { return }
            if let choice {
                Launcher.open(url, target: choice.target)
            } else if self.pending.isEmpty, !self.settings.isVisible {
                NSApp.hide(nil)  // give focus back to whatever was in front
            }
            DispatchQueue.main.async { self.showNextPicker() }
        }
    }

    // MARK: Menu bar

    func menuNeedsUpdate(_ menu: NSMenu) {
        state.refresh()
        menu.removeAllItems()
        menuActions = [.prompt] + state.pickerOptions.map { .open($0.target) }
        if !menuActions.contains(state.config.defaultAction) { menuActions.append(state.config.defaultAction) }

        let header = NSMenuItem(title: "Open links without a rule in", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for (index, action) in menuActions.enumerated() {
            let item = NSMenuItem(
                title: state.name(for: action), action: #selector(chooseDefault(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = action == state.config.defaultAction ? .on : .off
            if case .open(let target) = action, let url = BrowserCatalog.appURL(bundleID: target.bundleID) {
                let icon = NSWorkspace.shared.icon(forFile: url.path)
                icon.size = NSSize(width: 16, height: 16)
                item.image = icon
            }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(
            NSMenuItem(title: "Quit Gantry", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func chooseDefault(_ sender: NSMenuItem) {
        guard menuActions.indices.contains(sender.tag) else { return }
        state.config.defaultAction = menuActions[sender.tag]
    }

    @objc private func openSettings() { settings.show() }

    /// Never visible (we're a menu-bar app), but it's what makes ⌘C/⌘V/⌘W work in Settings.
    private func setupMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "Quit Gantry", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = window
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }
}
