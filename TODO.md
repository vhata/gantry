# Open work

Follow-ups, bugs and deferred pieces found during other work.

Each entry has an id, what it is, a starting point, and what finished looks
like. Entries that cannot be started yet carry a `Blocked by:` line naming what
would unblock them. Ids were `SY-n` while the app was called Switchyard; the
numbering carries on from there, so `SY-8` in an old commit and `GAN-8` are the
same sequence.

**If you are an agent working here:** before you stop to ask a question, check
whether it belongs in this file instead. Write the entry with its `Blocked by:`
line, then pick something from **Ready** and carry on. Move an entry to Ready
the moment nothing blocks it. Delete it when it lands, naming the id in the
commit message.

## Blocked

### GAN-17 Continuing a page from another device has never been tried

The handler exists: `Info.plist` claims `NSUserActivityTypeBrowsingWeb` and
`application(_:continue:restorationHandler:)` in
`Sources/Gantry/AppDelegate.swift` routes the page's address like a link with
no source app. It follows Apple's Handoff guide and what Safari, Chrome and
Firefox declare, but no page has been handed to it. Unknown in particular:
whether macOS offers pages to an ad-hoc signed default browser.
Blocked by: needs a second device signed in to the owner's Apple account, with
Handoff switched on at both ends.
Start: install a build that has the handler and keep Gantry as the default
browser. Open a web page in Safari on the phone. On the Mac, click the Handoff
icon that appears at the end of the Dock (or in the Cmd-Tab switcher).
Done: the page opens through Gantry (the rule's browser, or the picker) and
this entry is deleted; or it does not (Safari opens it, or nothing does), and
then the README sentence on continuing a page and the AGENTS.md line are
corrected to say so, with whatever
`log show --last 5m --predicate 'process == "Gantry"'` recorded.

## Ready

### GAN-10 Publish the first downloadable release

No release has been published, so the README's Download section points at an
empty Releases page. Everything short of publishing exists:
`scripts/package.sh` produces the zip and verifies it, and AGENTS.md
("Cutting a release") says what to attach. Creating the tag and the GitHub
release is the owner's action, not an agent's.
Start: on a clean `main`, run `./scripts/package.sh`, then create release
`v<version>` on GitHub with the zip attached and its SHA-256 in the notes.
Download that zip in a browser and follow the README's first-launch steps on
it: they were written from the strings macOS 27 ships and have not been
exercised against a real quarantined download.
Done: a release has a downloadable build, and the README's first-launch
steps match what macOS shows for it.

### GAN-15 Bundle identifiers are compared case-sensitively

Found by code review. LaunchServices resolves bundle identifiers without
regard to case, but the code compares them exactly. A hand-edited target
`com.google.chrome` loses its profile silently, and a target spelled
`NET.VHATA.GANTRY` passes the self-check, so the app can send a link to
itself. "Other App…" also accepts Gantry as a target.
Start: `Launcher.open`, `supportsProfiles` and `ownBundleID` in
`Sources/Gantry/Browsers.swift`.
Done: identifiers are compared case-insensitively everywhere, Gantry can never
be its own target, and choosing it in Settings is refused.

### GAN-16 Rules never see tracking parameters, but "Try a link" does

Found by code review, demonstrated. Tracking parameters are stripped before
rules run, so a rule on `utm_source=newsletter` never matches a real link,
while the tester in Settings reports that it does.
Start: `route` in `Sources/Gantry/AppDelegate.swift` and `testVerdict` in
`Sources/Gantry/SettingsView.swift`.
Done: the tester and real routing agree, the README says which form of the
link rules see, and a test pins the order.

### GAN-18 Pattern edge cases disagree with the README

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

### GAN-19 Settings and the file on disk can disagree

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

### GAN-22 Saving still loses parts of config.json this build cannot read

Left over from GAN-12, which made loading tolerant and kept unknown top-level
keys across a save.
- A rule that cannot be read is skipped, and the next save writes the file
  without it. The user is told and the original is copied to
  `config.unreadable.json`, but that copy is replaced the next time a file is
  not read cleanly.
- Unknown keys inside a rule, a pattern or an action are dropped on save.
- An action `type` this build does not know loads as "ask" and is saved as
  `prompt`.
- A rule without an `id` gets a new one on every load, so the file and memory
  differ until the next save.
- A failed save is only logged.
Start: `Config.init(from:)`, `Rule` and `Action` in
`Sources/GantryCore/Models.swift`; `JSONValue` there can carry what is not
understood. Putting a skipped rule back in its old position is the hard part,
because rule order decides which rule wins.
Done: loading and saving a file written by a newer build leaves everything
this build did not understand as it was, with tests.

### GAN-31 The Intel half of the release has never been run

`scripts/build-app.sh` builds a universal app, and `check-bundle.sh` checks
that the executable holds an x86_64 slice with the right minimum macOS and a
valid signature. Those are all static checks made on Apple silicon. The
x86_64 code itself has not been executed: the unit tests cannot be run for
x86_64 here (see AGENTS.md, "Before committing"), and launching the app under
Rosetta shows its windows on the owner's screen.
Start: on an Intel Mac, or with the owner's agreement under
`arch -x86_64` with `GANTRY_CONFIG_DIR` set to an empty directory, open the
app from a packaged zip, make it the default browser and send it a link.
Done: the README can say the download was tried on an Intel Mac, or a bug
found there has its own entry.

### GAN-24 Most log lines cannot be read in the system log

The unified log records `NSLog` output as `<private>`. Only the dropped-link
lines in `AppDelegate.swift` use `os.Logger`; every other line (config reload
and save failures, handoff launch failures, a regex that ran out of time,
set-default failures) is invisible in Console and `log show`. A handoff whose
app was found but failed to launch is also still only logged, not offered
again. Several of those calls build the NSLog format string by interpolation,
so a `%` in an error message is read as a format specifier.
Start: `grep -rn NSLog Sources/`; move the `log` helper out of
`AppDelegate.swift` so both targets can use it (GantryCore imports only
Foundation, so it needs a hook the app sets).
Done: no `NSLog` remains, each line is readable with `log show`, and no link
or file content is logged that should not be.
