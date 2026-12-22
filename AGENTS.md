# Developing Switchyard

Switchyard is a macOS menu-bar app that registers as the default browser and
forwards each link to another browser, by rule or by asking. The copy in
`/Applications` is usually the owner's live default browser, so a broken build
there breaks every link they click. Build and try changes from `build/` first.

Read [README.md](README.md) for what the app does and how rules match. Follow
[TODO.md](TODO.md) for ready and blocked work. When an item lands, remove it
and include its ID in the commit message.

## Keep routing logic out of the app target

- `Sources/SwitchyardCore` holds everything that decides where a link goes:
  the models, the matcher, the router and the URL cleaner. It imports only
  Foundation and is covered by `Tests/SwitchyardCoreTests`. New matching or
  routing behaviour goes here, with tests.
- `Sources/Switchyard` is the AppKit and SwiftUI shell: receiving links,
  finding browsers, launching them, the picker and Settings. It has no tests,
  so keep decisions out of it.
- `Config` is the on-disk format in
  `~/Library/Application Support/Switchyard/config.json`. Existing files must
  keep loading: add fields with defaults in `Config.init(from:)` and never
  rename or repurpose one.
- Regex patterns match the whole URL including its scheme. Velja matches
  without the scheme, so patterns copied from it need `^` rewritten to
  `^https?://(www\.)?`.

## Platform rules that are easy to get wrong

- Launch browsers through `NSWorkspace`, never as a child `Process`. A browser
  started as our child has its camera, microphone and other permission prompts
  attributed to Switchyard.
- Links arrive through the `kAEGetURL` Apple Event handler registered in
  `applicationWillFinishLaunching`. That is what exposes the sending app;
  `application(_:open:)` only sees local files.
- The bundle identifier is `net.vhata.switchyard`. Changing it makes every
  installed copy lose its default-browser registration and login item.
- The app is ad-hoc signed by `scripts/build-app.sh`. There is no notarized
  build.

## Working on a machine where it is installed

- The running app keeps its config in memory and rewrites the file on the next
  settings change. After editing `config.json` by hand, the owner has to quit
  and reopen Switchyard before touching Settings, or the edit is lost.
- Do not quit or replace the owner's running instance unless asked.
  `scripts/build-app.sh install` does both.
- Sending a test link through the app opens a real tab in a real browser.
  Launching a fresh build with no config writes a first-run `config.json`;
  remove it afterwards if it was only a test.
- Screen capture needs a permission that agent shells usually lack. If you
  could not see the window, say the UI is unverified rather than guessing.

## Before committing

Run `./scripts/test.sh` and `./scripts/build-app.sh` from the repository root.
Both must pass. Use `scripts/test.sh` rather than `swift test`: with only the
Command Line Tools installed, Swift Testing is not on the default search path
and the script supplies it. There is no Xcode project and `xcodebuild` is not
required.

Keep each commit building. The executable target cannot link until all of its
files exist, so changes that span several app files land together.

## Keeping this current

When you learn something that cost you more than a few minutes to work out — a
workaround, a platform quirk, an assumption that turned out wrong — write it
into this file before you finish, under the heading it belongs to. The next
session starts where you stopped, not where you started.

Update the README when rule matching or the settings change.
