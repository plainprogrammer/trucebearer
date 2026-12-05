# Navigation

Which pages push onto the stack, which open as sheets, and why. These rules bind both shells: the bundled rules live in one file both platform libraries read, and a copy the server serves can replace them. A shell's own navigation code goes no further than the start page's Server button, switching servers, and the "Can't reach" screen (`server.md`).

## The rules file

`mobile/path-configuration.json` is in Hotwire Native's path-configuration format, which the iOS and Android libraries both read. It is bundled in each app, and it is the first source of rules and the fallback.

**A served copy replaces the bundled rules.** The current server's own copy, when it has one, applies in place of the bundled file for that server's pages; the two are never merged, because the served document is complete and a merge would keep a rule the web release has removed. The shell fetches it at launch and after each server switch and stores no copy (`server.md`, "The served rules"), so a copy from one server never applies to another. Anything but a direct 200 with a JSON object holding a `rules` list is no served copy, and neither is a document the library cannot decode: the bundled rules stay in force. A page the served rules do not name pushes. Rules that arrive after a page has been proposed apply from the next visit: the page on screen and the pages already on the stack keep the presentation they were given, because the library reads a page's rules only when a visit begins. The one exception is a page whose web view the library rebuilds after the web content process is terminated: it re-reads the rules and replaces the page with a fresh visit of the same location, so a page pushed under the bundled rules can come back under the served ones.

**The tables below describe the bundled rules at an app release.** A served copy may differ from them, and that drift is expected and harmless: a web release changes its sheets without an app release, and a shell that cannot get the served copy is still correct, only as of the app's release.

Each rule has a list of regular-expression `patterns` and a set of `properties`. Every rule whose pattern matches a page's location applies, in the order the file lists them, and a later rule's property replaces an earlier one's. The file has three rules, in this order:

| Rule | Patterns | Properties | What it does |
|---|---|---|---|
| Every page | `.*` | `context: default`, `pull_to_refresh_enabled: true` | Pushes the page, and lets a person pull down to reload it |
| The start page | `^/$` | `presentation: replace_root` | Resets the stack to the start page |
| Sheets | one pattern per sheet page (below) | `context: modal`, `pull_to_refresh_enabled: false` | Opens the page as a sheet. Pull to refresh is off because pulling down is how a person dismisses a sheet |

The file's `settings` are empty.

**Sheet patterns are anchored at both ends.** Each starts with `^` and ends with `/?(\?.*)?$`, so it matches the page with or without a trailing slash and with any query string, and nothing longer. The library matches a rule against the path and the query string together, so a pattern without that ending would miss a sheet page that carries a query, and a pattern without `^` would match the same words deeper in another path. Game pages are written `^/games/[^/]+/…`, where `[^/]+` stands for the game's public id or another single path segment; an order picker's province is `[^/?]+`, so a query string is never read as part of it.

**The rules are pinned by a test.** A table of paths, each marked as a sheet, a push or the start page, is checked against the bundled file on every run. A path added to or taken from the sheets below changes that table in the same pull request.

## Pushing, and going back

- **A page pushes by default.** Any location no rule marks as a sheet pushes onto the stack, with the platform's Back to return.
- **Unknown paths push.** A page the file has never heard of gets the catch-all rule, so an older or newer web release never breaks a shell: the worst case is a form that pushes instead of opening as a sheet.
- **The library's own stack behavior is kept.** Going to the page directly below the top one pops back to it, and going to the page already on top replaces it. No shell adds navigation code for this.
- **The start page resets the stack.** Exactly `/` replaces the whole stack with itself. An older web release draws a header with a "Trucebearer" link on every page, even inside a shell, and the `^/$` rule keeps a person who follows it from piling a second start page on top of a deep stack. The current web release leaves the header out of a shell's pages, so the rule costs nothing there.
- **The start page is the current server's.** A shell recognises the start page by an exact match between the location and the current server's start URL (its origin followed by `/`). Only that page carries the "Server" button (`server.md`, "Reaching the Server screen").
- **Sign-in pushes.** `/sign-in` and its steps (`/sign-in/check`, `/sign-in/link` and the rest) are not sheets. Signing in takes several steps and ends on a different page from the one it started on, so a sheet would buy nothing.
- **A form the web app sends without Turbo loads in place.** The web app turns Turbo off on a few forms: the typed sign-in code, the emailed link's confirmation and "Sign out". Such a form posts as an ordinary page load inside the screen it is on, so the library never sees a visit and no rule applies to the page that loads. The screen keeps its title and its Back. After the typed code, the offer to add a passkey (on a first sign-in) or the start page loads under "Check your email"; after "Sign out", the start page loads under "Your account", without the "Server" button, because only a visit to the start page builds the screen that carries it. Back returns to the real start page. Only the web app can change this, by letting Turbo send those forms.
- **Back can show the page as it was left.** Going back restores the page underneath from Turbo's cache when it holds a copy, without asking the server, so it can be out of date: after creating a game, Back returns to a start page that does not list the new game yet. Pulling down reloads it.
- **Links to another host open in the system's in-app browser.** This is the library's default, and no rule changes it. On iOS that browser is Safari's view controller; on Android it is a Custom Tab.

## Sheets

A page opens as a sheet when it is a single form or a confirmation, reached from another page. The sheet slides up over that page and leaves it in place underneath. A sheet has no close button of its own: swiping it down, or a link on its page such as "Back" or "Not now", dismisses it and returns the person to the page underneath.

Finishing a sheet goes wherever the form sends them:

- **Back to the page underneath.** The library closes the sheet and reloads that page in place, with no second copy on the stack. The host's confirmations (revealing, closing joining) return to the host page this way, and the order picker's last choice returns to the orders list, which then shows the order.
- **To a page that pushes.** The library closes the sheet and pushes that page, as creating a game does with the game's host page, whose Back returns to the start page.
- **To another step of the same sheet.** A sheet page that links to itself with a different query, as the order picker does for each step of an order, pushes inside the sheet, with the sheet's own Back to the step before.
- **To the start page.** "Not now" on the offer to add a passkey (or, in an older web release, the header's "Trucebearer" link) closes the sheet and resets the stack to the start page.

**A sheet follows a redirect inside itself.** When a sheet's page redirects, the page it redirects to shows in the sheet, whatever rule that page has. A signed-out person who taps "Create a game" sees the sign-in page in the sheet. The sign-in form's next step, "Check your email", pushes, so sending the email closes the sheet and pushes that page. The typed code then loads the start page in place (above), signed in; the web app does not return the person to the form, so they tap "Create a game" again. The library's behavior is kept: the shell adds no navigation code for it.

These pages are sheets (`:game` is a game's public id, and the other `:` names are single path segments):

| Page | Path |
|---|---|
| Creating a game | `/games/new` |
| Closing a game (host) | `/games/:game/host/close` |
| Revealing a phase (host) | `/games/:game/host/phases/:number/reveal` |
| Reopening a phase (host) | `/games/:game/host/phases/:number/reopen` |
| Drawing a game (host) | `/games/:game/host/phases/:number/draw` |
| Stepping in for a seat (host) | `/games/:game/host/seats/:power/phases/:number/step-in` |
| Reissuing a seat's link (host) | `/games/:game/host/seats/:power/reissue` |
| The order picker for one province | `/games/:game/phases/:number/orders/:province` |
| The order picker, while stepped in for a seat (host) | `/games/:game/host/seats/:power/phases/:number/orders/:province` |
| Adding a unit in the position editor (host) | `/games/:game/host/phases/:number/position/units/new` |
| Adding a passkey | `/account/passkeys/new` |
| Removing a passkey | `/account/passkeys/:id/remove` |
| Releasing a claimed seat | `/account/seats/:game/release` |

Every other page pushes. In particular the game page, the host page, the history, the orders list, the results pages, the position editor and its other screens, the seat QR page, the host and seat link pages, the join pages, the account page, the About page and sign-in all push: each is a page a person reads or moves on from, not a single form they return from.

When a web release adds a page that is a single form or confirmation, or turns one into something else, the sheets here and in the bundled rules file change in a `mobile` pull request of their own (`docs/repository-layout.md`, "The native shells").
