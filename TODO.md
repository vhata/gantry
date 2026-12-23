# Open work

Follow-ups, bugs and deferred pieces found during other work.

Each entry has an id, what it is, a starting point, and what finished looks
like. Entries that cannot be started yet carry a `Blocked by:` line naming what
would unblock them.

**If you are an agent working here:** before you stop to ask a question, check
whether it belongs in this file instead. Write the entry with its `Blocked by:`
line, then pick something from **Ready** and carry on. Move an entry to Ready
the moment nothing blocks it. Delete it when it lands, naming the id in the
commit message.

## Blocked

### SY-9 README screenshots

The README has no pictures of the picker or Settings.
Start: capture the picker and each Settings tab from an installed build.
Done: the README shows the picker and the Rules tab.
Blocked by: screen-recording permission for the agent's shell, or the owner
taking the screenshots.

### SY-10 Downloadable release

The app can only be built from source because it is ad-hoc signed.
Start: `scripts/build-app.sh` signing step.
Done: a notarized build attached to a GitHub release, or a line in the README
stating that build-from-source is the intended way to install.
Blocked by: the owner deciding whether to pay for an Apple Developer account.

### SY-11 Import from Velja in the app

Velja rules were converted once by a throwaway script that handled only the
`hostSuffix` and `regularExpression` matcher kinds.
Start: Velja keeps rules as JSON strings under `rules` in
`~/Library/Containers/com.sindresorhus.Velja/Data/Library/Preferences/com.sindresorhus.Velja.plist`.
Done: an import command that maps every matcher kind Velja offers and reports
what it could not carry over.
Blocked by: the owner deciding whether attracting Velja users is a goal, and a
sample of the other matcher kinds.

### SY-8 The name is already used by the same kind of app

"Switchyard" is also an established app with the same purpose on the same
platform: a rules-based link router that replaces the default browser, for
Linux and macOS (`alyraffauf/switchyard` on GitHub, Rust, GPL-3.0). It ships
a native macOS app as a downloadable disk image, has browser extensions in
the Firefox and Chrome stores, and released v0.19.0 on 2026-12-21. Other
projects called Switchyard (an NVIDIA LLM router, JBoss SwitchYard, a Python
networking framework) are unrelated to browsers.
Start: choose a new name, or decide that this stays a personal tool that
shares the name.
Done: either the app, bundle identifier and repository are renamed, or the
README says plainly that this is a different project from the other
Switchyard.
Blocked by: the owner's decision. Renaming gets more expensive once other
people have installed the app, because the bundle identifier changes.

## Ready

### SY-1 Non-browsers appear in the browser list

Any app that registers for http and https is listed, which includes terminals
and automation tools.
Start: `BrowserCatalog.installedBrowsers` in `Sources/Switchyard/Browsers.swift`.
Done: only real browsers are listed by default, and a rule can still target any
app through "Other App…".

### SY-2 Config edits are ignored while the app runs

The app loads `config.json` once and overwrites outside edits on the next
settings change.
Start: `AppState` in `Sources/Switchyard/AppState.swift`.
Done: an edit to the file made while the app runs takes effect without a
restart and is never overwritten by stale in-memory state.

### SY-3 Rules cannot target "the default browser"

A rule must name a specific app, so rules meant to follow the fallback have to
be edited whenever the fallback changes.
Start: `Action` in `Sources/SwitchyardCore/Models.swift`; the router resolves it.
Done: a rule can choose "Default browser", it follows the fallback setting, and
existing config files still load.

### SY-4 Installed copy uses the old bundle identifier

`/Applications/Switchyard.app` was built before the identifier changed to
`net.vhata.switchyard`.
Start: `scripts/build-app.sh install`, then Make Default in Settings.
Done: the installed app reports the new identifier and is the default browser.
Needs the owner's go-ahead, since it restarts their running copy.

### SY-5 Desktop-app handoffs

Links for Discord, Spotify, Apple Music and the App Store open in a browser
instead of their apps. Sending the https link to the app is unverified; the
apps probably need their own URL schemes.
Start: `Launcher.open` in `Sources/Switchyard/Browsers.swift`, plus a rewrite
step in the core.
Done: each of the four link types opens in its app when the app is installed,
with tests for the rewrites.

### SY-6 Picker order cannot be changed

Picker entries are alphabetical.
Start: `AppState.pickerOptions` and the Browsers tab in `SettingsView.swift`.
Done: entries can be reordered in Settings, the order is saved, and number keys
follow it.
