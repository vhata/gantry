import AppKit
import GantryCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let state = AppState()
    private let picker = PickerController()
    private lazy var settings = SettingsWindowController(state: state)
    private var statusItem: NSStatusItem!
    private var routing = RoutingSession() {
        didSet {
            if routing.askForNextLink != oldValue.askForNextLink { updateStatusButton() }
        }
    }
    private var pending = PendingLinks()
    private var openingSelection = false
    /// The link the picker is asking about right now.
    private var asking: URL?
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
        updateStatusButton()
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

    /// Links still waiting for an answer are lost when the app quits; say which.
    func applicationWillTerminate(_ notification: Notification) {
        let waiting = (asking.map { [$0] } ?? []) + pending.removeAll().map(\.url)
        for url in waiting { logDropped(url.absoluteString, because: "Gantry quit before it was answered") }
    }

    // MARK: Incoming links

    @objc private func handleGetURL(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        let text = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue
        let pid = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value
        let source = pid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
        switch IncomingLink.parse(text) {
        case .success(let url): route(url, source: source)
        case .failure(let rejection):
            logDropped(text ?? "a request from \(source ?? "an unknown app")", because: rejection.reason)
        }
    }

    /// Local .html files opened with Gantry.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { route(url, source: nil) }
    }

    /// A page continued from another device (Handoff). It arrives as a user activity, not as the
    /// link event above, and only because Info.plist lists the type under NSUserActivityTypes.
    /// Returning true here stops AppKit showing its own "continuing" window while the page is fetched.
    func application(_ application: NSApplication, willContinueUserActivityWithType userActivityType: String)
        -> Bool
    {
        userActivityType == NSUserActivityTypeBrowsingWeb
    }

    /// No app sent this page, so it is routed without a source.
    func application(
        _ application: NSApplication, continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb else { return false }
        guard let url = userActivity.webpageURL else {
            logDropped("a page continued from another device", because: "it carried no address")
            return false
        }
        route(url, source: nil)
        return true
    }

    private func route(_ original: URL, source: String?) {
        if let rejection = IncomingLink.rejection(for: original) {
            logDropped(original.absoluteString, because: rejection.reason)
            return
        }
        state.reloadIfChangedOnDisk()
        let config = state.config
        let plan = routing.plan(
            for: original, sourceApp: source, modifierHeld: config.promptModifier.isHeld, config: config)
        let url = plan.url
        if let prompt = plan.discordPrompt {
            pending.add(url, discordPrompt: prompt)
            showNextPicker()
            return
        }
        // A desktop app takes its own links when no rule claims them; if it isn't installed the
        // link is routed as usual.
        if let handoff = plan.handoff {
            let name = HandoffLauncher.name(for: handoff)
            let started = HandoffLauncher.open(handoff) { [weak self] error in
                guard let self, let error else { return }
                // The app was found but did not take the link: route it as if there were no handoff.
                log(
                    "\(name) failed to open \(IncomingLink.forLog(url.absoluteString)): "
                        + "\(error.localizedDescription). Routing it as usual.")
                self.deliver(url, plan.resolution, note: "\(name) could not open this link.")
            }
            if started { return }
            deliver(url, plan.resolution, note: "\(name) is not available.")
            return
        }
        deliver(url, plan.resolution)
    }

    /// Sends the link where the rules or the default say: to a browser, or to the picker.
    /// `note` is shown in the picker if the link ends up there.
    private func deliver(_ url: URL, _ resolution: Resolution, note: String? = nil) {
        var note = note
        if case .open(let target) = resolution.action {
            let name = state.name(for: target)
            let started = Launcher.open(url, target: target) { [weak self] error in
                guard let self, let error else { return }
                // The app was found but did not take the link: ask instead of losing it.
                log(
                    "\(name) failed to open \(IncomingLink.forLog(url.absoluteString)): \(error.localizedDescription). Asking instead."
                )
                self.pending.add(url, note: "\(name) could not open this link. Choose another browser.")
                self.showNextPicker()
            }
            if started { return }
            log(
                "\(name) is not available for \(IncomingLink.forLog(url.absoluteString)). Asking instead."
            )
            note = "\(name) is not available. Choose another browser."
        }
        pending.add(url, note: note)
        showNextPicker()
    }

    private func showNextPicker() {
        guard !picker.isShowing, !openingSelection, let link = pending.next() else { return }
        let url = link.url
        var note = link.note
        var options: [PickerOption] = []
        if link.discordPrompt != nil {
            options = HandoffLauncher.discordOptions
            if options.isEmpty {
                note = "No Discord app is available. Choose a browser."
            } else {
                options.append(.chooseBrowser)
            }
        }
        let canRemember = !options.isEmpty && link.discordPrompt?.canRemember(in: state.config) == true
        if options.isEmpty {
            state.refresh()
            options = state.pickerOptions.map(PickerOption.browser)
            if options.isEmpty {
                // Nothing is switched on for the picker. Offer every browser rather than nothing.
                options = state.options.map(PickerOption.browser)
                let explanation = "No browsers are switched on for the picker, so all of them are listed."
                note = note.map { "\($0) \(explanation)" } ?? explanation
            }
        }
        guard !options.isEmpty else {
            // A later link may still be able to open in a desktop app.
            reportNoBrowsers(for: [url])
            DispatchQueue.main.async { self.showNextPicker() }
            return
        }
        asking = url
        picker.show(url: url, note: note, options: options, canRemember: canRemember) { [weak self] outcome in
            guard let self else { return }
            self.asking = nil
            switch outcome {
            case .picked(let option, let remember):
                self.openSelection(option, for: link, remember: remember)
                return
            case .cancelled:
                logDropped(url.absoluteString, because: "cancelled in the picker")
                self.giveFocusBack()
            case .copied:
                log("copied \(IncomingLink.forLog(url.absoluteString)) from the picker instead of opening it")
                self.giveFocusBack()
            case .clickedAway:
                logDropped(url.absoluteString, because: "the picker was dismissed by a click elsewhere")
            }
            DispatchQueue.main.async { self.showNextPicker() }
        }
    }

    /// Wait for the launch before showing another picker or remembering an app. A failed
    /// launch reoffers the web URL to browsers, never a discord: URL or a different account.
    private func openSelection(_ option: PickerOption, for link: PendingLink, remember: Bool) {
        let url = link.url
        openingSelection = true
        let completion: (Error?) -> Void = { [weak self] error in
            guard let self else { return }
            self.openingSelection = false
            if error != nil {
                log("\(option.name) failed to open \(IncomingLink.forLog(url.absoluteString)). Asking again.")
                self.pending.offerAgain(url, note: "\(option.name) could not open this link.")
            } else if remember, case .discord(let client, _) = option {
                self.state.reloadIfChangedOnDisk()
                link.discordPrompt?.remember(client, in: &self.state.config)
            }
            self.showNextPicker()
        }
        let started: Bool
        switch option {
        case .browser(let browser):
            started = Launcher.open(url, target: browser.target, completion: completion)
        case .discord(let client, _):
            if let prompt = link.discordPrompt {
                started = HandoffLauncher.open(prompt.handoff(to: client), completion: completion)
            } else {
                started = false
            }
        case .chooseBrowser:
            openingSelection = false
            pending.offerAgain(url)
            DispatchQueue.main.async { self.showNextPicker() }
            return
        }
        if !started {
            openingSelection = false
            log("\(option.name) is not available for \(IncomingLink.forLog(url.absoluteString)). Asking again.")
            pending.offerAgain(url, note: "\(option.name) is not available.")
            DispatchQueue.main.async { self.showNextPicker() }
        }
    }

    /// After the last picker is dismissed from the keyboard, hand focus to whatever was in front.
    private func giveFocusBack() {
        if pending.isEmpty, !settings.isVisible { NSApp.hide(nil) }
    }

    /// No browser is installed that the picker could offer, so these links cannot be opened.
    private func reportNoBrowsers(for urls: [URL]) {
        for url in urls { logDropped(url.absoluteString, because: "no browser is available to offer") }
        let alert = NSAlert()
        alert.messageText =
            urls.count == 1 ? "Gantry could not open a link" : "Gantry could not open \(urls.count) links"
        alert.informativeText =
            "No browser is available to choose from. Add one in the Browsers tab of Settings.\n\n"
            + urls.prefix(5).map(\.absoluteString).joined(separator: "\n")
            + (urls.count > 5 ? "\n…" : "")
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: urls.count == 1 ? "Copy Link" : "Copy Links")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn: settings.show()
        case .alertSecondButtonReturn:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(urls.map(\.absoluteString).joined(separator: "\n"), forType: .string)
        default: break
        }
    }

    // MARK: Menu bar

    private func updateStatusButton() {
        let waiting = routing.askForNextLink
        let label = waiting ? "Gantry will ask where to open the next web link" : "Gantry"
        statusItem.button?.image = NSImage(
            systemSymbolName: waiting ? "questionmark.circle.fill" : "arrow.triangle.branch",
            accessibilityDescription: label)
        statusItem.button?.toolTip = label
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        state.refresh()
        menu.removeAllItems()
        let ask = NSMenuItem(
            title: "Ask for Next Link", action: #selector(chooseAskForNextLink(_:)), keyEquivalent: "")
        ask.target = self
        ask.state = routing.askForNextLink ? .on : .off
        menu.addItem(ask)
        menu.addItem(.separator())

        // The default may be saved with its bundle identifier in another case. Its row holds the
        // saved action, found through the spelling the list uses, so that it is ticked rather
        // than added a second time and choosing it again leaves the file's spelling alone.
        let current = state.config.defaultAction
        let listedCurrent = state.listed(current)
        menuActions = ([.prompt] + state.pickerOptions.map { .open($0.target) })
            .map { $0 == listedCurrent ? current : $0 }
        if !menuActions.contains(current) { menuActions.append(current) }

        let header = NSMenuItem(title: "Open links without a rule in", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for (index, action) in menuActions.enumerated() {
            let item = NSMenuItem(
                title: state.name(for: action), action: #selector(chooseDefault(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = action == current ? .on : .off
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

    @objc private func chooseAskForNextLink(_ sender: NSMenuItem) {
        // Honour the choice shown, even if a link arrived while the menu was open.
        routing.askForNextLink = sender.state == .off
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
