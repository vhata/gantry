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

Nothing blocked.

## Ready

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

### SY-9 README screenshots

The README has no pictures of the picker or Settings.
Start: run a build against scratch settings (`GANTRY_CONFIG_DIR`) holding
made-up rules, never the owner's real ones, and capture its windows.
Done: the README shows the picker and the Rules tab.

### SY-10 Downloadable release

The app can only be built from source. A notarized build needs a paid Apple
Developer account, which the owner has ruled out. An ad-hoc signed build can
still be published: macOS blocks its first launch until the user allows it
under Privacy & Security or clears the quarantine attribute.
Start: `scripts/build-app.sh`; package `build/Gantry.app` as a disk image or
zip and attach it to a GitHub release.
Done: a release has a downloadable build, and the README explains the
first-launch step.
