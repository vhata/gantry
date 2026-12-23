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

### SY-10 Downloadable release

The app can only be built from source. A notarized build needs a paid Apple
Developer account, which the owner has ruled out. An ad-hoc signed build can
still be published: macOS blocks its first launch until the user allows it
under Privacy & Security or clears the quarantine attribute.
Start: `scripts/build-app.sh`; package `build/Gantry.app` as a disk image or
zip and attach it to a GitHub release.
Done: a release has a downloadable build, and the README explains the
first-launch step.

### SY-12 A bad value in config.json discards every rule or crashes the app

Found by code review, demonstrated with tests.
- Only top-level keys tolerate absence. A rule without `id` or `enabled`, a
  pattern without `id`, an `open` action without `bundleID`, or an enum value
  this build does not know fails the whole decode. At launch the file is then
  moved aside and the app runs with no rules, without telling the user.
- An empty key in `pickerOverrides` (`""` or `"#"`) crashes the app on every
  launch and on reload.
- Unknown top-level keys are dropped on save, so an older build erases a newer
  build's settings.
- A read failure at launch other than "file missing" is treated as a first run
  and overwrites the file. Saving replaces a symlinked `config.json` with a
  regular file.
Start: `Config`, `Rule`, `URLPattern` and `Action` decoding in
`Sources/GantryCore/Models.swift`; `AppState.init` and `refresh` in
`Sources/Gantry/AppState.swift`.
Done: one bad rule or field costs at most that rule, never the file; nothing
in `config.json` can crash the app; the user is told when settings could not
be read; tests cover each case above.

### SY-13 Links can be lost without a trace

Found by code review; the picker part was also seen on screen.
- The picker closes whenever it loses focus, and the link is discarded. With
  two links pending, choosing a browser for the first one can cancel the
  second as that browser comes to the front.
- When no browser is switched on for the picker, the link is dropped and the
  rest of the queue stalls.
- `Launcher.open` reports success once the app is found. If the launch then
  fails, the error is only logged.
- A link that `URL(string:)` rejects, or one with an unsupported scheme, is
  dropped with no log.
Start: `PickerController` in `Sources/Gantry/Picker.swift`; `route` and
`showNextPicker` in `Sources/Gantry/AppDelegate.swift`; `Launcher.open` in
`Sources/Gantry/Browsers.swift`.
Done: every link either opens somewhere, or is offered again, or is logged
with the reason it was dropped.

### SY-14 A slow regex rule can freeze the app

Found by code review, demonstrated: a rule such as
`^https://(\w+\.?)+\.corp\.example\.com/` takes seconds on a 28-character
host and roughly quadruples per two more characters. Matching runs on the
main thread for every link, and each regex is recompiled on every match.
Start: `Matcher.matches` in `Sources/GantryCore/Router.swift`.
Done: compiled patterns are reused, and a pathological pattern cannot block
link handling for more than a moment (a length cap on the matched text, a
time budget, or matching off the main thread), with a test.

### SY-15 Bundle identifiers are compared case-sensitively

Found by code review. LaunchServices resolves bundle identifiers without
regard to case, but the code compares them exactly. A hand-edited target
`com.google.chrome` loses its profile silently, and a target spelled
`NET.VHATA.GANTRY` passes the self-check, so the app can send a link to
itself. "Other App…" also accepts Gantry as a target.
Start: `Launcher.open`, `supportsProfiles` and `ownBundleID` in
`Sources/Gantry/Browsers.swift`.
Done: identifiers are compared case-insensitively everywhere, Gantry can never
be its own target, and choosing it in Settings is refused.

### SY-16 Rules never see tracking parameters, but "Try a link" does

Found by code review, demonstrated. Tracking parameters are stripped before
rules run, so a rule on `utm_source=newsletter` never matches a real link,
while the tester in Settings reports that it does.
Start: `route` in `Sources/Gantry/AppDelegate.swift` and `testVerdict` in
`Sources/Gantry/SettingsView.swift`.
Done: the tester and real routing agree, the README says which form of the
link rules see, and a test pins the order.

### SY-17 Pages handed off from another device are ignored

Found by code review, not demonstrated. The default browser receives a page
continued from a phone or another Mac as an `NSUserActivityTypeBrowsingWeb`
activity, not as a link event, and nothing handles it.
Start: `application(_:continue:restorationHandler:)` in
`Sources/Gantry/AppDelegate.swift`; `Info.plist` may need
`NSUserActivityTypes`.
Done: continuing a web page from another device routes it like any link, or
the limitation is confirmed and documented.

### SY-18 Pattern edge cases disagree with the README

Found by code review, each demonstrated.
- "URL starts with `https://example.com`" also matches
  `https://example.com.evil.net/` and `https://example.com@evil.net/`.
- A domain pattern pasted with a port, user or query (`github.com:443`) never
  matches. A trailing-dot host (`github.com.`) and an internationalised domain
  typed in Unicode do not match either.
- Wildcard `example.com/*` and prefix `https://example.com/` miss
  `https://example.com`. A wildcard with a path misses URLs that carry a port
  or user. A wildcard containing `://` in its query can never match.
- "URL contains" does not match across percent-encoding.
- The rule editor checks only regex syntax, and without the case-insensitive
  option used when matching.
Start: `Matcher` in `Sources/GantryCore/Router.swift`.
Done: each case either behaves as the README says or the README says
otherwise, with tests.

### SY-19 Settings and the file on disk can disagree

Found by code review, reasoned.
- Saving the rule editor after the file changed on disk overwrites the outside
  edit to that rule, or re-adds a rule deleted on disk.
- Rules with duplicate ids load, and edits then land on the first one.
- Switching off an app that was added by hand removes it from the list, with
  no way to switch it back on.
- After settings are copied from Switchyard, Settings does not open, so
  nothing prompts the user to make Gantry the default browser.
Start: `RulesTab` and `RuleEditor` in `Sources/Gantry/SettingsView.swift`;
`AppState`.
Done: each case is handled or deliberately documented.

### SY-20 Gaps in the check gate and the install script

Found by code review, read from the scripts.
- Warnings are errors only for the debug build of the app, not for test code
  or the release build.
- `scripts/test.sh` passes if a single test runs, so deleting most tests goes
  unnoticed.
- `scripts/build-app.sh install` kills every process named Gantry, including
  scratch test runs, does not wait for the old one to exit, and removes the
  installed app before copying the new one, so a failed copy leaves no default
  browser.
- `scripts/check-bundle.sh` does not check `LSUIElement` or the document role.
Start: the scripts named above.
Done: each gap is closed or recorded here as accepted.

### SY-21 WhatsApp links open in a browser

`wa.me/<number>` and `api.whatsapp.com/send?phone=<number>` links open a web
page that then asks to open WhatsApp. They map onto
`whatsapp://send?phone=<number>`, with the optional `text` parameter carried
over.
Start: the desktop-app handoffs in `Sources/GantryCore/Handoff.swift`; add a
fifth app beside the existing four, off by default like them.
Done: with its switch on, a WhatsApp link opens the chat in the app, with tests
for the rewrite and a live check. If this makes the General tab crowded, the
handoff switches move to their own section.
