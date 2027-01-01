# Developing Gantry

Gantry is a macOS menu-bar app that registers as the default browser and
forwards each link to another browser, by rule or by asking. The copy in
`/Applications` is usually the owner's live default browser, so a broken build
there breaks every link they click. Build and try changes from `build/` first.

Read [README.md](README.md) for what the app does and how rules match. Follow
[TODO.md](TODO.md) for ready and blocked work. When an item lands, remove it
and include its ID in the commit message.

## Keep routing logic out of the app target

- `Sources/GantryCore` holds everything that decides where a link goes:
  the models, the matcher, the router and the URL cleaner. It imports only
  Foundation and is covered by `Tests/GantryCoreTests`. New matching or
  routing behaviour goes here, with tests.
- `Sources/Gantry` is the AppKit and SwiftUI shell: receiving links,
  finding browsers, launching them, the picker and Settings. It has no tests,
  so keep decisions out of it.
- `Config` is the on-disk format in
  `~/Library/Application Support/Gantry/config.json`. Existing files must
  keep loading: add fields with defaults in `Config.init(from:)` and never
  rename or repurpose one.
- A save must write back what a load did not understand, because the file may
  come from a newer build: unknown keys (`Config.unknownKeys`, `RuleExtras`),
  actions of an unknown `type` (`ActionAsRead`), rules that could not be
  read (`Config.unreadRules`, put back in place by `Config.rulesForSaving`)
  and settings whose value could not be read (`Config.unreadSettings`, and
  `Config.defaultActionAsRead` for `defaultAction`).
  All of it counts in `==`, so that an outside edit to it is taken up and not
  overwritten. A file this build understands in full must still save
  byte for byte as before; `ConfigRoundTripTests` pins both.
- A setting that could not be read is kept as the file's JSON beside the
  default it loaded as (`AsRead`), and the JSON is written while the setting
  still equals that default. Nothing clears it when the setting changes, so
  a setting changed and then put back to its default is written as the
  file's JSON again. A new top-level setting needs the same treatment: read
  it with `read` in `Config.init(from:)` and write it with `SettingOnDisk`.
- The app replaces rules and patterns wholesale (the rule editor rebuilds each
  pattern from its id, kind and value), so carried-over data that hangs off a
  pattern is kept by the rule, keyed by pattern id, where a rebuild cannot
  drop it.
- A wildcard pattern with a path is cut into scheme, login, host with port, and
  the rest (`URLText`), and so is the link; a `*` stays in the piece it is
  written in (`Matcher.wildcardMatches` lists the two exceptions). Foundation
  shapes what the link's text can hold: `URL(string:)` percent-encodes every
  `@` of the host part but the last and a `\` in the login, refuses a `\` in
  the host, and `URL.host` comes back percent-decoded (`TODO.md`, GAN-41).
- Regex patterns match the whole URL including its scheme. Velja matches
  without the scheme, so patterns copied from it need `^` rewritten to
  `^https?://(www\.)?`. That alone does not tie the pattern to the site:
  `^https?://(www\.)?example\.com` matches `https://example.com@evil.net/`.
  The host must also be closed with `(:\d+)?([/?#]|$)`. A bare `:` in that
  class is wrong, since `example.com:x@evil.net` has one.
- `Matcher.problem(with:)` is for a pattern that can never match and stops the
  rule editor saving. `Matcher.advice(for:)` is for a pattern that works but
  matches more than it looks like, and never stops a save. Its one case
  (`RegexHostPin`) reads only a few plain shapes and then tries the expression
  against a link to another site, so it reports only what it has seen match.
  Keep it that way: no advice is better than wrong advice.
  `RegexHostPinningTests` also holds the README's regex example.

## Platform rules that are easy to get wrong

- Launch browsers through `NSWorkspace`, never as a child `Process`. A browser
  started as our child has its camera, microphone and other permission prompts
  attributed to Gantry.
- Links arrive through the `kAEGetURL` Apple Event handler registered in
  `applicationWillFinishLaunching`. That is what exposes the sending app;
  `application(_:open:)` only sees local files.
- A page continued from another device (Handoff) is not a link event. It
  comes as an `NSUserActivity` of type `NSUserActivityTypeBrowsingWeb` to
  `application(_:continue:restorationHandler:)`, with the address in
  `webpageURL`, and Apple's Handoff guide says the default browser gets it
  only if `Info.plist` lists that type under `NSUserActivityTypes`. Tried on
  2026-12-23 from Safari on a second Mac: the Dock showed a Handoff item named
  Gantry (subrole `AXHandoffDockItem`), and clicking it opened the page in the
  browser the owner's settings chose. Being ad-hoc signed did not matter. Nothing local
  can stand in for a second device: `open <url>` sends the link event.
- To try Handoff again: both devices need the same Apple account, and a Mac
  that has just signed in may need Handoff switched off and on before the other
  sees it. The sending device advertises a page only while someone is using
  it; a page opened there over ssh is not offered. The Dock item lasts about
  15 seconds after the sender goes idle.
- Registering for http and https does not make an app a browser. Terminals,
  automation tools and other link routers register too, and also declare HTML
  document support. Browsers are told apart by declaring the `file` URL scheme
  (`AppClassifier`). A browser that fails that test can be added by hand in
  the Browsers tab.
- If Browsers lists only the generic app for a Chromium browser with multiple
  profiles, check the installed Gantry process's access to `Local State`.
  On macOS 27.3.1 the kernel logged `Gantry for AppProtection` and a denial
  for Chrome's file even though the same catalog code run from Terminal
  read both profiles. `BrowserProfiles.read` distinguishes denied reads from
  missing or malformed files. Only a denial offers **Fix Access…**. Check
  System Settings → Privacy & Security → Files & Folders → Gantry for access
  to the browser's data. Picker switches cannot restore missing catalog rows.
- If that switch is on but access still fails after an update, check the
  `tccd` info log for the same request. On macOS 27.3.1 it recorded Allowed,
  then rejected the installed build against a different `cdhash` with
  status `-67050`. Compare with `codesign -d -r- /Applications/Gantry.app`.
  An ad-hoc build's identity can change even with the same bundle ID.
  A targeted reset (`tccutil reset SystemPolicyAppDataDetailed net.vhata.gantry`)
  clears Gantry's access decisions for all other apps' data. Get permission
  first. It does not grant access. The owner confirmed recovery with this
  reset, a scan to register the installed build's request, allowing the
  browser in Files & Folders and another scan. Keep the in-app reset behind
  confirmation and unavailable in `GANTRY_CONFIG_DIR` runs.
- Discord, Spotify, Music, the App Store and WhatsApp do not claim their web
  domains as universal links on macOS (no `applinks:` entry in their
  signatures), so
  handing them an https link does nothing useful. `HandoffRewriter` turns the
  link into the app's own scheme first. Discord's client reads only the path
  of a `discord:` URL; Spotify wants `spotify:<kind>:<id>`, not
  `spotify://`. WhatsApp for Mac is `net.whatsapp.WhatsApp` and registers
  `whatsapp:`; only `whatsapp://send?phone=…&text=…` is mapped.
- `NSLog` lines are recorded in the unified log as `<private>`, so `log show`
  and Console cannot read them. `os.Logger` with `privacy: .public` is
  readable there but writes nothing to stderr. So every line goes through
  `log` in `Sources/Gantry/Log.swift`, which does both: the system log
  always, and stderr unless that is `/dev/null` (as it is when the system
  starts the app). GantryCore cannot import `os`; it calls `CoreLog.write`,
  which `main.swift` points at `log` before anything else runs and which
  goes to stderr in tests. `scripts/check-logging.sh` fails the gate on any
  `NSLog` under `Sources/`.
- Log lines are public and outlive the link. A link in one goes through
  `IncomingLink.forLog` first, so its query string, fragment and login stay
  out. Do not quote values from `config.json`; name the setting or the rule
  instead. The README has the `log show` command that lists them.
- `URL.host` is percent-decoded and has an IPv6 address's brackets removed:
  for `https://evil.net%2F.example.com/` it is `evil.net/.example.com`, while
  `absoluteString` keeps the `%2F`. The brackets come off whatever is in them:
  `URL(string:)` accepts `http://[example.com]/`, `[127.0.0.1]`, `[]` and
  `[v1.fe80::a+en1]`, and gives `example.com` as the first one's host. Never
  decide which site a link is on from `url.host` alone; ask
  `URLText(url.absoluteString).hostNamesNoSite` first, as
  `Matcher.domainMatches`, `Matcher.wildcardMatches` and `HandoffRewriter` do.
  It is `hostHoldsEscape`, which lets through percent-encoded UTF-8 letters
  (`b%C3%BCcher.de`) and an IPv6 zone (`[fe80::1%25en0]`), or
  `hostMisusesBrackets`, which lets through only an IPv6 address in brackets.
  Both read the link's text, because parsing differs between macOS versions.
  Seen on macOS 27 only; macOS 13 is unchecked.
- `URL(string:)` percent-encodes a `%` inside brackets unless it starts `%25`:
  `http://[b%C3%BCcher.de]/` comes back as `http://[b%25C3%25BCcher.de]/`, and
  `[fe80::1%en0]` as `[fe80::1%25en0]`. Text with a bracket that is unbalanced
  or not at both ends of the host (`[example.com`, `[::1].example.com`,
  `[example.com]evil.net`) makes no URL at all on macOS 27.
- A function with a defaulted parameter is no longer usable as a plain
  function reference (`url.host.map(URLText.canonicalHost)` stops compiling),
  and the pinned copies of old matchers in the tests use such references. Add
  a second function instead of a parameter.
- LaunchServices looks a bundle identifier up without regard to case, so
  `NET.VHATA.GANTRY` in a hand-edited config launches us. Compare identifiers
  with `BundleID` and `Target.key`s with `TargetKey` (GantryCore), never `==`
  or a plain dictionary lookup, and keep the spelling that was saved.
- The app was called Switchyard until December 2026. Its settings lived in
  `~/Library/Application Support/Switchyard/`; `AppState` copies them to the
  new location on first launch. Keep that migration until old installs are
  gone.
- The bundle identifier is `net.vhata.gantry`. Changing it makes every
  installed copy lose its default-browser registration and login item.
- The app is ad-hoc signed by `scripts/build-app.sh`. There is no notarized
  build, and there will not be one: see [Cutting a release](#cutting-a-release).

## Working on a machine where it is installed

- The app reloads `config.json` when it changes on disk, so an edit takes
  effect without a restart. An edit that does not parse is ignored, and the
  next settings change in the app overwrites it. A rule or setting that cannot
  be read is not used, stays in the file, and the rest loads. Either way the
  app shows an alert (a modal one, on the owner's screen) and copies the file
  to `config.unreadable.json`.
- `Config.init(from:)` does not throw for a bad value; it reports through
  `Config.load(from:)`. File reading and writing is `ConfigFile` in
  GantryCore, so it has tests. `URL.resolvingSymlinksInPath` leaves a symlink
  whose target does not exist unresolved, which is why `ConfigFile.write`
  follows links itself.
- Run a build against scratch settings with
  `GANTRY_CONFIG_DIR=/some/empty/dir build/Gantry.app/Contents/MacOS/Gantry`.
  It still opens the Settings window and a menu-bar icon on the owner's screen.
  Such a run ignores the old Switchyard settings. To try the copy from them,
  also set `GANTRY_LEGACY_CONFIG_DIR` to a scratch directory holding a
  `config.json`.
- Do not quit or replace the owner's running instance unless asked.
  `scripts/build-app.sh install` does both. It stops only the instance
  running from `/Applications/Gantry.app`, so a build started from `build/`
  survives it, and it swaps the new copy in only after the copy has succeeded
  and the old instance has exited.
- Never try the install logic against `/Applications`.
  `scripts/test-install.sh` runs `scripts/install-app.sh` against scratch
  directories with stand-in bundles (`GANTRY_INSTALL_DIR` chooses the
  directory); extend that instead.
- Sending a test link through the app opens a real tab in a real browser.
  Use `GANTRY_CONFIG_DIR` for test runs so the owner's settings are not
  touched.
- To see the UI, run a build against scratch settings and capture its windows.
  `scripts/ui-probe.swift` lists a process's windows and delivers a link to
  that process only; `open <url>` would go to the installed copy instead.
  `scripts/screenshots.sh` shows the whole sequence, including clicking a
  Settings tab through System Events addressed by process id. The shell needs
  Screen Recording and Accessibility permission. If you could not see the
  window, say the UI is unverified rather than guessing.
- The README pictures come from `scripts/screenshots.sh` and the made-up rules
  in `docs/demo-config.json`. Never capture the owner's real settings: their
  rules name the sites and tools they use. Rerun the script when the picker or
  the Rules tab changes.
- For desktop handoff tests with stand-in apps, use an isolated guest without
  the real clients. On macOS 27.3.1, `lsregister` listed stand-ins under
  `/private/tmp` but `NSWorkspace.urlForApplication(withBundleIdentifier:)`
  did not find them there. Registering them in a scratch folder under the
  guest home worked. Check the resolved paths before sending a synthetic
  link and unregister the stand-ins when finished.

## Before committing

Run `./scripts/check.sh` from the repository root. It must pass. It stops at
the first failing step and names it:

1. `shellcheck` over `scripts/` (install it with `brew install shellcheck`;
   a missing tool fails the gate rather than skipping the step)
2. no `NSLog` calls under `Sources/` (`scripts/check-logging.sh`)
3. Swift formatting (`scripts/format.sh --check`; run `scripts/format.sh` to
   fix it)
4. a debug build with compiler warnings treated as errors
5. the unit tests, with warnings in test code treated as errors, and a
   minimum number of tests that must run
6. the install script, tried against scratch directories
   (`scripts/test-install.sh`)
7. the release app bundle, built once for arm64 and once for x86_64 and
   joined, with warnings treated as errors in both
8. the bundle's contents: identifier, URL schemes, the HTML document type and
   its viewer role, `LSUIElement`, executable, an arm64 and an x86_64 slice
   that each start on the macOS in `LSMinimumSystemVersion`, icon and
   signature

On every pull request and push to `main`, [Linux CI](.github/workflows/ci.yml)
runs `./scripts/check.sh --portable`. This runs steps 1–3 and builds only
`GantryCore` with warnings treated as errors. Always run the full
`./scripts/check.sh` locally on macOS before committing. Include its result
in the PR description. The app uses AppKit, the tests exercise macOS
Foundation behavior, and the install tests rely on macOS process paths.

- To run only the tests, use `scripts/test.sh` rather than `swift test`. With
  only the Command Line Tools installed, Swift Testing is not on the default
  search path and the script supplies it. There is no Xcode project and
  `xcodebuild` is not required.
- A run that collects no tests fails. Never delete, skip or loosen a test to
  get a change through; report the failure instead.
- `scripts/minimum-test-count` holds the fewest tests a full run may collect,
  so that losing a file of tests fails the gate. `test.sh` says when the count
  has grown past it; raise the number to the new count in the change that
  adds the tests. Lower it only in a change that removes tests on purpose and
  says why. A parameterised test counts once, and a run with extra arguments
  (such as `--filter`) is not held to the minimum.
- Warnings are errors in the gate, not in everyday builds: `test.sh` always
  passes `-warnings-as-errors`, and `check.sh` sets
  `GANTRY_WARNINGS_AS_ERRORS=1` for `build-app.sh`. A plain
  `scripts/build-app.sh` or `install` still builds with warnings, so a new
  toolchain's deprecation warning cannot stop the owner installing a fix.
- `build-app.sh` makes the universal executable by running
  `swift build -c release --arch <arch> --scratch-path .build/<arch>` twice
  and joining the results with `lipo`. Keep the scratch paths separate:
  Swift 6.4's Swift Build puts both in `out/Products/Release/Gantry` under
  the scratch path, so a shared path loses the first slice. Naming both
  architectures in one `swift build` is quicker but hands the build to
  `xcbuild`, which is part of Xcode: with only the Command Line Tools it
  fails with "xcbuild executable ... does not exist". Building from source
  must keep working without Xcode, so do not switch to it.
- The x86_64 slice is checked but never run. `swift test --arch x86_64`
  builds the tests and then cannot load them, even under Rosetta, because
  SwiftPM's test helper stays arm64. Launching the app under `arch -x86_64`
  would put its windows on the owner's screen. Say so in validation rather
  than claiming the Intel half was exercised.
- Formatting is whatever `swift-format` produces with the settings in
  `.swift-format`. Do not hand-align code or argue with it; change the
  configuration in its own commit if the style should change. The formatter
  version follows the Swift toolchain, so a newer toolchain can disagree with
  CI's. If the two differ, CI's verdict stands.
- A new kind of check goes in its own script under `scripts/` and is added to
  `check.sh`. Put shared checks before the portable exit so the workflow
  stays a thin caller.
- `check.sh` cannot see the UI. Anything visual is checked by running the app
  from `build/`, or reported as unchecked.

## Pull requests

- One change does one thing. Something separately shippable that turns up on
  the way becomes a `TODO.md` entry, not an extra commit.
- Work happens on a branch. Documentation and notes about how the project is
  run (this file, the README, adding or re-sorting `TODO.md` entries) need no
  pull request and may go straight to `main`. Removing a `TODO.md` entry
  happens in the change that does the work.
- Pull requests are squash-merged, so the description becomes the commit
  message. Follow [the template](.github/pull_request_template.md): why, what
  changed, validation. Write it for a `git log` reader and rewrite it whole
  when the change is revised, rather than appending.
- Validation lists the commands actually run and their results, a before and
  after for behaviour changes, and what was not checked and why.
- Keep each commit on the branch building. The executable target cannot link
  until all of its files exist, so changes that span several app files land
  together.
- Stacked pull requests cost more than they look. Squash-merging the parent
  makes the child conflict whenever both touch neighbouring lines, which every
  change that removes a `TODO.md` entry does, so each child needs a rebase and
  a fresh CI run. Before the parent's branch is deleted, retarget the child to
  `main` (`gh pr edit <n> --base main`); otherwise GitHub closes the child and
  it cannot be reopened. Prefer independent branches unless the changes truly
  depend on each other.
- Merging, force-pushing and changing repository settings are the owner's.
  Commit messages carry no `Co-Authored-By` trailer.

## Cutting a release

- The version is `CFBundleShortVersionString` in `Resources/Info.plist` and
  nowhere else. Raise it, and `CFBundleVersion` with it, in the change that
  precedes a release.
- `./scripts/package.sh` builds the app and writes
  `build/Gantry-<version>-universal.zip`, then unpacks that zip and checks the
  copy inside: same contents as `build/Gantry.app`, which has passed
  `check-bundle.sh`, and a signature that verifies. It prints the path and the
  SHA-256. Run it from a clean checkout of `main`; it warns when the tree has
  uncommitted changes.
- The zip is the only file to attach. Put the SHA-256 in the release notes;
  the README tells people to compare it.
- Creating the tag (`v<version>`) and the GitHub release, and uploading the
  zip, are the owner's. `package.sh` publishes nothing, and an agent stops
  once the zip exists.
- The app in the zip is universal: one executable with an arm64 and an x86_64
  slice, the same whichever Mac packaged it. `check-bundle.sh` fails a bundle
  that lacks either, so `package.sh` cannot produce a single-architecture
  zip. The x86_64 slice was run once under Rosetta, on 2026-12-23, from the
  unpacked 1.0 zip with `arch -x86_64` against scratch settings: it read its
  config, took a link, removed a tracking parameter and showed the picker.
  Nobody has run it on an Intel Mac, the owner has none, and the README says
  so. Do not claim more than that.
- A downloaded copy is quarantined and, being ad-hoc signed, is refused on
  first launch. The README's Download section gives the way round it. A zip
  made and unpacked on the same Mac is not quarantined, so that refusal cannot
  be reproduced by unpacking `build/*.zip` locally; `spctl --assess` rejects
  the app either way.

## Keeping this current

When you learn something that cost you more than a few minutes to work out — a
workaround, a platform quirk, an assumption that turned out wrong — write it
into this file before you finish, under the heading it belongs to. The next
session starts where you stopped, not where you started.

Update the README when rule matching or the settings change.
