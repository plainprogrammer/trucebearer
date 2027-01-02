# Changelog

All notable changes to the Trucebearer web app are recorded here. Versions follow semantic versioning.
Releases are git tags named `web-vX.Y.Z`. Pushing a tag makes the "Web image" job publish `ghcr.io/plainprogrammer/trucebearer:X.Y.Z`, and the app is deployed from that image. `web/README.md`, "Releasing", has the steps. The version is the tag; there is no version file.

Until the first release the list below is everything the app does, written as the history of the work, one entry per piece. The adjudicator gem has its own `CHANGELOG.md`, and the version of it the app pins is named in each release.

## Unreleased

### Added

### Changed

### Fixed

- On a phone, the host page's "Step into a seat" rows no longer break "Step in" over two lines: for a power nobody holds, "nobody holds it" now has its own line. The "Game over" line no longer touches what is above it, on the host, seat, results and history pages. The history of a drawn or reopened game no longer shows a bare grey bar when the removed phase held nothing to list (#432).
- With large text on a narrow phone, the link to sign in or to your account stays on the screen, the season and phase at the top of a page no longer break inside a word, and "Who has submitted" shows every power and state whole. (#426)

## 0.7.0 (2027-01-01)

### Added

- A person can delete their own account, from "Delete your account" on the account page. They prove it is them with a code sent to their address; on a server with no mail server the code is written to the log (`web/README.md`, "Deleting an account"). Games keep every order and result. A game they host that is still going is handed to a player who has claimed their seat, or retired. The only admin can't be deleted (#419).
- The person who runs the server can delete an account for someone who asks, with `bin/rails accounts:delete EMAIL=<address>`. Games keep every order and result. A game still going is handed to a player who has claimed their seat, or retired, and the new host is told on their seat page. Deleted rows are now overwritten, so a deleted address does not stay in the database files. Before upgrading, take a backup: rolling back loses the record of hand-overs. The upgrade rewrites the database once. After it, when the old server has stopped, run `bin/rails accounts:wipe` once (#419).
- The seat page of a game that is over, whether it was won, drawn or retired, now has a "See the board map" button that shows how the board ended (#393).
- An operator can link their own privacy policy and terms of service: set `TRUCEBEARER_PRIVACY_URL`, `TRUCEBEARER_TERMS_URL` or both to an `https` address. The footer and the About page link them. The sign-in, "Sign in as" and "Pick a power" pages link them in a sentence, which with the terms set says that signing in or joining agrees to them. With neither set, nothing changes. If you deploy from your own copy of `config/deploy.yml`, add the two lines to it (#417).

### Changed

- Ordering takes fewer taps. A unit's first screen lists every place it can go, coasts and retreats included, with places that need a convoy listed apart; "by convoy" is offered only when other powers' fleets could carry the army; and a fresh screen takes no tap for a moment, so a double tap chooses nothing (#398).
- After a reveal the seat and host pages are much shorter on a phone. Your own power's results come first, with the others behind one line, "The other powers". The host page has "Reveal" (who has submitted, and the reveal button) above the results, each power's results behind its own line, and "Seats", "Step into a seat" and "Change or end the game" folded away (#396).
- The board map is easier to read on a phone: units are drawn at 1.75 times their old size, and province abbreviations and supply-center dots at 1.25 times, with a white edge round each abbreviation. In a province with a unit, the abbreviation now sits under it and the dot at its upper left, so no unit, abbreviation or dot covers another (#403).
- In the first turn, a power that nobody has taken reads "Not joined" in "Who has submitted" and on the reveal confirmation, not "Absent". After the first reveal it reads "Absent", as before (#397).
- While a power reads "Not joined", the block under the phase no longer says that everyone is in. Once everyone who has joined has submitted, the host reads "Not everyone has joined" and what a reveal would do, and a player reads that everyone who has joined has submitted. The last player still to submit reads "Your turn to order" (#408).
- Newer gems in the image: `puma` 8.1.3 to 8.2.1, `sqlite3` 2.10.2 to 2.12.0 (which brings a newer SQLite), `thruster` 0.1.28 to 0.1.30, and smaller updates to `debug`, `json`, `nio4r`, `nokogiri` and gems they need. No visible change, and nothing to change in your setup.

### Fixed

- A section you opened, such as "Check the board", stays open when the page updates itself (#396).
- Confirming a step-in for a power nobody holds, at the moment its seat is handed to a player, now asks you to confirm again. Before, it could be recorded as if nobody held the seat, and the host could then see that player's orders; the player was still told (#407).
- A page no longer stops updating by itself after a banner or a board flag appears on it, for example after "This doesn't match the table" (#394).
- Two gems move past published advisories. Debug moves from 1.11.1 to 1.11.2 (`debug`): in 1.11.1 the cookie that guards a remote debugger can be bypassed, and the app opens no remote debugger. Msgpack moves from 1.8.7 to 1.8.8 (`msgpack`): the advisories against 1.8.7 concern only the JRuby build, and the app does not run on JRuby. No visible change.

## 0.6.0 (2026-12-28)

### Added

- The seat page now says what is asked of you, in one block under the phase: your turn to order, orders submitted, nothing to order, or waiting for the host, and it follows the list of who has submitted without a reload (#379).
- When no one is left to submit, a host who plays a seat is told on their seat page that the table is waiting, with one tap to the host page, which says so too and leads to the reveal (#379).
- A seat's results page leads back to the seat page while a phase is open (#379).
- A map of the board. "See the board map" on the order screen opens a picture of where every unit and supply center stands, with the same board in words under it, and takes you back with your orders as you left them (#381).

### Changed

- Submit orders now takes you to your seat page. The order screen says that submitting follows, and shows one line for saved and submitted (#379).
- The seat page is shorter: the board check is folded until it has something to say, and the skip link, the count line and "Keep this page" are gone. "Your own seat" is higher on the host page (#379).
- A power with no units in a movement phase now reads "Nothing to do": it is not waited for and has nothing to submit (#379).

### Fixed

- A banner no longer touches the content below it (#379).

## 0.5.2 (2026-12-28)

### Changed

- The app now says how to get your seat into another browser or an app on your Home Screen, which keep their own cookies: claim it where it is, then sign in where you want it. The lost-seat line, the join pages, the claim offer and the host page say so, and a sign-in link warns where it was not asked for, since its button spends the code (#385).

## 0.5.1 (2026-12-28)

### Fixed

- In an installed web app, such as an icon on the iPhone Home Screen, the action buttons now follow the page's content instead of staying at the bottom of the screen. There the stuck bar could cover the last unit rows on the order screen, with no way to scroll to them (#378).

- Operators no longer see a warning that `image_processing` is missing in front of every `bin/rails` command (#382). The app stores no files, so it no longer loads Active Storage, Action Mailbox or Action Text, and their `/rails/active_storage`, `/rails/action_mailbox` and `/rails/conductor` routes are gone. The `storage/` volume, which holds the databases, is unchanged. No visible change for players.

## 0.5.0 (2026-12-27)

### Added

- An admin area where an admin invites hosts, by an email the app sends or by a single-use link with a QR code that lasts 14 days, and sees who can host, every game and every invitation (#366). `bin/rails admins:add EMAIL=<address>` makes an admin; no page does. The database gains three columns on accounts and an invitations table; the migration runs at start.
- `TRUCEBEARER_INVITE_ONLY`: set to `true`, only admins, invited accounts and accounts that have already hosted can create games (#366).
- The host can retire a game at any stage from the host page, behind a confirmation (#364). A retired game is kept whole and takes no further play: no orders, reveal, step-in, reissue, board edit, draw, reopening, board flag or join. Its pages say the host retired it, its unrevealed orders are never shown to anyone, and it leaves "Your games" for everyone; the host finds it under "Retired games" on the account page. It cannot be undone. A migration adds `games.retired_at`.

### Changed

- **Before you upgrade:** the shared passphrase for creating games is gone (#366). Set `TRUCEBEARER_INVITE_ONLY` to `true` with or before the upgrade, or any signed-in account can create a game. Then make your admin with `admins:add`. Accounts that already host keep hosting. Delete the old passphrase secret (`TRUCEBEARER_PASSPHRASE`) from your environment, and from `env.secret` and `.kamal/secrets` in a private copy of the deploy files.

### Fixed

- The system spec for "Sign out of other devices" waits for the account page to load before it listens for the load that follows the button (#369), so on a busy machine it cannot mistake the page's own load for the button's. No visible change.

## 0.4.0 (2026-12-27)

### Changed

- The image runs on Ruby 4.1.0 (#327) and no longer installs libvips, which nothing has loaded since `image_processing` was removed. It is the first image built on Ruby 4.1; `nokogiri`, `prism` and `sqlite3` compile from source in it until they publish 4.1 builds. No visible change.

## 0.3.7 (2026-12-26)

### Fixed

- After a host reopens the phase that ended a game, Back no longer brings up a page that still says the game is over (#359). The seat page, the host page, the history and both results pages now send Turbo's no-cache tag whether or not the game is over, so a phone fetches them again instead of restoring a kept copy.
- A phone left open on a finished game is now refreshed when the host reopens the phase that ended it (#360). The seat page, the host page, the history and the last phase's results pages listen for the same content-free refresh a reveal sends, and a phone that was asleep is caught up when it wakes. Before, it went on saying the game was over until someone reloaded it.

## 0.3.6 (2026-12-25)

### Changed

- The position editor names a unit, and a fleet's coast, through the same code as "Check the board" (#349), so the two cannot drift apart. No visible change.

### Fixed

- Three gems move past published advisories, and one unused gem goes. Crass moves from 1.0.8 to 1.0.10 (`crass`): 1.0.8 has two ways to slip CSS past the HTML sanitizer, which uses it. Rubyzip moves from 3.7.0 to 3.9.0 (`rubyzip`): 3.7.0 can be made to use far more memory than a zip file's size suggests, and skips the integrity check on AES-encrypted entries; only the test browser driver loads it. Webauthn moves from 3.5.1 to 3.5.2 (`webauthn`): 3.5.1 matches an allowed origin given as a single string by substring, though the app passes a list and was not affected. `image_processing` is removed (with `ruby-vips`, `mini_magick` and `ffi`, which only it needed): 1.14.0 has two critical advisories for code and command execution, and the app makes no Active Storage variants, so nothing called it. No visible change.
- Three more gems move past published advisories. Bootsnap moves from 1.26.2 to 1.27.1 (`bootsnap`): 1.26.2 writes its cache with loose permissions and can load code from a path it should not. Kamal moves from 2.12.0 to 2.13.0 (`kamal`): 2.12.0 boots a kamal-proxy release with a known flaw; the proxy already running on the server keeps its version until it is rebooted. RDoc moves from 8.1.0 to 8.2.0 (`rdoc`): its documentation servers, which the app never runs, could serve to other sites or, on Windows, outside their folder. No visible change.

## 0.3.5 (2026-12-25)

### Changed

- A result row no longer says "needs a convoy" for an army's move across the sea (#336). It reads "Move to Norway (NWY) by convoy", whether it succeeded, bounced or found no route, and whoever's fleets were to carry it. Your order list, and a move that was never legal, read as before. No order or result changes.
- A fleet in Spain, Bulgaria or St Petersburg is now named with its coast wherever it is named (#340): the fleets you can support and the picker's trail, support orders, result rows, the host's dislodged banner, and the line for a fleet with nowhere to retreat. The words are the ones "Check the board" uses. Armies and other units read as before.

## 0.3.4 (2026-12-24)

### Changed

- The order screen names a fleet's coast (#334). A fleet in Spain, Bulgaria or St Petersburg reads "Fleet in St Petersburg (STP), south coast" on its row and above each picker step, as "Check the board" already words it. Armies and other units read as before.
- "Your orders" links back to your seat before you submit, beside "Submit orders" (#335), in the words it already used after submitting and when there is nothing to order. A host stepped into a seat gets "Your own seat" there. A unit row reached with the keyboard is also scrolled clear of the submit bar.
- Four notes that read as a player's mistake now say what happened (#333). A unit removed with nowhere to retreat reads "Removed (nowhere to retreat)". A unit left without an order reads "No order, so it held", and one whose order was void "Not a legal order, so it held" (or, in a retreat phase, "Removed (not a legal order)"). A move your own fleets carry reads "convoy ordered" in your order list. The disband note is in plain words. No order or result changes.

## 0.3.3 (2026-12-24)

### Added

- A whole game is played from every seat in the test suite (#307). Two system specs drive seven browsers, one for each power, through the real screens: the host creates the game, six players join by code, and every order, submit, reveal and draw goes through the app's own pickers and buttons. One plays two game years through movement, a retreat, builds and a disband, then the host declares a draw. The other plays a phase, sets a near-win position through the models, and plays the phase in which Russia wins. Each phone checks its own phase and duties, that it sees no other seat's orders before the reveal, every power's orders in the results after it, and the final standings. The scripted orders live in `spec/support/whole_game.rb` as short text that is checked against the rules engine's legal orders before any browser taps them. No visible change.

### Changed

- The app installs as committed on Ruby 4.1 (#319). `web/Gemfile.lock` now lists the `ruby` platform, because the prebuilt builds of `ffi`, `nokogiri`, `prism` and `sqlite3` refuse Ruby 4.1 and no release of them accepts it yet. The lock therefore also holds their generic builds, which Bundler compiles on 4.1, and `mini_portile2`, which two of those need. No gem changes version. On Ruby 4.0 the same prebuilt builds are installed and `mini_portile2` is not, so the image installs the same gems and nothing is waiting to deploy. No visible change.

### Fixed

- Dependabot resolves the app's gems for the right Ruby (#321). Its runs for `web/` had failed on the adjudicator gem, which needs Ruby 4.0.10 or newer, so no update pull request for the app was opened. `web/Gemfile` now says `ruby ">= 4.0.10"`, which Dependabot reads to choose the Ruby it resolves for. The image installs the same gems on the same Ruby. No visible change.
- Trix, the rich-text editor Action Text ships, moves from 2.1.19 to 2.1.21 (#316, `action_text-trix`). 2.1.19 is affected by GHSA-gvfx-pgvh-w672 (its sanitizer leaves the contents of `<template>` elements unsanitized) and GHSA-9r93-g3mq-3hqw (stored XSS through pasted HTML and serialized attributes), both fixed from 2.1.20. No visible change.
- Nokogiri moves from 1.19.7 to 1.19.8 (`nokogiri`). 1.19.7 is affected by GHSA-v6f4-g4fj-6x42: parsing an HTML or XML fragment with no context node takes quadratic time when the input holds many top-level comments, processing instructions or text nodes. The app's own code parses only whole SVG files, so the update is a precaution for the libraries that parse fragments for it. No visible change.

## 0.3.2 (2026-12-09)

### Added

- A person can name a passkey and rename it later from the account page (#256). A passkey with no name is still "Added <date>"; a named one also shows the day it was added, and the removal confirmation names the passkey. A shell that is not offered passkeys can rename the ones it lists.

### Changed

- No Account or Sign in row on the home page inside the native app (#252). A request with Hotwire Native's user agent no longer gets the "Account" or "Sign in" button below "Join a game", since the native bar carries one Account button on the start page and on every pushed page. A browser is unchanged: its header keeps the link.
- Signing in from a signed-out visit to Account (#253) lands on Account. A signed-out `GET /account` still redirects to `/sign-in`, but now stores `/account` as the one fixed return path (never taken from the request), so the emailed link, the typed code and a passkey all end on Account, in a browser and in a native shell alike. A new account that started there lands on Account instead of the passkey offer. A return path an earlier page stored (a seat or host claim) is kept, not replaced. Documented in `docs/behavior/access.md`.
- Signing in from "Sign in to host a game" (#282) lands on Create a game. The signed-out home page's button now opens `/games/new` instead of `/sign-in`, and a signed-out `GET /games/new` still redirects to `/sign-in` but now stores `/games/new` as a fixed return path under the same rule as Account (#253): never taken from the request, kept when an earlier page stored a valid one, nothing stored for a JSON request. The emailed link, the typed code and a passkey all end there, in a browser and in a native shell alike; a new account that started there lands on Create a game instead of the passkey offer. Documented in `docs/behavior/access.md`.

## 0.3.1 (2026-12-05)

### Changed

- The example deployment runs the tunnel accessory on `cloudflare/cloudflared:2026.12.0`, up from 2026.11.2. That release refreshes its bootstrap before reconnecting after a region change, reports rate limits as their own error, and updates its websocket libraries. The app image is unchanged. A self-hoster picks it up with `bin/kamal accessory reboot cloudflared`.

## 0.3.0 (2026-12-05)

### Added

- Native app association (#242). `TRUCEBEARER_IOS_APP_ID` names the one iOS app an instance vouches for; set, the instance serves Apple's association file at `/.well-known/apple-app-site-association` with no session, and unset that address is a 404. A native iOS shell is offered passkeys only on an instance that names its app; any other shell sees one sentence saying passkeys work in the browser on this server, and a new account made in it lands on the home page. Browsers see no change. Documented in `web/README.md`, "Signing in", and `docs/behavior/native-shells.md`.

## 0.2.3 (2026-12-05)

### Fixed

- `websocket-driver` is upgraded from 0.9.0 to 0.9.2, which closes GHSA-7c6x-34q5-4g2j: versions before 0.9.1 kept buffering data that arrived after a socket was closed, so a client could make the server use up its memory. Action Cable, which carries the live updates, is the part of the app that uses this gem. Nothing changes on screen and no setting changes.

## 0.2.2 (2026-12-05)

### Changed

- The self-hosting notes point at a private `deploy/` folder (#240). `README.md` and the comment in `config/deploy.yml` no longer suggest leaving your server's address as an uncommitted edit: to keep a deployment, copy the config into a root `deploy/` folder, which the repository ignores, and run Kamal from there (`docs/self-hosting.md` in the repository root). A checkout set up that way is clean, so `bin/release` runs from `main` without a second worktree. No setting changes, and deploying from `web/` works as before.
- Signing in with the typed code or the emailed link, and signing out, no longer reload the page (#229). The three forms are sent through Turbo, so inside a native shell the page each leads to arrives as a normal visit: the right title, a sheet where the navigation rules make it one, and the stack reset at the start page. The host page stays live after a sign-in as before: when one of the three forms is redirected, the page ends its cable socket and the next page that subscribes opens a new one with the new cookie (`docs/behavior/live-updates.md`, "The host-flag stream"). Signing in with a passkey still reloads the page. Nothing changes on screen in a browser, and with JavaScript off the forms work as before.

## 0.2.1 (2026-12-02)

### Fixed

- The image builds again (#236). The build stage of the `Dockerfile` installs OpenSSL's headers (`libssl-dev`), which the `openssl` gem needs to compile; the gem came in with passkeys (#42). The image for `0.2.0` failed to build for want of them, so `0.2.0` was tagged and never published: the first image with the changes listed under it is the next release. A spec keeps the package in the build stage while the lockfile carries the gem. Nothing changes in the app.

## 0.2.0 (2026-12-02)

### Added

- No page header inside the native app (#215). A request with Hotwire Native's user agent gets the page without its own header, since the native bar already shows the title and Back, and the home page gets a "Sign in" or "Account" button under "Join a game" so both stay reachable. A browser's page is unchanged, byte for byte. No new setting.
- The navigation rules for the native app are served at `/native/path-configuration/v1.json` (#216), as Hotwire Native's path-configuration JSON: which pages push and which open as sheets. Any client may fetch it with no session and no cookie; it is cached for five minutes (`Cache-Control: public, max-age=300`, with a weak `ETag` and a 304 for a matching `If-None-Match`). `v1` is the version of the document's shape, so the rules change with a web release and the address does not; an instance from before this answers 404 and a shell then keeps its own rules. A spec holds the rules to the routes: every GET route is classified as a sheet, a push, the start page or not a page, a renamed or removed route fails the suite, and so does a new page nobody classified or a sheet with no rule (`docs/behavior/native-shells.md`). No visible change in a browser, and no setting.
- Board flags reach the host page live (#170). When a seat flags the board, or the host dismisses a flag or fixes the board, every open host page of the game shows or drops the banner without a reload, over a host-only stream that sends a content-free refresh: the note is never on the wire. Only the game's host account can subscribe, which the cable connection checks from the sign-in cookie, so a seat holding a copy of the page's stream name is turned away. Signing in (the code form, the emailed link, a passkey), signing out and the host page's Dismiss button now end in a full page load, so the live connection is made with the right cookie. No new setting.
- API reference (#182). `bin/yard` builds an HTML reference of the rules engine, the models and the access concerns from YARD tags into `doc/`, which git ignores; a spec keeps the public objects of those files documented and the build free of warnings. YARD is a development-only dependency. No visible change.
- Behavior documents (#182). `docs/behavior/` describes what the app does, one file for each area, replacing the specs written before 1.0, which are being folded into it. Games and joining, the access rules for seats and the secrecy rules are written; the other areas follow in the next pull requests. Code comments and tests point at the documents instead of at a spec number, and `spec/docs/doc_pointers_spec.rb` checks that every pointer leads to a real heading. No visible change.
- Retreats, builds and disbands (#46, #135, #144). Players order retreats, builds and disbands on their phones, with the same pickers and unit rows as moves. The phase after each reveal comes from the rules engine: a retreat phase opens only when a unit was dislodged, an adjustment phase only when a power has builds or disbands to make, and supply centers change hands at the end of a fall without a hand edit. A seat with nothing to order is told so and shows "Nothing to do" in the status list, a third state read from the position alone. A solo victory ends the game with a "Game over" page that names the winner; final standings and ending a game are #50. `.adjust-count` shows how many builds or disbands are due and how many are chosen.
- Correcting a phase after the reveal (#47). The host can reopen the most recently revealed phase from the host page, behind a confirmation that says what will be discarded: the next phase is removed with its saved orders, and the reopening is recorded with the results it replaced. Every phone is told, the players and the host (by step-in) correct the orders, and the host reveals again; results revealed again say so and mark each result that changed with `.changed-marker`. It works for movement, retreat and adjustment phases and for the phase that ended the game. Only the latest revealed phase can be reopened, and a seat cannot reopen its own orders. A fix to the board alone stays with "Edit the board".
- Accounts and sign-in (#42). A person can make an account, with an email address and an optional name, and sign in with a passkey or with an emailed link and a typed code. No password is stored. The first emailed link or code makes the account; the account page adds or removes passkeys, sets the name, signs out and signs out of other devices; a lost passkey is recovered by email. Sessions last 30 days from last use. An instance with no mail server writes the link and code to its log, and `bin/rails sign_in:link EMAIL=...` prints a link. Mail and the passkey origin are set by `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM`, `TRUCEBEARER_SMTP_PORT`, `TRUCEBEARER_SMTP_USERNAME`, `TRUCEBEARER_SMTP_PASSWORD` and `TRUCEBEARER_PASSKEY_ORIGIN` (`web/README.md`, "Signing in"). Guest play and the host link are unchanged. Adds the `webauthn` gem.
- Pull request media (#162). `bin/pr-media` runs system specs tagged `media: true` with `MEDIA=1` to capture phone-width screenshots and ffmpeg-built GIF/MP4 clips, and publishes them to `pr-media/<number>/` on an orphan branch for the pull request description; normal runs and CI skip it.
- Absent players (#48). A power nobody holds shows "Absent" in the status list and "Absent: nobody holds it" on the reveal screen, and the host can step into it like any other seat, then hand it to a player later with Reissue. A power that sends nothing is in civil disorder: the rules' defaults apply to it, and the app says so.
- The game history and ending a game (#50). One history page for every seat and the host (`/games/:id/history`) lists every revealed phase, newest first, each linking to its results, with the event log under it: step-ins, seat reissues, board changes and reopenings, each with its time and never an order. A reopening's row links to the results it replaced, and the host also reads the open phase's events and what a removed phase held. The page brings the timeline (`.timeline`), the event log (`.event-log`) and the final standings table (`.sc-table`) to the style guide. The host can end a game by a draw the table agreed, from the host page behind a confirmation that gives the same count of saved orders as a reopening's; every phone is told, the game is over with no winner, and a game over, by a win or a draw, shows its final standings. Reopening the last phase withdraws a draw and the history keeps its row. A board flag from #49 is a row too, with its power, its time and how it ended, and never its note.
- Noticing and fixing board drift (#49). Each seat page now has a "Check the board" section that lists that power's units and supply centers as the app holds them for the open phase, and a one-tap "This doesn't match the table" flag with an optional one-line note. The host page shows a banner for each open flag, naming the power and showing the note, with a link to the position editor and a Dismiss button. A board edit that touches the flagged power, or a dismissal, ends the flag, and the seat is told which. A flag stays with its phase through a reveal and a reopening, and every flag and how it ended is stored so the game history can list it. Nothing new is sent over the live stream, and the note is kept out of the logs. A live push of a flag to the host is a follow-up.
- Hosting with an account (#43). A game's host is now an account: creating a game needs sign-in, the new-game form is for signed-in accounts only, and the host controls work on any phone the account signs in on and stop on a phone when that phone signs out (the account's other phones stay hosts until they sign out too, or "Sign out of other devices" ends them). A playtest game made before accounts is claimed once: a signed-in account that opens its host link (or whose browser still holds the old `host_` cookie, which lists the game under "Claim your games" on the home page) sees a page naming its email address and a "Claim this game" button, and the claim retires the link. The home page lists the games an account hosts, marked "You host this game", and a signed-in account with no games sees a short `.empty-state` sentence; a signed-out visitor sees "Sign in to host a game". The maintainer can attach or reassign a game with `bin/rails games:assign GAME=<public id> EMAIL=<address>` (on Kamal, `bin/kamal app exec 'bin/rails games:assign GAME=... EMAIL=...'`). `README.md` has a "Hosting a game" section for it all.
- Claiming a guest seat with an account (#44). A guest who joined by QR code can claim the seat their phone holds with their account, in one tap from a callout on the seat page, so the seat opens on any device the account signs in on. The cookie keeps working, one account holds one seat in a game, and a host's reissue ends the claim. The account page lists the claimed seats, with Open and Release. Joining and playing still need no account, and order secrecy is unchanged.
- Claimed seats on the home page (#181). A player who claimed a guest seat with an account finds that game under "Your games" on the home page from any browser where the account is signed in, with no seat cookie: the card shows the player's power and opens the seat page. A game the account also hosts is one card, a released or reissued seat no longer lists its game, and the home page still shows no order. A playtest game that a browser's old host cookie lets it claim stays under "Claim your games" there.
- A warning on the reveal screen when a board flag is open (#171). The host's reveal screen names each open flag of the phase above "Reveal orders": the power, when it was raised, the player's note, a link to the position editor and a Dismiss button, built from the `.drift-flag` block of #49 with no new CSS. Dismiss on that screen brings the host back to it. The reveal still works with flags open, and a reveal never ends a flag. The screen is `no-store`, because it can hold a note, and it shows no order.
- The design system is complete for 1.0 (#83). `/styleguide` has a section for every part of the catalog: a new "App frame" section shows the header with its account link, the game card has its claim form from the home page, and the host's reading group of the results opens with an absence note. The catalog says which parts no screen uses yet (the choices and the field error) and that the other partials are built from catalogued parts. The README has a checklist for checking the whole style guide on a real iPhone, which is the maintainer's pass and the last box of #83.

### Changed

- The results and the reveal read by phase type (#46). A dislodged unit is no longer "settled by hand": the host's banner says it retreats or disbands in the next phase, and retreat, build and disband rows have words of their own, with "Removed (no order given)" for a unit the engine disbanded. The reveal's confirmation says what happens to the unordered units of a movement, retreat or adjustment phase.
- The reveal page says "Until the next reveal, you can reopen this phase to correct it." instead of "This cannot be undone." (#47). A phone on the order screen of a phase that a reopening removed is sent to its seat page instead of a "We can't find that page" screen.
- The reveal screen and the results say what civil disorder did (#48). The reveal names each waiting power as "Not submitted" or "Absent: nobody holds it", and the results open a power's group with a short note on what the defaults did to it, or "Entered by the host." when the host ordered a power nobody held.
- The host page's History moved to the game history page (#50). The host page has a "Game history" link in its place, and the reveals, step-ins, reissues, board changes and reopenings it listed are rows of that page, for the host and, once their phase is revealed, for every seat.
- The stylesheets are 2,709 bytes lighter, 32,086 in all (#174), so the next screens have room under the unchanged 34 KB limit. Comments that repeated the design-system page are shorter, shared rules are merged, and declarations that repeated the reset or another rule are gone. Nothing looks different: the computed style of every element on `/styleguide` and two game pages is the same, apart from one `gap` on a block that drew nothing.
- The host link and the host cookie no longer grant host rights (#43). Only the signed-in account that hosts a game is its host; a new game has no host link, and an unclaimed playtest game's link only leads to the claim page. `TRUCEBEARER_PASSPHRASE` is now optional: set, the new-game form asks for it as before; unset or blank, the form has no passphrase field and the "Creating games is turned off" page and its log warning are gone.

### Fixed

- Reopening a phase could pass its checks from the query cache (#168). The checks under the lock (the phase to reopen, the chain and the latest revealed phase) now read from the database, as declaring a draw does, so a reveal that commits after the controller's own checks and before the lock is refused instead of reopening an earlier phase and removing the phase that reveal opened.
- The final standings of a draw declared during a fall retreat phase counted supply centers before that autumn's change of ownership (#175). They now count them after it, through the rules engine; a draw in any other phase reads as it did, and a center that a dislodged unit would have retreated onto is not counted for it.
- The pressed look on touch, and long presses (#193). A quick tap now shows the pressed look in Mobile Safari, because the page registers a passive `touchstart` listener on the document (Safari applies `:active` on touch only then). Pressing and holding a button, tile, choice, segmented option, list row or game card no longer selects its text, and a game card or tappable list row opens no link preview or menu. Ordinary links and text fields behave as before.
- The position editor told the host that saving an owner edit keeps every seat's saved orders, in an adjustment phase too (#200). There, saving an owner edit clears them, as the banner after saving always said. The owners form and the board page's intro now say so before the host saves; in other phases the wording is as it was.

## 0.1.0 (2026-11-30)

### Added

- The release process (#54). `bin/release` moves the Unreleased entries below under a dated version, commits `Release web-vX.Y.Z` and creates the annotated tag, and never pushes (`--dry-run` shows the plan first). `config/deploy.yml` now pulls the published image by version instead of building on the deploy machine: `bin/kamal deploy --skip-push --version=X.Y.Z`, with the registry login read from the deploy machine's environment.
- The base: a Rails 8.1 app with Turbo and Stimulus, no build step, SQLite with Solid Queue, Solid Cache and Solid Cable, and a mobile-first stylesheet with a cold-war look, a base page layout and a styleguide page in development (#20, #81). The `Dockerfile` builds the image Kamal and the self-hosters run.
- The adjudicator boundary (#19). Every call to the rules engine goes through `RulesEngine`, positions, orders and results are stored as the gem's hash form so any phase can be replayed, and a spec fails when other code names the gem. The app pins `trucebearer-adjudicator` at the tag `adjudicator-v0.3.0` (#29, #45).
- Creating and joining a game (#21). A host creates a game with the playtest passphrase, gets a host link, and shares a QR code and a join code; players claim a seat on their phones as guests. Host and seat links carry a secret token. The host can reissue a seat's link and close the game. A game can carry a name (#121).
- The phase lifecycle (#22). A game has an open phase that stays open until the host reveals it. Nobody, the host included, sees another seat's orders before the reveal; the reveal adjudicates the phase through the gem, stores the result and opens the next phase, and a double tap or a second tab never adjudicates twice.
- Order entry (#23). Each player enters secret orders on their own phone with pickers that offer only legal choices, so a whole power can be ordered in about a minute. The draft of one order is kept in the page address, so a dropped connection loses at most the order being made.
- Live status (#24, #105). The seat page and the host's controls show which powers have submitted and update on every phone over Action Cable; a phone that wakes or reconnects is caught up.
- Revealing results (#25). The host reveals the orders and results of a phase to every phone at once, as text, and every open page switches to the results without a tap.
- Step-in (#26, #104, #112). The host can enter orders for another seat, the seat's owner is told when and by whom, and the host page keeps one History of reveals, step-ins and reissued links.
- The position editor (#27). The host fixes the board by hand: adds, moves and removes units, sets who owns a supply center, and sets the season and year, with every change checked against the map.
- Coming back to a game (#28). The home page lists the games a phone belongs to and opens each one's current phase, so a game resumes in a later session.
- The "About this instance" page (#51), linked from every page: the source link AGPL section 13 asks for, the version and commit of the build when it says it is a published release, the operator's contact, and the operator's description of any modifications (`TRUCEBEARER_MODIFICATIONS`, `TRUCEBEARER_MODIFIED_ON`, `TRUCEBEARER_OPERATOR_CONTACT`, `TRUCEBEARER_SOURCE_URL`).
- The brand icons and the web app manifest (#52), and the interface's glyphs as inline icons (#82).
- Self-hosting on a home lab (#30). A Kamal deploy to one VM behind a Cloudflare tunnel, with the tunnel's client as a Kamal accessory, the host name and live-update origins taken from the deploy machine's environment, and the databases on a Docker volume. `web/README.md` has the steps.

### Changed

- The Docker image carries the label `service="web"`, which Kamal checks on every image it pulls instead of builds (#54).
