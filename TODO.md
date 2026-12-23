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

## Ready

### SY-4 Replace the installed Switchyard with Gantry

The app was renamed from Switchyard. The owner's `/Applications/Switchyard.app`
is an old build under an old bundle identifier and is still their default
browser.
Start: `scripts/build-app.sh install`, then Make Default in Settings, then quit
and delete `/Applications/Switchyard.app`. Settings are copied from the old
location on Gantry's first launch.
Done: `/Applications/Gantry.app` is the default browser, the rules are present,
and no Switchyard copy is installed or running.
Needs the owner's go-ahead, since it changes their default browser.

### SY-5 Desktop-app handoffs

Links for Discord, Spotify, Apple Music and the App Store open in a browser
instead of their apps. Sending the https link to the app is unverified; the
apps probably need their own URL schemes.
Start: `Launcher.open` in `Sources/Gantry/Browsers.swift`, plus a rewrite
step in the core.
Done: each of the four link types opens in its app when the app is installed,
with tests for the rewrites.

### SY-6 Picker order cannot be changed

Picker entries are alphabetical.
Start: `AppState.pickerOptions` and the Browsers tab in `SettingsView.swift`.
Done: entries can be reordered in Settings, the order is saved, and number keys
follow it.
