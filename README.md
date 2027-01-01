<h1 align="center">
  <img src="docs/images/gantry.png" width="80" alt=""><br>
  Gantry
</h1>

Gantry is a macOS menu-bar app that acts as your default browser. Set rules to open links
in a particular browser or profile, or choose one from a picker at your mouse pointer.
For example, Gantry can open GitHub links from Slack in Chrome and ask you which browser
to use for all other GitHub links.

<p align="center">
  <img src="docs/images/picker.png" width="320" alt="The picker offering four browsers for a github.com link">
</p>

<p align="center">
  <img src="docs/images/rules.png" width="640" alt="The Rules tab in Settings, listing seven rules and where each sends its links">
</p>

## Install

### Download

Builds are published on the [Releases page](https://github.com/vhata/gantry/releases) as
`Gantry-<version>-universal.zip`. The one download is built for Apple silicon and Intel Macs.
The Intel half has been run under Rosetta but not on an Intel Mac; if it misbehaves on one,
please open an issue. If nothing is listed there, build from source instead. Unzip the
download and move `Gantry.app` to `/Applications`.

The app is not notarized by Apple, so macOS refuses to open a downloaded copy the first time.
Either allow it by hand:

1. Open Gantry. macOS says it could not verify the app is free of malware. Click **Done**.
2. Open System Settings, go to **Privacy & Security** and scroll down to **Security**, where
   Gantry is listed as blocked. Click **Open Anyway** and confirm with Touch ID or your
   password.

or clear the download flag in Terminal and then open it as usual:

    xattr -dr com.apple.quarantine /Applications/Gantry.app

This is needed once per downloaded copy. Each release lists the SHA-256 of its zip; compare it
with `shasum -a 256` on the file you downloaded.

### Build from source

    ./scripts/build-app.sh install

This builds `build/Gantry.app`, copies it to `/Applications`, and launches it. Needs macOS 13+
and the Swift toolchain (Command Line Tools are enough; Xcode isn't required). A copy built on
your own Mac opens without the step above.

Either way, Settings opens on first launch: click **Make Default…** and confirm the macOS
prompt.

## How a link is routed

1. If **Ask for Next Link** is on for a web link, or the "always ask" modifier key
   (default: fn) is held, show the picker.
2. Otherwise the first enabled rule that matches wins (top to bottom).
3. Otherwise, if a [desktop-app handoff](#desktop-app-handoffs) is switched on for the link,
   Gantry tries the app. For Discord you can also [choose between apps](#choosing-a-discord-app).
4. Otherwise the default action applies: a fixed browser, or the picker.

When a script or app opens a sign-in page for you, choose **Ask for Next Link** in Gantry's
menu bar before starting the script or signing in. The menu-bar icon changes to a question
mark. The next HTTP or HTTPS link Gantry receives from **any** app gets the picker, even if
a rule would send it to your work browser. Pick your personal profile by name. If it isn't
in the picker, switch it on in **Settings → Browsers** first. If the profile is
[missing there too](#missing-browser-profiles), check the browser's access warning.

Normal routing resumes as soon as that link arrives, even if you dismiss the picker.
Opening a local file or using **Try a link** leaves the request in place. To cancel it,
uncheck **Ask for Next Link** or quit Gantry.

Rules and handoffs see the link after its tracking parameters have been removed, which is also
the link that gets opened. While "Remove tracking parameters" is on in General, a pattern such
as `utm_source=newsletter` therefore matches nothing; switch the setting off to route on those
parameters. **Try a link** in General goes through the same steps as a real link and says when
parameters were removed and what the rules were given.

A rule matches when any of its URL patterns match **and** (if it lists source apps) the link
was clicked in one of them. A rule can have only patterns, only source apps, or both.

| Pattern kind    | Example                         | Matches                                           |
|-----------------|---------------------------------|---------------------------------------------------|
| Domain          | `github.com`                    | that host and all its subdomains                  |
| URL contains    | `/pull/`                        | the text anywhere in the URL                      |
| URL starts with | `https://example.com/docs`      | URLs beginning with the text                      |
| Wildcard        | `*.example.com`                 | host only (no `/`, `?` or `#` in the pattern)     |
|                 | `example.com/admin/*`           | URL without its scheme                            |
|                 | `http://*`                      | whole URL (pattern starts with a scheme)          |
|                 | `*.example.com/*`               | as above, and the first `*` stays inside the host |
| Regex           | see **Regex** below             | whole URL, exactly as it arrived                  |

Every kind ignores case. The details, for when a rule does not do what you expected:

- **Domain** takes whatever you paste from the address bar and keeps the host: the scheme,
  user name, path, query and a trailing dot are dropped. A port is kept, and then the link
  must be on that port: `github.com:443` matches https links to GitHub (https implies 443, http
  implies 80) and `localhost:3000` does not match `localhost:8080`. Without a port in the
  pattern, any port matches. A domain typed with accents (`bücher.de`) matches the `xn--` form
  that links carry. That conversion is done by macOS 14 and later; on macOS 13 type the `xn--`
  form.
- **URL starts with** needs the scheme, because every link starts with one; the rule editor
  refuses `example.com`. A pattern that stops at a whole host name stops where the link's host
  does: `https://example.com` matches `https://example.com`, `https://example.com/x` and
  `https://example.com:8443/`, but not `https://example.com.evil.net/`,
  `https://example.community/` or `https://example.com@evil.net/`. To match on the start of a
  host, end the pattern with a dot (`https://docs.`) or with the scheme (`https://`). Once the
  pattern has a `/` after the host it is a plain prefix: `https://example.com/docs` also
  matches `/docs-old` and `/docs.html`.
- **Wildcard**: `*` matches any run of characters. A pattern is a whole-URL pattern only when
  it starts with a scheme (`https://…`, `*://…`); `example.com/login?next=https://*` is matched
  without the link's scheme like any other pattern with a path. A host-only pattern sees the
  host alone, so it cannot name a port.
- **Wildcard, host and path**: a pattern is cut where its host ends, at the first `/`, `?` or
  `#` after any scheme, and so is the link. What comes before the cut is matched against the
  link's host (with its scheme, user name and port where the pattern gives them) and what
  comes after against the path, query and fragment. So a `*` after the cut crosses `/`
  (`example.com/*` matches `example.com/a/b?c`), and a `*` before it stops at the end of the
  host: `*.example.com/*` matches `https://docs.example.com/a` and not
  `https://evil.net/x.example.com/`. Two exceptions. A host that is only `*` names no site: it
  means any host and may run on into the path, so `*/pull/*` and `https://*/pull/*` find
  `/pull/` at any depth. A `*` that ends a pattern with no path runs to the end of the link,
  so `https://example.com*` matches `https://example.com/docs`. That one says how a link
  starts, not which site it is on: it also matches `https://example.com.evil.net/` and
  `https://example.com@evil.net/`. Write `example.com/*` to name the site.
- **Wildcard and the user name**: a link can carry a user name before its host
  (`https://me@example.com/`), and the name can be made to look like a site:
  `https://example.com@evil.net/` goes to `evil.net`. A pattern that has no `@` before its
  path is matched against the host and port only, whatever the link's user name, so a `*` in
  the host can take in part of the host and the port and nothing else: `example.*/admin/*`
  matches `https://example.org/admin/x` and `https://me@example.org:8443/admin/x`, not
  `https://example.com@evil.net/admin/x`. A pattern that does have one (`*@example.com/*`)
  needs a link with a user name; what is before the `@` is matched against the user name and
  password, what is after it against the host and port, and no `*` crosses from one to the
  other.
- **A `%` in the host**: `https://evil.net%2F.example.com/` is not a link to `example.com`, or
  to anywhere, though its host reads `evil.net/.example.com` once decoded. A link whose host
  has a percent-encoded character matches no **Domain** pattern, and a `*` in a **Wildcard**
  pattern's host does not take in that `%` (the two exceptions above still apply). The
  accented letters of a name written that way (`b%C3%BCcher.de`) and the zone of an IPv6
  address (`[fe80::1%25en0]`) are left alone.
- **Brackets in the host** are for IPv6 addresses (`http://[::1]:8080/`), which match as
  before: a **Domain** pattern `[::1]` or `::1`, a **Wildcard** pattern `fe80::*` or
  `[fe80::*]/*`. Anything else in brackets is not a link to a site: `http://[example.com]/`
  matches no **Domain** pattern, and a `*` in a **Wildcard** pattern's host does not take in a
  `[` or `]`, so `*.example.com` and `*.example.com/*` do not match `http://[a.example.com]/`
  (the two exceptions above still apply). A **Wildcard** pattern that writes the brackets
  itself (`[*.example.com]`) does match it.
- **URL starts with** and **Wildcard** patterns with a path are tried against the link as it
  arrived and against tidier spellings of it: without a user name, without the port, without
  the host's trailing dot, and with the `/` that a bare `https://example.com` leaves out. So
  `example.com/*` and `https://example.com/` match `https://example.com`, and
  `example.com/admin/*` matches `https://me@example.com:8443/admin/x`. A port written in the
  pattern must appear in the link (here `:443` is not implied by https).
- **Spaces and accents**: links arrive percent-encoded, so a pattern typed as it reads
  (`/my docs/`, `café`) is also tried in its encoded form (`/my%20docs/`, `caf%C3%A9`). This
  covers only characters a URL cannot hold. Anything else is compared as written: `/pull/`
  does not match `%2Fpull%2F`, and a space does not match `+`. An accented host name is not
  percent-encoded but converted to `xn--` form, which only **Domain** does for you.
- **Regex** sees the link exactly as it arrived, user name and port included, with none of
  the allowances above. The rule editor refuses an expression that does not compile.

A regex sees text, not a host, so an expression meant for one site has to pin the host itself:

1. Start with `^` and the scheme: `^https://` or `^https?://`.
2. Before the site's name allow only characters a host can hold, as in `([a-z0-9.-]+\.)?`.
   `.*` and `[^/]+` also run through `@`, `?` and `#`.
3. After the site's name put `(:\d+)?([/?#]|$)`: an optional port, then the start of the
   path, query or fragment, or the end of the link.

Put together, `^https://([a-z0-9.-]+\.)?corp\.acme\.io(:\d+)?([/?#]|$)` matches `corp.acme.io`
and its subdomains over https, on any port, and no link to another host.

Without the third step `^https://example\.com` matches `https://example.com@evil.net/` and
`https://example.com.evil.net/`, which are links to `evil.net`. A bare `:` is not enough to
end the host, because `https://example.com:x@evil.net/` has one too. Without the second step
`^https://[^/]+\.example\.com/` matches `https://evil.net?x.example.com/`. The rule editor
points out an expression that starts with a site's name and leaves it open, when it is sure;
it still saves the rule. A pattern copied from Velja, which matches without the scheme, needs
`^` rewritten to `^https?://(www\.)?` and the same ending after the name. If the rule is
about one site, **Domain** does all of this for you.

A regex gets 50 ms per link. One that takes longer (usually nested repetition such as
`(\w+\.?)+`) is treated as not matching for that link, and the app writes a line to the system
log naming the pattern. The line is written once for each pattern until Gantry is restarted,
however many links the pattern is slow on.

Targets can be any installed browser, a specific profile of a Chromium-family browser
(Chrome, Vivaldi, Brave, Edge, Chromium), any other app via **Other App…**, "Ask me", or
"Default", which follows whatever you set for links without a rule. Gantry itself is never a
target: choosing it is refused, and a target that names it in `config.json` shows the picker. A "Default" rule is
useful above a broader one: send `maps.google.com` to the default while the rest of
`google.com` goes to a work profile.

In the picker: click, press 1–9, or use ↑/↓ and Return. ⌘C copies the link; Esc cancels.
The picker stays up until you answer it. Esc or a click anywhere else dismisses it without
opening the link; another app coming to the front does not, and a click on the picker gives
it the keyboard back. Links that arrive meanwhile wait their turn.

A link is never dropped silently. If the browser a rule or the default points at is missing,
or fails to open the link, the picker asks instead and says why. If no browser is switched on
for the picker, it lists all of them. Anything that does end up nowhere (a link you dismissed,
a link with a scheme other than http, https or file) is written to the system log with the
reason. The logged link leaves out its query string, since that is where sign-in tokens travel:

```sh
log show --last 1h --predicate 'process == "Gantry" and eventMessage contains "dropped"'
```

Everything else Gantry has to report goes to the same place: a browser or desktop app that
failed to open a link, settings that could not be read or saved, a regex rule that took too
long and was skipped. This shows all of it:

```sh
log show --last 1h --predicate 'subsystem == "net.vhata.gantry"'
```

Use `log stream` with the same predicate to watch lines as they happen.

## Missing browser profiles

Gantry lists individual profiles when it finds more than one in Chrome,
Vivaldi, Brave, Edge or Chromium. Open the browser once, then click **Rescan**
in **Gantry → Settings → Browsers**. The switch beside the browser controls
whether it appears in the picker. You can leave it off and switch on just
the profiles you want.

If you see **Profile access denied**, click **Fix Access…** beside the
browser, then **Open Files & Folders**. In **System Settings → Privacy &
Security → Files & Folders**, expand **Gantry** and allow access to that
browser's data. Return to the open Gantry sheet to rescan automatically.

If access is already on after a Gantry update and **Rescan** still shows
the warning, macOS may remember the old build. On macOS 27 or later,
**Fix Access… → Reset App Data Permissions…** lets you clear **all** of
Gantry's allow and deny decisions for reading other apps' data. This leaves
your rules and browser data intact. After you confirm, Gantry rescans.
Open **Files & Folders** again and allow each browser whose profiles you
want to use.

## Desktop-app handoffs

Some links are better opened in the service's own app than in a browser tab. Each handoff has
a switch in the Apps tab, and all of them start off.

| App       | Links handed over                                                             | Opened as                         |
|-----------|-------------------------------------------------------------------------------|-----------------------------------|
| Discord   | `discord.com/channels/…` (servers, channels, messages, DMs)                   | `discord://-/channels/…`          |
| Spotify   | `open.spotify.com/` `track`, `album`, `artist`, `playlist`, `show`, `episode` | `spotify:track:<id>` and so on    |
| Music     | `music.apple.com/<country>/` `album`, `playlist`, `artist`, `song`, `station`, `music-video` | `music://music.apple.com/…` |
| App Store | `apps.apple.com/…/app/…/id<number>`                                           | `macappstore://apps.apple.com/…`  |
| WhatsApp  | `wa.me/<number>` and `api.whatsapp.com/send?phone=<number>`                   | `whatsapp://send?phone=<number>`  |

Any other link on those sites (an invite, a marketing page, an account page) goes to the
browser as before. So does every link when the app is not installed, and a link the app
was found for but failed to open.

A rule that matches the link always wins over a handoff, including a rule whose target is
"Default", so a rule is how you keep one kind of link in the browser. Holding the "always ask"
key shows the picker instead. A link clicked inside the app itself is not handed back to it.
Links sent by either Discord app skip the Discord handoff entirely.

WhatsApp links carry their `text` message across, and a number written with a leading `+`,
spaces or dashes is reduced to its digits. Links with no phone number in them stay in the
browser: `wa.me/message/…` short links, QR codes, `chat.whatsapp.com` group invites and
channels.

App Store links for iPhone-only apps are handed over too, because the link does not say which
platform an app is for.

### Choosing a Discord app

In **Settings → Apps**, turn on **Discord** to open server, channel, message and DM links
in the desktop app. Website pages, invites, downloads and developer tools follow your normal
browser rules. With the default settings, Gantry prefers Discord for ordinary links and
Discord Canary for `canary.discord.com` links. It uses the other app if only one is installed.

If you use different accounts in the two apps, switch on **Ask when ambiguous** as well.

- A `canary.discord.com/channels/…` link goes straight to Discord Canary, even if you saved
  another choice for that server.
- For other channel links, pick an installed Discord app or **Choose Browser…**. The browser
  picker gets the original web address with any tracking parameters removed as usual.
- Select **Remember app for this server** (or press Space) before choosing an app to use it
  for future links to the same server. Gantry saves the server ID and app locally after macOS
  opens the link. **Forget** beside that server in **Settings → Apps** makes Gantry ask again.
  Turning off the switch keeps your choices for later.
- DMs (`/channels/@me/…`) have no server, so Gantry asks each time on ordinary links.
  Choosing a browser always applies to just this link.

If the chosen app is missing or fails to open the link, Gantry asks you to choose a browser.
**Ask for Next Link** and the always-ask key take you directly to the browser picker.

## Upgrading from Switchyard

Gantry was called Switchyard until December 2026. Your rules and settings are
copied over the first time Gantry runs, and Settings opens. macOS treats it as
a new app, so click **Make Default…** again, then quit and delete the old
`Switchyard.app`.

## Other bits

- Tracking parameters (`utm_*`, `fbclid`, `gclid`, …) are stripped before rules run and before
  the link is opened (toggle in General).
- The menu-bar menu switches the default action quickly.
- The Browsers tab chooses which browsers and profiles the picker offers and in what order:
  drag to reorder, and the picker's number keys follow. A browser or profile that turns up
  later is added at the end. **Reset Order** goes back to apps by name, each followed by its
  profiles. An app added with **Add App…** stays in the list when it is switched off; the
  minus button beside it takes it out again.
- Settings live in `~/Library/Application Support/Gantry/config.json`. Edits to the file are
  picked up while Gantry runs. A rule can be written with only the fields it needs; `id` and
  `enabled` may be left out. If part of the file cannot be read, Gantry says which part, leaves
  that rule or setting unused and in the file, loads the rest, and keeps a copy of the file as
  `config.unreadable.json` beside it. If a rule changes or disappears in the file while it is
  open in the rule editor, saving asks which version to keep. Rules that share an `id` are
  given new ones when the file is read, the same ones each time, and the file gets them at the
  next save.
- Bundle identifiers in targets, a rule's source apps, `pickerOverrides` and `pickerOrder` are
  matched without regard to case, as macOS does when it looks an app up: `com.google.chrome` is
  Chrome. The file keeps the spelling it was written with.
- A file written by a newer Gantry, or by hand, keeps what this one does not understand when
  Settings saves it. Keys it does not know are written back, at the top level and inside rules,
  patterns and actions. An action of a `type` it does not know asks which browser to use, and
  is written back as it was until you choose another action for that rule. A rule it cannot
  read is not used and not listed in Settings, but stays in the file, straight after the
  nearest rule above it that is still there, or first if none is left. A setting whose value
  it cannot read (a `promptModifier` key it does not know, say) uses its default and is
  written back as it was until you change that setting in Gantry. The same goes for a single
  entry of `pickerOverrides` or `handoffs` that is not `true` or `false`: it counts as absent
  and stays in the file until you switch that app. If saving fails, Gantry says so.
- A page continued from another device with Handoff is routed like a link that no app sent,
  so rules that list source apps do not apply to it. The Handoff icon in the Dock shows Gantry.
- Opening Gantry again while it's running shows Settings.

## Development

    swift build              # debug build
    ./scripts/test.sh        # unit tests for matching, routing, URL cleaning
    ./scripts/build-app.sh   # release .app in build/, for Apple silicon and Intel
    ./scripts/package.sh     # that app zipped for a release, in build/
    ./scripts/format.sh      # reformat the Swift sources
    ./scripts/check.sh       # full macOS checks before committing
    ./scripts/check.sh --portable  # Linux CI checks
    ./scripts/screenshots.sh # regenerate the pictures above from made-up rules

GitHub Actions runs the portable checks on Ubuntu for pull requests and pushes to
`main`. They run ShellCheck, check logging and Swift formatting, and build
`GantryCore` with warnings treated as errors. Run `./scripts/check.sh` on a Mac
before committing to also build the app, run the unit and installer tests, and
verify the signed universal bundle.

`Sources/GantryCore` holds the pure logic (models, matcher, router, handoffs, cleaner);
`Sources/Gantry` is the AppKit/SwiftUI app.
