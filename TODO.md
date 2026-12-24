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

### GAN-43 A name in brackets is read as a host

`URL(string: "http://[example.com]/")!.host` is `example.com`: Foundation takes
anything between brackets as the host and `URL.host` drops the brackets, as
does `URLText.canonicalHost`. Checked on 2026-12-23 (macOS 27.3.1): the Domain
pattern `example.com` matches `http://[example.com]/` and
`http://[a.example.com]/`, the Wildcard pattern `*.example.com` matches the
second, and `HandoffRewriter` hands `https://[discord.com]/channels/1/2` to
Discord. Brackets are for IPv6 addresses only, so no such link reaches a site.
Not checked: what each browser does with one (expected: refuses it).
Start: `URLText.hostHoldsEscape` in `Sources/GantryCore/URLText.swift`, which
already tells an IPv6 address with a zone from other bracketed text, and its
three callers (`Matcher.domainMatches`, `Matcher.wildcardMatches`,
`HandoffRewriter.handoff`).
Done: a bracketed host that is not an IPv6 address matches no Domain pattern
and no host-only Wildcard pattern for a name and gets no handoff, with tests
and a grid of the pairs that changed; `[::1]` and `[fe80::1%25en0]` match as
before.
