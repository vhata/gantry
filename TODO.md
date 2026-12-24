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

### GAN-30 Saving replaces a setting whose value this build cannot read

Left over from GAN-22, which made a save keep unknown keys, unknown action
types and rules that could not be read.
- A top-level setting with a value this build cannot read (`promptModifier`
  with a key it does not know, `pickerOrder` or `rules` that is not a list, a
  `defaultAction` of type `open` without a `bundleID`) loads as its default,
  and the next save writes the default over it.
- An entry of `pickerOverrides` or `handoffs` that is not true or false is
  ignored, and the next save writes the file without it.
- The problem sentences in `Config.init(from:)` say a rule "was skipped";
  they could say it was kept. The alert built from them
  (`partlyReadNotice` in `Sources/Gantry/AppState.swift`) has to change with
  this entry, since it says a setting that could not be read is replaced.
Start: `read` and `readSwitches` in `Config.init(from:)` in
`Sources/GantryCore/Models.swift`. `ActionAsRead` shows the shape: keep the
JSON beside the value it was read as, and write the JSON back for as long as
the setting still has that value.
Done: loading and saving a file whose settings a newer build wrote leaves
their values as they were, with tests, and the alert says what is kept.

### GAN-31 The release has never been run on an Intel Mac

`scripts/build-app.sh` builds a universal app, and `check-bundle.sh` checks
that the executable holds an x86_64 slice with the right minimum macOS and a
valid signature. The x86_64 half has been run once under Rosetta, on
2026-12-23: the app unpacked from `build/Gantry-1.0-universal.zip`, started
with `arch -x86_64` against scratch settings, read its `config.json`, took a
link, removed its tracking parameter and showed the picker. That exercises the
Intel code but not an Intel Mac, where the processor, the graphics and
possibly the macOS version differ. The unit tests still cannot be run for
x86_64 (see AGENTS.md, "Before committing").
Start: on an Intel Mac, open the app from a downloaded release zip, make it
the default browser and send it a link.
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

### GAN-28 A wildcard that starts with `*` can match in the path of another site

`*` matches any run of characters, `/` included, and a pattern with a path is
matched against the whole link. So `*.example.com/*` matches
`https://evil.net/x.example.com/` and `https://evil.net/?.example.com/`: the
`*` meant for a subdomain takes in another host and the start of its path.
The README says `*` crosses `/`, but nobody writing `*.example.com/*` means
that. Left out of GAN-18 because the fix changes what existing wildcard rules
match (`*/admin/*` relies on the leading `*` covering a whole host).
Start: `Matcher.wildcardMatches` in `Sources/GantryCore/Router.swift`.
Done: a `*` in the host part of a pattern cannot cross the first `/`, `?` or
`#` of the link, patterns such as `*/admin/*` and `*` still match, and the
README says so, with tests.

### GAN-25 Source apps and the menu tick still compare bundle identifiers exactly

Left over from making target identifiers case-insensitive (`BundleID` and
`TargetKey` in `Sources/GantryCore/BundleID.swift`). Three comparisons were
outside that change:
- A rule's `sourceApps` are matched with `contains` in `Matcher.matches`, so a
  hand-edited `com.tinyspeck.slackmacgap` in another case never matches. The
  rule editor's duplicate checks on `sourceApps` are exact too.
- `Router.handoff` decides whether a link came from the app it would be handed
  to with an exact `contains` on `HandoffApp.bundleIDs`.
- The menu-bar menu ticks the default with `action == config.defaultAction`,
  so a default typed in another case has no tick. `AppState.listed(_:)`
  already gives the spelling to compare with.
Start: `Sources/GantryCore/Router.swift`, `Sources/GantryCore/Handoff.swift`,
`menuNeedsUpdate` in `Sources/Gantry/AppDelegate.swift`.
Done: each uses `BundleID` or `Target.isSame(as:)`, with tests for the two in
GantryCore, and the README line saying source apps are matched exactly goes.

### GAN-29 Tidy up after duplicate ids and hand-added apps

Left over from GAN-19.
- Rules that share an id get new ids in `AppState` each time the file is
  read, so until the next save the ids change on every reload. A rule open in
  the editor at that moment is then reported as deleted. Doing this while
  decoding, and saving straight away, would settle it.
- `Config.handAddedBundleIDs` is no longer used by the app, which lists apps
  through `HandAddedApps` instead.
Start: `Config.init(from:)` in `Sources/GantryCore/Models.swift`;
`AppState.taken(from:)`; `Sources/GantryCore/UniqueIDs.swift`.
Done: a file with duplicate ids keeps the same ids in memory across reloads,
and nothing unused is left behind.

### GAN-37 A slow regex rule writes a log line for every link

A regex rule that runs out of its time budget is treated as not matching and
logs "regex ... took longer than 50 ms on a link". It does so on every link
that reaches the rule, so one bad rule fills the log on a busy day. In a
scratch run on 2026-12-23 one link produced the line twice; why was not
looked into.
Start: the `.overBudget` case in `RegexSearch` in
`Sources/GantryCore/RegexMatching.swift`.
Done: a pattern that runs out of time is logged once per launch, with a test,
and the reason one link logged twice is found and either fixed or written
down.
