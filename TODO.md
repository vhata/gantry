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
