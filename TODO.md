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

Nothing is blocked.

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

### GAN-42 The rule editor's regex placeholder is an expression that does not pin its host

The grey example in an empty Regex field is `^https://[^/]+\.corp\.example\.com/`
(`MatchKind.placeholder` in `Sources/GantryCore/Models.swift`). Checked on
2026-12-23 for the same shape: `^https://[^/]+\.corp\.acme\.io/` matches
`https://evil.net?x.corp.acme.io/`. The README's example was replaced with
`^https://([a-z0-9.-]+\.)?corp\.acme\.io(:\d+)?([/?#]|$)`, which is pinned in
`RegexHostPinningTests`. Not checked: whether an expression that long fits the
field in the rule editor, which is 600 points wide less the kind picker.
Start: `MatchKind.placeholder`; run a build from `build/` against scratch
settings and look at the field.
Done: the placeholder is an expression no link to another host matches, with a
test that holds it, and it is readable in the field.
