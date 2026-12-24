# Gantry

A small menu-bar app that registers as your default browser and forwards each link to the
browser you actually want, based on rules — or asks you with a picker at the mouse pointer.

<p align="center">
  <img src="docs/images/picker.png" width="320" alt="The picker offering four browsers for a github.com link">
</p>

<p align="center">
  <img src="docs/images/rules.png" width="640" alt="The Rules tab in Settings, listing seven rules and where each sends its links">
</p>

## Install

    ./scripts/build-app.sh install

This builds `build/Gantry.app`, copies it to `/Applications`, and launches it. On first
launch Settings opens: click **Make Default…** and confirm the macOS prompt. Needs macOS 13+
and the Swift toolchain (Command Line Tools are enough; Xcode isn't required).

There is no prebuilt download: the app is ad-hoc signed on your own machine by the build
script, which is fine for running it locally but not for handing the built app to someone else.

## How a link is routed

1. If the "always ask" modifier key (default: fn) is held, show the picker.
2. Otherwise the first enabled rule that matches wins (top to bottom).
3. Otherwise, if the link belongs to a desktop app whose handoff is switched on and the app is
   installed, it opens in that app (see [Desktop-app handoffs](#desktop-app-handoffs)).
4. Otherwise the default action applies: a fixed browser, or the picker.

A rule matches when any of its URL patterns match **and** (if it lists source apps) the link
was clicked in one of them. A rule can have only patterns, only source apps, or both.

| Pattern kind    | Example                         | Matches                                           |
|-----------------|---------------------------------|---------------------------------------------------|
| Domain          | `github.com`                    | that host and all its subdomains                  |
| URL contains    | `/pull/`                        | the text anywhere in the URL                      |
| URL starts with | `https://example.com/docs`      | URLs beginning with the text                      |
| Wildcard        | `*.example.com`                 | host only (no `/` in the pattern)                 |
|                 | `example.com/admin/*`           | URL without its scheme                            |
|                 | `http://*`                      | whole URL (pattern includes a scheme)             |
| Regex           | `^https://[^/]+\.corp\.acme\.io/` | whole URL, case-insensitive                     |

A regex gets 50 ms per link. One that takes longer (usually nested repetition such as
`(\w+\.?)+`) is treated as not matching for that link, and the app writes a line to the system
log naming the pattern.

Targets can be any installed browser, a specific profile of a Chromium-family browser
(Chrome, Vivaldi, Brave, Edge, Chromium), any other app via **Other App…**, "Ask me", or
"Default", which follows whatever you set for links without a rule. A "Default" rule is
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
browser as before. So does every link when the app is not installed.

A rule that matches the link always wins over a handoff, including a rule whose target is
"Default", so a rule is how you keep one kind of link in the browser. Holding the "always ask"
key shows the picker instead. A link clicked inside the app itself is not handed back to it.
Discord links go to Discord, or to Discord Canary if only that is installed;
`canary.discord.com` links prefer Canary.

WhatsApp links carry their `text` message across, and a number written with a leading `+`,
spaces or dashes is reduced to its digits. Links with no phone number in them stay in the
browser: `wa.me/message/…` short links, QR codes, `chat.whatsapp.com` group invites and
channels.

App Store links for iPhone-only apps are handed over too, because the link does not say which
platform an app is for.

## Upgrading from Switchyard

Gantry was called Switchyard until December 2026. Your rules and settings are
copied over the first time Gantry runs. macOS treats it as a new app, so click
**Make Default…** again, then quit and delete the old `Switchyard.app`.

## Other bits

- Tracking parameters (`utm_*`, `fbclid`, `gclid`, …) are stripped before opening (toggle in General).
- The menu-bar menu switches the default action quickly.
- The Browsers tab chooses which browsers and profiles the picker offers and in what order:
  drag to reorder, and the picker's number keys follow. A browser or profile that turns up
  later is added at the end. **Reset Order** goes back to apps by name, each followed by its
  profiles.
- Settings live in `~/Library/Application Support/Gantry/config.json`. Edits to the file are
  picked up while Gantry runs. A rule can be written with only the fields it needs; `id` and
  `enabled` may be left out. If part of the file cannot be read, Gantry says which part, skips
  that rule or setting, loads the rest, and keeps a copy of the file as
  `config.unreadable.json` beside it.
- Opening Gantry again while it's running shows Settings.

## Development

    swift build              # debug build
    ./scripts/test.sh        # unit tests for matching, routing, URL cleaning
    ./scripts/build-app.sh   # release .app in build/
    ./scripts/format.sh      # reformat the Swift sources
    ./scripts/check.sh       # every check; run before committing
    ./scripts/screenshots.sh # regenerate the pictures above from made-up rules

`Sources/GantryCore` holds the pure logic (models, matcher, router, handoffs, cleaner);
`Sources/Gantry` is the AppKit/SwiftUI app.
