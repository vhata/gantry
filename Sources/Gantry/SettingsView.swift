import AppKit
import GantryCore
import ServiceManagement
import SwiftUI

final class SettingsWindowController {
    private let state: AppState
    private var window: NSWindow?

    init(state: AppState) { self.state = state }

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        state.refresh()
        if window == nil {
            let w = NSWindow(
                contentViewController:
                    NSHostingController(rootView: SettingsView().environmentObject(state)))
            w.title = "Gantry"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralTab().tabItem { Label("General", systemImage: "gearshape") }
            RulesTab().tabItem { Label("Rules", systemImage: "arrow.triangle.branch") }
            BrowsersTab().tabItem { Label("Browsers", systemImage: "macwindow") }
            HandoffSettings().tabItem { Label("Apps", systemImage: "arrow.up.forward.app") }
        }
        .padding(.top, 8)
        .frame(width: 640, height: 520)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @EnvironmentObject var state: AppState
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var testURL = ""

    var body: some View {
        Form {
            Section {
                LabeledContent(
                    state.isDefaultBrowser
                        ? "Gantry is your default browser."
                        : "Gantry is not your default browser, so it won't see any links."
                ) {
                    if !state.isDefaultBrowser {
                        Button("Make Default…") { state.makeDefaultBrowser() }
                    } else {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
                Toggle(
                    "Launch at login",
                    isOn: Binding(
                        get: { launchAtLogin },
                        set: { setLaunchAtLogin($0) }))
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }

            Section {
                ActionPicker(title: "Links without a matching rule", action: $state.config.defaultAction)
                Picker("Always ask when holding", selection: $state.config.promptModifier) {
                    ForEach(ModifierKey.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Remove tracking parameters (utm_*, fbclid, gclid, …)", isOn: $state.config.stripTracking)
            }

            Section("Try a link") {
                TextField("URL", text: $testURL, prompt: Text("https://github.com/…"))
                    .autocorrectionDisabled()
                if let verdict = testVerdict {
                    Text(verdict).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var testVerdict: String? {
        var text = testURL.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), url.host != nil else { return "Not a valid URL." }
        if let rejection = IncomingLink.rejection(for: url) {
            return "Gantry would not open this link: \(rejection.reason)."
        }
        // The same call real routing makes, so this reports what would happen to the link.
        let plan = Router.plan(for: url, sourceApp: nil, config: state.config)
        var lines: [String] = []
        if plan.removedTracking {
            lines.append("Tracking parameters are removed first, so rules see \(plan.url.absoluteString).")
        }
        let result = plan.resolution
        let via = result.rule.map { "Rule “\($0.name)”" } ?? "No rule matches (default)"
        let usual = "\(via) → \(state.name(for: result.action))."
        if plan.discordPrompt != nil {
            let apps = HandoffLauncher.discordOptions.map(\.name)
            lines.append(
                apps.isEmpty
                    ? "No Discord app is installed. The browser picker opens."
                    : "Ask where to open the link → " + (apps + ["Choose Browser…"]).joined(separator: ", "))
        } else if let handoff = plan.handoff {
            let name = HandoffLauncher.name(for: handoff)
            if HandoffLauncher.isInstalled(handoff) {
                lines.append("No rule matches → handed to \(name) as \(handoff.url.absoluteString).")
            } else {
                lines.append(
                    "\(name) is not installed. Gantry will use this action instead → \(state.name(for: result.action))."
                )
            }
        } else {
            lines.append(usual)
        }
        lines.append("Rules limited to a source app are skipped here.")
        return lines.joined(separator: "\n")
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change the login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// "Ask me" / browser / profile menu, plus a button to pick any other app.
private struct ActionPicker: View {
    @EnvironmentObject var state: AppState
    let title: String
    @Binding var action: Action
    /// Offer "same as links without a rule". Only meaningful for rules.
    var allowsFallback = false

    private var choices: [Action] {
        var list = state.options.map { Action.open($0.target) }
        if case .open = shownAction, !list.contains(shownAction) { list.append(shownAction) }
        return list
    }

    /// A saved target whose bundle identifier differs only in case from a listed app selects
    /// that app's entry rather than appearing as a second one. Nothing is saved until the user
    /// picks something.
    private var shownAction: Action { state.listed(action) }

    var body: some View {
        LabeledContent(title) {
            HStack {
                Picker("", selection: Binding(get: { shownAction }, set: { action = $0 })) {
                    Text("Ask me each time").tag(Action.prompt)
                    if allowsFallback {
                        Text(state.name(for: .fallback)).tag(Action.fallback)
                    }
                    Divider()
                    ForEach(choices, id: \.self) { Text(state.name(for: $0)).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Button("Other App…") {
                    if let id = AppChooser.chooseTarget() { action = .open(Target(bundleID: id)) }
                }
            }
        }
    }
}

// MARK: - Rules

private struct RulesTab: View {
    @EnvironmentObject var state: AppState
    @State private var selection: Rule.ID?
    @State private var editing: Editing?

    /// The copy of a rule that the editor works on. `opened` is nil for a rule being added.
    private struct Editing: Identifiable {
        let rule: Rule
        let opened: Rule?
        var id: Rule.ID { rule.id }
    }

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                ForEach($state.config.rules) { $rule in
                    RuleRow(rule: $rule).tag(rule.id)
                }
                .onMove { state.config.rules.move(fromOffsets: $0, toOffset: $1) }
            }
            .contextMenu(forSelectionType: Rule.ID.self) { ids in
                if let id = ids.first {
                    Button("Edit…") { edit(id) }
                    Button("Delete") { delete(id) }
                }
            } primaryAction: { ids in
                if let id = ids.first { edit(id) }
            }
            .overlay {
                if state.config.rules.isEmpty {
                    Text("No rules yet.\nAdd one to send certain links to a specific browser.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary)
                }
            }

            Divider()
            HStack {
                Button {
                    editing = Editing(rule: Rule(), opened: nil)
                } label: {
                    Image(systemName: "plus")
                }
                Button {
                    if let selection { delete(selection) }
                } label: {
                    Image(systemName: "minus")
                }
                .disabled(selection == nil)
                Button("Edit…") { if let selection { edit(selection) } }
                    .disabled(selection == nil)
                Spacer()
                Text("Checked top to bottom; the first match wins. Drag to reorder.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
        }
        .sheet(item: $editing) { editing in
            RuleEditor(rule: editing.rule, opened: editing.opened) { saved in
                state.config.rules = RuleEdit.saving(saved, into: state.config.rules)
                selection = saved.id
            }
            .environmentObject(state)
        }
    }

    private func edit(_ id: Rule.ID) {
        editing = state.config.rules.first { $0.id == id }.map { Editing(rule: $0, opened: $0) }
    }

    private func delete(_ id: Rule.ID) {
        state.config.rules.removeAll { $0.id == id }
        if selection == id { selection = nil }
    }
}

private struct RuleRow: View {
    @EnvironmentObject var state: AppState
    @Binding var rule: Rule

    private var summary: String {
        var parts: [String] = []
        let patterns = rule.patterns.map(\.value).filter { !$0.isEmpty }
        if !patterns.isEmpty { parts.append(patterns.joined(separator: ", ")) }
        if !rule.sourceApps.isEmpty {
            parts.append(
                "from " + rule.sourceApps.map { state.name(for: Target(bundleID: $0)) }.joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack {
            Toggle("", isOn: $rule.enabled).labelsHidden()
            VStack(alignment: .leading, spacing: 1) {
                Text(rule.name)
                Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text("→ " + state.name(for: rule.action)).foregroundStyle(.secondary).lineLimit(1)
        }
        .opacity(rule.enabled ? 1 : 0.5)
        .padding(.vertical, 2)
    }
}

private struct RuleEditor: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State var rule: Rule
    /// The rule as it was when the editor opened, or nil for a new one. config.json can be
    /// reloaded while the editor is open, and this is how saving notices.
    let opened: Rule?
    let onSave: (Rule) -> Void
    /// What saving found, kept after the alert closes so its wording does not change on the way out.
    @State private var conflict: RuleEdit.Conflict?
    @State private var isAskingAboutConflict = false

    private var filledPatterns: [URLPattern] {
        rule.patterns.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private var problem: String? {
        if filledPatterns.isEmpty && rule.sourceApps.isEmpty { return "Add a URL pattern or a source app." }
        if let problem = filledPatterns.lazy.compactMap(Matcher.problem(with:)).first { return problem }
        return nil
    }

    /// Advice about a pattern that can be saved as it is. It never disables Save.
    private var advice: String? {
        filledPatterns.lazy.compactMap(Matcher.advice(for:)).first
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $rule.name, prompt: Text("Optional"))
                    ActionPicker(title: "Open in", action: $rule.action, allowsFallback: true)
                }

                Section("When the URL matches any of") {
                    ForEach($rule.patterns) { $pattern in
                        HStack {
                            Picker("", selection: $pattern.kind) {
                                ForEach(MatchKind.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .labelsHidden().frame(width: 140)
                            TextField("", text: $pattern.value, prompt: Text(pattern.kind.placeholder))
                                .labelsHidden().autocorrectionDisabled()
                            Button {
                                rule.patterns.removeAll { $0.id == pattern.id }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    Button("Add Pattern") { rule.patterns.append(URLPattern()) }
                }

                Section("And the link was clicked in (optional)") {
                    ForEach(rule.sourceApps, id: \.self) { id in
                        HStack {
                            if let url = BrowserCatalog.appURL(bundleID: id) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable().frame(width: 18, height: 18)
                            }
                            Text(state.name(for: Target(bundleID: id)))
                            Spacer()
                            Button {
                                rule.sourceApps.removeAll { $0 == id }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    Menu("Add App") {
                        ForEach(runningApps, id: \.id) { app in
                            Button(app.name) { addSource(app.id) }
                        }
                        Divider()
                        Button("Choose…") { if let id = AppChooser.chooseApp() { addSource(id) } }
                    }
                    .fixedSize()
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                if let note = problem ?? advice { Text(note).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }.keyboardShortcut(.defaultAction).disabled(problem != nil)
            }
            .padding(12)
        }
        .frame(width: 600, height: 520)
        .onAppear { if rule.patterns.isEmpty && rule.sourceApps.isEmpty { rule.patterns = [URLPattern()] } }
        .alert(
            conflict == .deleted
                ? "This rule was deleted from config.json while you were editing it."
                : "This rule was changed in config.json while you were editing it.",
            isPresented: $isAskingAboutConflict
        ) {
            Button(conflict == .deleted ? "Add It Back" : "Replace It") {
                onSave(cleaned)
                dismiss()
            }
            Button("Discard My Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text(
                conflict == .deleted
                    ? "Saving adds it back as you have it here, at the end of the list."
                    : "Saving replaces that change with the rule as you have it here.")
        }
    }

    private var runningApps: [(id: String, name: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, !BundleID.contains(id, in: rule.sourceApps) else { return nil }
                return (id, app.localizedName ?? id)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func addSource(_ id: String) {
        if !BundleID.contains(id, in: rule.sourceApps) { rule.sourceApps.append(id) }
    }

    /// The rule as it will be saved: blank patterns dropped, and a name made up if there is none.
    private var cleaned: Rule {
        var saved = rule
        saved.patterns = filledPatterns.map {
            URLPattern(id: $0.id, kind: $0.kind, value: $0.value.trimmingCharacters(in: .whitespaces))
        }
        saved.name = saved.name.trimmingCharacters(in: .whitespaces)
        if saved.name.isEmpty {
            saved.name =
                saved.patterns.first?.value
                ?? saved.sourceApps.first.map { "From " + state.name(for: Target(bundleID: $0)) }
                ?? "Rule"
        }
        return saved
    }

    private func save() {
        let saved = cleaned
        // Asking here rather than closing the editor when the file changes keeps what was typed.
        if let found = RuleEdit.conflict(opened: opened, saving: saved, in: state.config.rules) {
            conflict = found
            isAskingAboutConflict = true
            return
        }
        onSave(saved)
        dismiss()
    }
}

// MARK: - Browsers

private struct BrowsersTab: View {
    @EnvironmentObject var state: AppState

    @State private var blockedBrowser: BrowserOption?

    var body: some View {
        // The number key that picks each switched-on entry, as the picker will show it.
        let shown = state.pickerOptions.map(\.id)
        VStack(spacing: 0) {
            List {
                // Profiles are listed flat rather than indented under their app: each entry can
                // be dragged anywhere, and its name already says which app it belongs to.
                ForEach(state.options) { option in
                    HStack {
                        Image(nsImage: option.icon).resizable().frame(width: 24, height: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.name)
                            if let issue = option.profileIssue {
                                HStack {
                                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                                    switch issue {
                                    case .accessDenied:
                                        Text("Profile access denied.")
                                        Button("Fix Access…") { blockedBrowser = option }
                                            .buttonStyle(.link)
                                    case .unreadable:
                                        Text("Couldn’t read profiles. Open the browser, then click Rescan.")
                                    case .malformed:
                                        Text("Unrecognized profile data. Restart the browser, then click Rescan.")
                                    }
                                }
                                .font(.caption)
                            }
                        }
                        Spacer()
                        if let index = shown.firstIndex(of: option.id), index < 9 {
                            Text("\(index + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                .help("Press \(index + 1) in the picker to choose this entry")
                        }
                        if option.target.profile == nil, BundleID.contains(option.target.bundleID, in: state.handAdded)
                        {
                            // Switching an added app off keeps it listed, so this is the way out.
                            Button {
                                state.removeFromPicker(bundleID: option.target.bundleID)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                            .help("Remove \(option.name) from this list. It was added with Add App…")
                        }
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { state.isShownInPicker(option.target) },
                                set: { state.setShownInPicker(option.target, $0) })
                        )
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    }
                }
                .onMove { offsets, destination in
                    var keys = state.options.map(\.id)
                    keys.move(fromOffsets: offsets, toOffset: destination)
                    state.setOrder(keys)
                }
            }
            .sheet(item: $blockedBrowser) { browser in
                ProfileAccessView(browser: browser)
            }
            Divider()
            HStack {
                Text(
                    "Switched-on entries appear in the picker and the menu-bar menu, in this order. "
                        + "Drag to reorder. Rules can use any app."
                )
                .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Reset Order") { state.resetOrder() }
                    .disabled(state.config.pickerOrder.isEmpty)
                    .help("List apps by name, each followed by its profiles")
                Button("Add App…") {
                    if let id = AppChooser.chooseTarget() { state.addToPicker(bundleID: id) }
                }
                Button("Rescan") { state.refresh() }
            }
            .padding(10)
        }
    }
}
