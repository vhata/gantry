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

### GAN-40 A regex rule can be passed by a link that only spells its site

Regex patterns see the link as text and nothing tells the host from the rest,
so an expression that looks tied to a site matches links to another one.
Checked on 2026-12-23: `^https://example\.com` and the form AGENTS.md gives
for patterns copied from Velja, `^https?://(www\.)?example\.com`, both match
`https://example.com@evil.net/`, whose host is `evil.net`. The README's own
example, `^https://[^/]+\.corp\.acme\.io/`, does not match
`https://x.corp.acme.io@evil.net/` but does match
`https://evil.net?x.corp.acme.io/` and `https://evil.net#x.corp.acme.io/`,
because `[^/]+` runs past `?` and `#`. Domain patterns are not affected by a
user name: they compare `url.host` (`domainPatternsDoNotSeeTheLogin`).
Start: `case .regex` in `Matcher.matches` in `Sources/GantryCore/Router.swift`
and the Regex lines of the README. Decide between documenting it (a safer
example such as `^https://([^/?#@]+\.)?corp\.acme\.io(:\d+)?([/?#]|$)`, and a
sentence on `@`, `?` and `#`), a warning in the rule editor
(`Matcher.problem`), or both. The matcher cannot fix an expression it is given.
Done: the README's regex example cannot be passed by a link to another host,
and the README says what a regex must do to pin the host.

### GAN-41 A percent-encoded `/`, `?`, `#`, `@` or `\` in a link's host fools host matching

`URL.host` returns the host percent-decoded, so
`URL(string: "https://evil.net%2F.example.com/a")!.host` is
`evil.net/.example.com`. Checked on 2026-12-23: the Domain pattern
`example.com` and the Wildcard patterns `*.example.com` and
`*.example.com/*` all match that link, and Domain matches the same link with
`%5C`, `%40`, `%3F` or `%23` in place of `%2F`. No such host can exist in DNS.
Not checked: what each browser does when handed such a link (it is expected to
refuse it, which would make this a rule choosing the browser that shows an
error, not a way to reach a site).
Start: `Matcher.domainMatches` and the host-only branch of
`Matcher.wildcardMatches` in `Sources/GantryCore/Router.swift`, which read
`url.host`; `URLText` for the host as the link's text has it.
Done: a link whose host holds a percent-encoded character that would end the
host matches no Domain or host Wildcard pattern for another site, with tests;
or the entry is deleted with a note of what browsers do with such links.
