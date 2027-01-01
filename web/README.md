# Trucebearer web app

The Rails app that players and hosts use at the table. Agent instructions are in `AGENTS.md`; the technical decisions are in `../docs/architecture.md`.

- Set up: `bin/setup`
- Run the tests: `bundle exec rspec`
- Run the app: `bin/rails server`

## API reference

`bin/yard` builds the app's API reference (the rules engine, the models and the access concerns) into `doc/`, which git ignores. See `docs/README.md`, "API reference".

## Checking the style guide on a phone

Desktop Chrome cannot show how Mobile Safari treats zoom, touch, the toolbar and the notch, so this pass is done by hand, on a real iPhone. It is the last box of Issue #83 and covers the four checks of Issue #71 (field text of at least 16 pixels, the pressed state and double-tap, the sticky action area, and the safe-area insets; `docs/design-system.md`, "Checks on a real phone") over the whole style guide, including the parts the 1.0 screens added.

**Reaching `/styleguide`.** The style guide exists only in development and test (`config.x.styleguide`), never in production, and no page links to it.

1. Put the phone on the same Wi-Fi network as the Mac.
2. Start the server so that it listens on the network, not only on `localhost`: `bin/rails server -b 0.0.0.0`.
3. Find the Mac's address, for example `ipconfig getifaddr en0`.
4. In Mobile Safari open `http://<that address>:3000/styleguide`. Use the number, not a `.local` name: development allows any IP address as the host, and a name may be refused.

Do each check in a normal Safari tab (the Home Screen step under "Sticky action area" is the one exception), then reload and repeat the ones that depend on the toolbar in landscape.

- **No zoom on focus.** Tap every kind of field: the text, email, number, search, select and text area in "Form fields", the code field in "Notice page", and the note field in "Board check". The page must not zoom in on any of them.
- **Pressed state, double tap, pinch.** Press and hold without lifting on a button of each kind (primary, secondary, danger, a link used as a button), a tappable list row, a game card, an open power tile and a choice (the segmented option has no pressed look of its own, so leave it out). Each shows a pressed look: a different fill and an inset ring on the edge. A quick tap, without holding, must show the pressed look too. A long press on any of them must select no text, and on a game card or a tappable list row it must open no link preview or menu. The segmented option has no pressed look, but it too must select no text on a long press. Double tap on a button: the page must not zoom. Then pinch the page: it must still zoom in and back out.
- **Sticky action area.** The Back and Send buttons at the foot of the page stay at the bottom edge of the screen while you scroll to the top and back to the bottom, as Safari's toolbar hides when you scroll down and shows when you scroll up. Their labels are never covered or cut, and nothing at the end of the page hides behind them. Then add the site to the Home Screen and open it from there: on a page longer than the screen the buttons are at the end of the page, not pinned, and everything above them scrolls into view.
- **Safe areas, portrait and landscape.** In portrait the header clears the notch or Dynamic Island and the action area clears the home indicator. Turn the phone to landscape, both ways: the header, the page's text and the action buttons stay clear of the notch and of the rounded corners. Look at the "App frame" section's header copy too.
- **The 1.0 parts.** The text of each stays inside the screen, and the page never scrolls sideways at any point: the long unbroken words in "Prose" and "Key-value list", the event log, the timeline, the supply-center table and the unit rows. Check that the glyphs sit before their words and read clearly in "Banner", "Seat status" and "Results", that the segmented toggle can be set with a thumb, that the footer link, the timeline rows and the callout's buttons are easy to hit, and that the two QR cards are sharp (they point at `example.org`, and another phone's camera should read them).

Write the result on Issue #83: pass, or what failed and on which iPhone and iOS version. Open each failure as its own Issue.

## Hosting a game

A game's host is an account. Sign in (the "Sign in to host a game" button on the home page goes to Create a game, which sends a signed-out phone to `/sign-in` and brings it back to Create a game once it has signed in; "Signing in" below has the details), then "Create a game" makes a game that the account hosts. The host controls work on any phone the account signs in on, not only the one that made the game, and they stop on a phone when that phone's session signs out. Signing out ends only that phone's session: the account's other phones stay hosts until they sign out too, or until "Sign out of other devices" ends them. Nothing else grants them: a seat cookie, a step-in cookie, a copied link and the old `host_` cookie are all strangers on the host page. Joining and playing in a game that already exists needs no account.

**Who may create a game.** Any signed-in account may, unless the instance is invite-only. With `TRUCEBEARER_INVITE_ONLY` set to `true` (or `1`, `yes`, `on`), only an admin, an invited account and an account that has already hosted a game may; anyone else is told that creating games is by invitation. Unset, blank or `false` (or `0`, `no`, `off`), the instance is open, and any other value stops the app at start so that a typo never leaves it open. Joining, playing, claiming and hosting a game that already exists are the same either way. For Kamal deploys it is read from the deploy machine's environment into `env.clear` in `config/deploy.yml`. "Admins and invitations" below says how to let people in.

**Claiming a playtest game.** A game made before accounts has no host account, and its host link (`/games/<id>/host-link?token=...`) is the only proof that someone hosted it. The host link no longer grants host rights. Opened by a signed-in account, it shows a page that names the account's email address and has one button, "Claim this game". Pressing it makes that account the host, once: the link is erased in the same step, so after a claim it works for nobody else, and the claimer's old `host_` cookie for the game is removed. Opened signed out, the page says to sign in first and brings the person back to the claim page afterwards (for up to 30 minutes, on that browser). A browser that still holds the host's `host_` cookie for a game needs no link: the home page lists the game under "Claim your games", and the claim page it opens works the same way and carries no token. A cookie that is no longer valid, or belongs to a game that has been claimed, opens nothing. The account that already hosts a game is sent to its host page by the old link instead.

**A host who signs in on a player's phone.** When a signed-in host account opens the game on a phone that holds another power's seat cookie, the phone is sent to the step-in confirmation and that seat cookie is deleted, as the old host cookie did in the playtest. A seat link opened by a signed-in host account stores nothing.

**The maintainer attaches a game.** `games:assign` sets a game's host account to the existing account with an email address and erases the game's host link. It works for a playtest game nobody has claimed and for a game that already has a host: the previous host becomes a stranger on it. It is the way to attach a game whose host lost both the link and the cookie, and the way out for a lost account.

```sh
bin/rails games:assign GAME=<public id> EMAIL=<address>
bin/kamal app exec 'bin/rails games:assign GAME=<public id> EMAIL=<address>'   # on a Kamal deploy, from web/ on the deploy machine
```

`GAME` is the twelve characters after `/games/` in the game's address, and `EMAIL` is the address of an account (any capitalization). The task prints one line naming the game and the address. It exits with an error and changes nothing when no game has that public id, or when no account has that address (it never makes an account and sends no mail, so ask the person to sign in once first). A page the previous host already had open keeps receiving the status and results updates it was drawn with, and the content-free board-flag refresh, until it is reloaded, since those streams carry no orders.

When the host steps into another seat, the seat's owner is told the time ("The host entered your orders at 8:42 PM EST"). Set `TRUCEBEARER_TIME_ZONE` to a zone name such as `America/New_York` to show that time at the table's own clock. It is read each time a page is drawn, an unset or unknown name means UTC, and the zone's abbreviation is always shown. It is not a secret: for Kamal deploys it is under `env.clear` in `config/deploy.yml`.

Seat links carry a secret token in the query string, and a host link that has not been claimed yet carries one too. Proxy and tunnel logs, and browser history, may keep those links. A seat's token can be reissued by the host; share a seat link only with the player it is for.

## Admins and invitations

An admin is an account that can invite hosts and see who hosts and which games there are. Only someone with access to the server makes one; no page does. Ask the person to sign in once first, then:

```sh
bin/rails admins:add EMAIL=<address>
bin/kamal app exec 'bin/rails admins:add EMAIL=<address>'   # on a Kamal deploy, from web/ on the deploy machine
```

`bin/rails admins:remove EMAIL=<address>` takes the mark away and withdraws the invitations that admin sent which nobody has used. Both tasks exit with an error when no account has the address.

**Turning invitations on.** Set `TRUCEBEARER_INVITE_ONLY` to `true` to hold game creation to admins, invited accounts and accounts that have already hosted ("Hosting a game"). With it on and no admin, nobody new can be invited: new accounts are told that creating games is by invitation, and the log says to run `admins:add`. Accounts that have hosted still create games.

**Upgrading from a version with a shared passphrase.** Set `TRUCEBEARER_INVITE_ONLY` with or before the upgrade: the passphrase is no longer read, so without the setting any signed-in account can create a game. Accounts that already host keep that right. The old passphrase secret can go from your environment, and from `env.secret` and `.kamal/secrets` in a private copy of the deploy files.

**Inviting.** An admin's account page links to the admin area, `/admin`. "Invite a host" emails an invitation (with mail set up, "Signing in") or makes a link, shown once with its QR code, to send yourself; the app sends no text messages. An invitation works once, for 14 days, for whoever accepts it first, so treat a link like a key until it is used. The person opens it, signs in (which makes an account if they have none) and presses "Accept invitation". An admin can withdraw an unused invitation and delete the record of a finished one; finished records are deleted 30 days later anyway. One admin can send 20 invitations an hour, and one address gets at most 3 emailed invitations a day.

**Who can host, and which games there are.** "Hosts" lists the accounts that may create games and how each got the right, and can take it from an invited account that has never hosted. "Games" lists every game with its host, date, phase and state. Neither shows a seat, an order, a join code or a player's name, and nothing on them changes a game.

## Deleting an account

A person deletes their own account from their account page, under "Delete your account", and proves it is them with an 8-digit code sent to their address. Games keep every order and result (`docs/behavior/access.md`, "Deleting an account").

On a server with no mail server the code is written to the log instead, as `Account deletion code for account <number>: <code>`, with no address. Give a code only to someone you know is the account's owner, never just to whoever holds the phone: it deletes the account for good, and a phone left signed in is what the code is there to stop. Look up the number of their account and give them only the code on the line with that number:

```sh
bin/rails runner 'puts Account.find_by(email: Account.normalize_email(ARGV[0]))&.id' <address>
bin/kamal app exec 'bin/rails runner "puts Account.find_by(email: Account.normalize_email(ARGV[0]))&.id" <address>'   # on a Kamal deploy
```

Someone who asks by email to have their account deleted can be deleted by whoever has access to the server. Games keep every order and result; only the person's account, address, name and passkeys go (`docs/behavior/access.md`, "Deleting an account").

```sh
bin/rails accounts:delete EMAIL=<address>
bin/kamal app exec 'bin/rails accounts:delete EMAIL=<address>'   # on a Kamal deploy, from web/ on the deploy machine
```

A game the person hosts that is still going needs a choice. Without one the task lists each such game's id and the powers that could take it over, and changes nothing. Then run it again with `HAND=<game id>:<power>,...` to hand games on, and `RETIRE=1` to retire every running game `HAND` does not name. The only admin can't be deleted: add another first. For an address with no account, the task removes what holds it and says how many records that was. It never prints an address.

**What still holds the address afterwards.** Backups made before the deletion, and old log lines: on a server with no mail server, every sign-in wrote the address to the log. Keep or clear them as your privacy policy says. A rate limit may keep a hash of the address in the cache database until the cache drops it.

**Upgrading to the release that has this.** Take a backup first: rolling the release back loses the record of which games were handed on. The upgrade rewrites the database once, so that rows deleted earlier leave the file. It needs free disk space of up to twice the size of the database and takes well under a second on a small one. Once the upgrade is done and the old server has stopped, run `bin/rails accounts:wipe` once (`bin/kamal app exec 'bin/rails accounts:wipe'`): the old server was still serving while the database was rewritten, and what it deleted then stays in the file.

**Going back to the release before** leaves the new database in place, and that release reads it with these differences:

- A game left without a host stays without one, and the admin's list reads "No host yet".
- An invitation whose sender is gone makes the admin's invitations page fail. Find its id with `bin/rails runner 'p Invitation.where(sent_by_id: nil).ids'` and delete it at `/admin/invitations/<id>/delete`, or deploy the new release again.
- In a game that was handed on, the first seat counts as the host's own. The new host, opening their own seat, is asked to step into it.
- An account that took a game over may create games, and running `games:assign` on such a game marks the account as having hosted for good.

## The position editor

The host fixes the board by hand: the host page has an "Edit the board" link next to "Reveal orders". It adds, moves and removes units, sets who owns a supply center, and sets the season and year of the open phase, one change at a time, each on its own page. The rules engine checks every change against the map and refuses an impossible board in plain words. An edit that moves units (add, move, remove) clears every seat's saved orders and submissions for the open phase, and each seat sees a notice with the time; an ownership or date edit keeps them. The host sees no order there, and never a count. Every edit is written to the game's history, in the host page's History list, which also holds the reveals, step-ins and reissues, oldest first.

## Coming back to a game

Open the home page on the phone that played before. It lists the games that phone belongs to as cards (the game's name, the open phase, and your power; a game with no name shows when it started instead, and a named card says when it started too), and each card opens that game's current phase. The page looks at every `seat_` cookie the phone sends and lists only the games whose signed cookie verifies. A signed-in account also sees every game it hosts (the newest 40), marked "You host this game", on any phone and without a cookie, and every game it holds a claimed seat in (the newest 40), with your power and no host line. A game appears once, however it is found. A phone that still holds the old `host_` cookie of a playtest game nobody has claimed lists it under "Claim your games", as a card that opens the claim page; it is not listed as a game to play until it is claimed (see "Hosting a game"). A signed-in account with no games and no cookies sees a short sentence in place of the list, and a signed-out phone with no cookie sees "Sign in to host a game" and "Join a game". The page sets or removes no cookie. A host account that opens the old host link on a phone that holds the host's own seat lands on that seat; on a phone with no seat, or with a seat that is not the host's own, the link lands on the host page, and the host takes the host's own seat back by claiming it in the browser or app that still has it, or else by reissuing it, which clears that seat's saved orders for the open phase. A player whose seat is in another browser or app claims it there ("Signing in") and signs in where they want it, which keeps the saved orders; a player whose seat is nowhere asks the host for a new QR code. The card's date is shown in the zone `TRUCEBEARER_TIME_ZONE` names (UTC when unset). A game can be named when it is created: the create page has an optional "Game name" field of up to 40 characters, cleaned of stray whitespace and invisible characters, and a game with no name shows when it started. A name is shown only on that game's card and the host page, to phones that already belong to the game. It can't be changed after the game is created.

## About this instance

`/about` is linked from the footer of every page. It shows the build, what the operator says about changes, the operator's contact, where the source is, the license map, the copyright and no-warranty notice, and the disclaimer (read from `NOTICE`, which ships in the image). No setting removes the page or the link.

**The build.** The image published for a release carries two build arguments, `TRUCEBEARER_VERSION` (the version without the `web-v`, for example `0.3.1`) and `TRUCEBEARER_COMMIT` (the full 40-character commit the tag points at). When both are well-formed the page says "This build says it is the release web-v0.3.1" and links the tag and the commit, so a reader can compare them on GitHub. When either is missing or malformed it says "This build does not claim to match a published version" and shows neither value. These values prove nothing: whoever builds or runs the image can set any value, so the page is only as honest as the operator. A local `bin/kamal` build never passes them, so it shows the "does not claim" text. If you build from a checkout of a tag, uncomment `args:` and the two `TRUCEBEARER_` lines of the `builder.args` example in `config/deploy.yml` (leave its `RUBY_VERSION` line commented) and give the two values.

**What you must say if you changed the program.** The license adds a term (`NOTICE`): a modified instance has to say so, briefly describe the changes and give the date of the latest one, on the page that offers its source. Configuring the app through the variables in the table below, changing deployment files that do not change what the program does, and moving to another published version are not modifications. Changing or updating any other dependency is one, so `bundle update` counts. If you modified the program or its gem, set `TRUCEBEARER_MODIFICATIONS`, `TRUCEBEARER_MODIFIED_ON` and `TRUCEBEARER_SOURCE_URL`. Without a source URL the page says the operator has not said where the source of the modified version is, and never offers the project's repository as yours. The page cannot detect changes on its own.

**Contact.** `TRUCEBEARER_OPERATOR_CONTACT` is optional for everyone, modified or not: set it to how people at your table can reach you.

**Writing the values.** Each is one line of plain text: line breaks and runs of spaces collapse to one space, and nothing is read as markup. `deploy.yml` encodes them, so quotes, colons and `#` are safe. Avoid `${` followed by a name in a value: Kamal puts the value on the `docker run` command line, where the server's shell expands it. A variable you leave unset reaches the container as an empty string, or Kamal passes only its name and Docker fills it from the server's own environment if it has one, which does no harm. Write a host name with non-ASCII letters in its ASCII (punycode) form, or the source URL is ignored.

## Privacy policy and terms

You can link your own privacy policy and terms of service. The app holds no policy text and writes none: you write and host the pages, and give the app their addresses.

`TRUCEBEARER_PRIVACY_URL` and `TRUCEBEARER_TERMS_URL` are both optional and neither is secret. Each must be an `https` address with no user name and no space in it. With neither set, the app looks as it does without them.

**What shows.** The footer of every page and the About page link each one you set. Three pages also link them in a sentence: the sign-in page, the "Sign in as" page that an emailed link opens, and the "Pick a power" page where a guest joins. Setting `TRUCEBEARER_TERMS_URL` puts the sentence that a person agrees to your terms on those three: "By signing in you agree to the terms of service." on the first two, and "By joining you agree to the terms of service." on "Pick a power". Setting `TRUCEBEARER_PRIVACY_URL` adds "Read this server's privacy policy." The app records no answer from anyone, and not every way in passes one of those pages: a seat link or a reissued seat's QR code shows no sentence, and nobody already signed in or seated when you set an address is asked again.

**Writing the addresses.** Use a host name other than the app's own, so that a native app opens the page in its in-app browser. Write each address in ASCII: an international host name in its punycode form, and other letters percent-encoded. The note on `${` under "About this instance" applies here too. A link that does not show was refused or did not reach the container. If you deploy from your own copy of `config/deploy.yml`, add the two lines under `env.clear`.

## Signing in

Hosting a game needs an account (see "Hosting a game"); playing does not. A guest who joins by QR code plays exactly as before: guest play is unchanged, and an account's session cookie is separate from every game cookie.

An account is an email address, an optional name and its passkeys. No password is ever asked for or stored. The `/sign-in` page offers two ways in: a passkey (your fingerprint, face or screen lock, with no email typed), and an emailed link with an eight digit code to type instead. The first emailed link or code makes the account, and the page that follows offers to add a passkey. A session lasts 30 days from its last use. The account page, `/account`, shows the passkeys, lets a person add or remove one, set a name that only they see, sign out, and sign out of other devices.

**Claiming a seat.** A guest seat is held by a cookie. A signed-in guest can claim the seat their phone holds from the callout on the seat page, and the seat then opens on any device where the account signs in. This is also how a seat joined in the browser gets into an app on the phone's Home Screen, which keeps its own cookies. The phone's cookie keeps working, an account holds one seat in a game, and a host's reissue of the seat ends the claim. The account page lists the claimed seats; "Release" lets go of one and touches nothing else. The home page lists the games whose seats the account claimed, on any device where it is signed in, until the seat is released or reissued. Joining and playing never need an account.

**Mail.** The app sends sign-in mail only when `TRUCEBEARER_SMTP_ADDRESS`, `TRUCEBEARER_MAIL_FROM` and `TRUCEBEARER_HOST` are all set (the table under "Self-hosting on a home lab" lists them, with `TRUCEBEARER_SMTP_PORT`, `TRUCEBEARER_SMTP_USERNAME` and the secret `TRUCEBEARER_SMTP_PASSWORD`). The emailed link is built from `TRUCEBEARER_HOST`, never from the `Host` header of the request, which a stranger controls. The mail goes by STARTTLS on port 587, or by implicit TLS on port 465, with the server's certificate checked; a plain relay on port 25 is not supported. If a mail setting is given but mail is still off, the app logs one warning when it starts and says what is missing.

**With no mail server.** The app then sends nothing and writes one line to its log, at the info level, with the address, the link and the code. So the log holds sign-in secrets: whoever can read it can sign in as anyone who asks for a link. To get a link for an address yourself, run `bin/rails sign_in:link EMAIL=you@example.org`, and on a Kamal deploy `bin/kamal app exec 'bin/rails sign_in:link EMAIL=you@example.org'`. It prints one link that works once for 15 minutes, with no code (without `TRUCEBEARER_HOST` it prints only the path, and says so). Once someone has a passkey, email is not needed.

**The passkey origin.** A passkey belongs to the site's name. `TRUCEBEARER_PASSKEY_ORIGIN` is the one origin passkeys are made and checked for, such as `https://play.example.org`: a scheme and a host, no path and no trailing slash, and the app stops when it starts with anything else. Unset, it is `https://` and `TRUCEBEARER_HOST`; with neither set, it is the address the page was served from, and then the check rests on the browser alone, so set it on an instance that strangers can reach. Choose it once: changing it later makes every passkey made under the old one unusable. The emailed link still signs everyone in, and they can add a new passkey.

**Naming a native app.** `TRUCEBEARER_IOS_APP_ID` names the one iOS app the instance vouches for, such as `ABCDE12345.app.trucebearer.ios` (the Apple team ID, a dot, and the app's bundle identifier). Set, the instance serves Apple's association file at `/.well-known/apple-app-site-association`, which lets that app use the instance's passkeys and open its links. Apple's servers fetch the file when the app is installed and about once a week afterwards, so a change reaches phones within about a week. Unset, the address is a 404 and a native shell sees the emailed code and one sentence saying that passkeys work in the browser on this server; browsers see no difference either way. On a self-hosted instance this only helps with an app you build and sign yourself, with your own domain declared in it. The project does not support such builds.

**A lost passkey.** Sign in with the emailed link, open the account page, Remove the lost passkey (a confirmation page, which also signs every other device out of the account) and add a new one. There are no recovery codes: the email address is the way back. On an instance with no mail, the rake task above is.

**Limits.** Asking for a link is limited to 10 requests in 3 minutes for one client, and to 5 in 15 minutes and 20 a day for one address, counted whether or not the address has an account. A code is checked against 10 wrong tries a day for one address. A stranger who keeps asking for someone's address can therefore keep that person from getting a link for a while; a passkey, or the rake task, is the way past.

**Why one new gem.** `webauthn` does the part of passkeys that must not be written by hand: reading and checking what a phone sends. Rails has no passkeys of its own yet. Only the `Passkey` model and the `PasskeyCeremonies` concern name it, so a later move to Rails' own passkeys is a contained change. The browser side uses the browser's own JSON helpers and one small Stimulus controller, with no JavaScript library.

## Live updates

The seat page and the host's controls show which powers have submitted, and update on every phone without a reload. The updates travel over Action Cable (Turbo Streams over Solid Cable). A message holds only the seven submitted states and nothing else; Solid Cable keeps each message for a day, so that is all it keeps.

When the host reveals a phase, every open seat page, host page, order screen and picker step also switches to the results without a tap. The message that does it is a Turbo refresh with no content at all, sent on a second stream per game (`results:<game id>`), and each phone then reloads its own page through its normal, authorized request, so what it shows is decided by the same checks as any page load. Solid Cable keeps that message for a day too, and it holds nothing. A phone that was asleep or offline shows the old page until its socket comes back; a reload is always right.

A phone that wakes or reconnects is caught up as it resubscribes, without waiting for the next change. Three small channel classes do it, `SeatStatusChannel` for the status list, `ResultsChannel` for the reveal and `HostFlagsChannel` for the host's board-flag banners (no JavaScript is involved: the browser's own client resubscribes, and the pages name the channels through Turbo's `channel:` option). A page that subscribes with the signed status name is sent the current seven rows, built by the same method and partial as every broadcast, so it carries exactly what a broadcast carries. The signed results name says what the page was drawn as: in a game that is going on, the number of its phase, and a phone whose page is for a phase that has been revealed since is sent the same content-free refresh, so it redraws for the next phase. In a finished game, the pages that say how it ended (the seat page, the host page, the history and the last phase's results pages) name the ending, and are sent the refresh once the host has reopened it. The host-flag stream sends the same content-free refresh when a seat raises a board flag or the host dismisses or fixes one, and only the game's host account can join it: the socket's account is read from the account cookie, so a name copied from a host's screen is no use to anyone else. A name that does not verify, or names anything else, gets nothing. What is still not caught up: a page with no stream (the reveal confirmation, the other results pages, a stepped-in screen, all correct as loaded), a refresh that Turbo drops while the phone is in the middle of a navigation (the socket never dropped), and a change that lands in the few milliseconds between the snapshot being read and the stream going live, which the next change or a reload repairs.

The browser opens the socket from the page's own address, and Action Cable accepts it only from the origins it knows. The socket carries the account cookie, so this check is also what keeps another site from opening a socket as a signed-in host. Set `TRUCEBEARER_CABLE_ORIGINS` to the other origins that may open it, separated by commas or spaces, for example `https://play.example.org` (written in lowercase, as a browser sends it). It is not a secret, so for Kamal deploys it is listed under `env.clear` in `config/deploy.yml`.

When it is unset or blank, Rails' own default applies: only a socket opened from the address the app is served at (`https://` plus the `Host` header, because the app assumes SSL behind its proxy) is accepted. A deployment where players reach the app at that address works with nothing set. Where they do not (a proxy that rewrites the `Host` header, or a second public name), the socket is refused and the log says "Request origin not allowed". Nothing is shown to the player: every page is still correct whenever it loads, and only the live updates are missing. Forgery protection is never switched off.

## Self-hosting on a home lab

This is how the playtest runs: one VM, deployed with Kamal, behind a Cloudflare tunnel whose client, cloudflared, runs on the same VM as a Kamal accessory. The tunnel ends TLS and sends plain http to the VM, so Rails assumes SSL (`config.assume_ssl` and `config.force_ssl` in `config/environments/production.rb`) and kamal-proxy runs with `ssl: false`. All configuration is in `config/deploy.yml`, which Kamal reads through ERB with the environment of the machine that runs `bin/kamal`. Kamal does not load a `.env` file, so export the variables below in your shell (or with a tool such as direnv) first. If you keep them in a `.env` file (it is gitignored), load it with `set -a; source .env; set +a`: a plain `source` sets them in your shell only, and `bin/kamal` then stops with `KeyError: key not found: "TRUCEBEARER_HOST"` even though `echo` shows the value.

**What you need**

- A VM that you can reach over SSH, as root unless you add `ssh: user:` to `config/deploy.yml`, with a CPU that matches `builder.arch` there (`amd64`). If Docker is missing, the first deploy ("First deploy" below) installs it, which needs root or passwordless sudo, and either `curl` or `wget`.
- A deploy machine (your own computer) with this repository, its gems (`bundle install`), and `config/master.key` in place (`.kamal/secrets` reads it from there). Never commit that file. A normal deploy builds nothing there, so it does not need Docker; building your own image does (see "Building your own image").
- A Cloudflare account with your domain on it, where you create the tunnel (see "The tunnel" below).
- A GitHub account and a personal access token (classic) with only the `read:packages` scope. The app is deployed from the published image `ghcr.io/plainprogrammer/trucebearer`, and Kamal logs in to the registry on the VM before it pulls, even though the package is public. See "The image" below.

**Variables and secrets**

| Variable | Set where | Secret | What it does |
|---|---|---|---|
| `TRUCEBEARER_HOST` | Deploy machine's shell, required | No | The public host name the tunnel serves, with no scheme, such as `play.example.org`. It becomes kamal-proxy's `host` and is passed to the container, where `production.rb` allows only that host (and `/up`). Unset or blank, `bin/kamal` stops with a `KeyError`; stray spaces are trimmed. It is also what the emailed sign-in link is built from, and sign-in mail stays off without it. In the app alone, unset or blank means any host is allowed. |
| `TRUCEBEARER_INVITE_ONLY` | Deploy machine's shell, optional | No | Set to `true`, only admins, invited accounts and accounts that have already hosted can create games. Unset, any signed-in account can. See "Hosting a game" and "Admins and invitations". |
| `RAILS_MASTER_KEY` | Read from `config/master.key` by `.kamal/secrets` | Yes | Decrypts `config/credentials.yml.enc`. |
| `TUNNEL_TOKEN` | Deploy machine's shell, required | Yes | The token of your Cloudflare tunnel. Only the cloudflared accessory gets it, not the app. |
| `KAMAL_REGISTRY_USERNAME` | Deploy machine's shell, required | No | Your GitHub user name. Kamal logs in to `ghcr.io` with it on the VM. A plain name, read through `.kamal/secrets` like the secrets. |
| `KAMAL_REGISTRY_PASSWORD` | Deploy machine's shell, required | Yes | A GitHub personal access token (classic) with only the `read:packages` scope. It is used for the registry login only and never reaches the app. |
| `TRUCEBEARER_CABLE_ORIGINS` | Deploy machine's shell, optional | No | Extra origins that may open the live-update socket. In `deploy.yml` it defaults to `https://` plus `TRUCEBEARER_HOST`. See "Live updates". |
| `TRUCEBEARER_TIME_ZONE` | `env.clear` in `config/deploy.yml` | No | The table's time zone, `UTC` unless you change it there. See "Hosting a game". |
| `TRUCEBEARER_MODIFICATIONS` | Deploy machine's shell, optional | No | One line saying how this instance differs from the published program. Setting it makes the About page say the instance is modified. See "About this instance". |
| `TRUCEBEARER_MODIFIED_ON` | Deploy machine's shell, optional | No | The date of the most recent change, `YYYY-MM-DD`. |
| `TRUCEBEARER_OPERATOR_CONTACT` | Deploy machine's shell, optional | No | How to reach you, as plain text. Shown on the About page whether or not you changed anything. |
| `TRUCEBEARER_SOURCE_URL` | Deploy machine's shell, optional | No | Where your source is offered, an `http` or `https` address. Required if you modified the program. |
| `TRUCEBEARER_PRIVACY_URL` | Deploy machine's shell, optional | No | The `https` address of your own privacy policy. The app links it. See "Privacy policy and terms". |
| `TRUCEBEARER_TERMS_URL` | Deploy machine's shell, optional | No | The `https` address of your own terms of service. The app links it, and says that signing in or joining agrees to them. See "Privacy policy and terms". |
| `TRUCEBEARER_SMTP_ADDRESS` | Deploy machine's shell, optional | No | The host name of your mail server. Sign-in mail is sent only when this, `TRUCEBEARER_MAIL_FROM` and `TRUCEBEARER_HOST` are all set; otherwise the sign-in link and code go to the app's log. |
| `TRUCEBEARER_MAIL_FROM` | Deploy machine's shell, optional | No | The From address of the sign-in email, such as `Trucebearer <play@example.org>`. |
| `TRUCEBEARER_SMTP_PORT` | Deploy machine's shell, optional | No | The mail server's port, 587 (STARTTLS) unless you set it. Port 465 uses implicit TLS. |
| `TRUCEBEARER_SMTP_USERNAME` | Deploy machine's shell, optional | No | The mail server's user name. Leave it out for a server that needs none. |
| `TRUCEBEARER_SMTP_PASSWORD` | Deploy machine's shell, optional | Yes | The mail server's password, read through `.kamal/secrets`. Leave it out for a server that needs none. |
| `TRUCEBEARER_PASSKEY_ORIGIN` | Deploy machine's shell, optional | No | The one origin passkeys are made and checked for, such as `https://play.example.org`: no path, no trailing slash. Unset, it is `https://` plus `TRUCEBEARER_HOST`. Choose it once: a passkey belongs to its site's name, so changing it later makes every existing passkey unusable (the emailed link still signs everyone in). |
| `TRUCEBEARER_IOS_APP_ID` | Deploy machine's shell, optional | No | The one iOS app this instance vouches for, as a team ID and a bundle identifier, such as `ABCDE12345.app.trucebearer.ios`. Set, the instance serves Apple's association file at `/.well-known/apple-app-site-association`, so that app can use its passkeys and open its links. Unset, that address is a 404 and a native shell is shown one sentence in place of passkeys. A value in any other form stops the app at start. |

Secrets are listed by name under `env.secret` in `config/deploy.yml` (the tunnel token under `accessories.cloudflared.env.secret`, the registry login under `registry`) and their values come from `.kamal/secrets`, which holds no raw values and is safe to commit. Set all of these on the deploy machine, in the shell that runs `bin/kamal`, the way you set `TRUCEBEARER_HOST`; an unset registry variable is empty, `bin/kamal config` does not notice, and the login then fails on the VM. Clear settings are in `env.clear`.

**Point `deploy.yml` at your VM.** Change the address under `servers.web` (the file ships with the placeholder `192.168.0.1`). Editing the file in place is the quick way to try a deploy. To keep a deployment, copy the file into a private `deploy/` folder at the root of your checkout and run Kamal from there: the repository ignores that folder, so your server's address and your scripts get a repository of their own and this checkout stays clean. `docs/self-hosting.md` in the repository root has the steps. The commands below are written for `web/`; from a `deploy/` folder they are the same, run through its wrapper.

**The image.** `config/deploy.yml` names the image `plainprogrammer/trucebearer` on `ghcr.io`, and you pick the release with `--version`: the tags carry no `v`, so `--version=0.1.0` pulls `ghcr.io/plainprogrammer/trucebearer:0.1.0`. The "Web image" workflow publishes an image for each `web-vX.Y.Z` tag (see "Releasing"). A package on GitHub starts out private, so the maintainer has to make it public once, after the first tag (`docs/repository-layout.md`, "Checking the image job", step 2); until then only a token that can read the package can pull it. The image also carries the label `service="web"`, which Kamal checks on every image it pulls and refuses without.

**The tunnel.** cloudflared runs on the VM as the Kamal accessory `cloudflared`, with the image `cloudflare/cloudflared:2026.12.0`. Kamal starts it on its own Docker network, beside kamal-proxy, so the tunnel reaches the app by container name and the VM needs no port open to the LAN for it.

1. In the Cloudflare dashboard (Zero Trust, then Networks, then Tunnels), create a tunnel of the cloudflared type and copy its token. Export it as `TUNNEL_TOKEN` on the deploy machine.
2. Add a public host name to the tunnel equal to `TRUCEBEARER_HOST`, with the service `http://kamal-proxy:80`. Leave the HTTP Host Header override empty: kamal-proxy answers only requests whose `Host` header matches `TRUCEBEARER_HOST`, and cloudflared passes the public name on unchanged.
3. Turn on Always Use HTTPS for the domain (SSL/TLS, then Edge Certificates). Rails assumes every request came over https, because the tunnel ends TLS, so it cannot see a plain http request to redirect it. Without Cloudflare's redirect, a phone that types `http://` gets the page, and its browser drops the app's `Secure` cookies, so creating or joining a game fails. Check it with `curl -i http://play.example.org/`, which should answer `301` with a `Location` on `https://`.

The first deploy (`bin/kamal setup --skip-push --version=X.Y.Z`) boots the accessory with the app. Afterwards, `bin/kamal accessory logs cloudflared` shows whether the tunnel connected, and `bin/kamal accessory reboot cloudflared` restarts it, for example after you change its image tag or token. To use a proxy or tunnel of your own instead, delete the `cloudflared` accessory and `TUNNEL_TOKEN` in `.kamal/secrets`, and point your proxy at `http://<VM address>:80`.

**The volume.** The databases (the app's own, the cache, the job queue and the live-update queue) are SQLite files in `/rails/storage`, which `deploy.yml` mounts from the Docker volume `web_storage` on the VM. `config/database.yml` points all four there. The volume outlives the container, so deploys and restarts keep your games.

**First deploy.** From `web/` on the deploy machine:

```sh
export TRUCEBEARER_HOST=play.example.org
export TRUCEBEARER_INVITE_ONLY=true   # leave this line out to let any signed-in account create games
export TUNNEL_TOKEN='the token from the Cloudflare dashboard'
export KAMAL_REGISTRY_USERNAME='your GitHub user name'
export KAMAL_REGISTRY_PASSWORD='a token with the read:packages scope'
bin/kamal config   # checks the files render; it contacts nothing and fails if TRUCEBEARER_HOST is unset
bin/kamal setup --skip-push --version=0.1.0    # installs Docker if needed, boots cloudflared, starts kamal-proxy, pulls the image and boots the app
```

Later deploys: `bin/kamal deploy --skip-push --version=0.1.1` (the release you want), with the same variables exported. Always pass both options: `--skip-push` is what stops Kamal building and pushing an image of your working copy, and without `--version` it would look for an image named after the current git commit. `bin/kamal rollback 0.1.0` goes back to a version still on the VM. Handy aliases from `deploy.yml`: `bin/kamal logs`, `bin/kamal console`, `bin/kamal shell`.

**Checking `/up`.** `/up` is Rails' health check and kamal-proxy's too. Rails answers it with 200 over plain http for any `Host` header, without the https redirect, but kamal-proxy on port 80 still passes on only requests whose `Host` matches `TRUCEBEARER_HOST`. Check it in two places, and expect status 200 both times (`HTTP/1.1 200` straight to the VM, and `HTTP/2 200` through the tunnel):

```sh
curl -i -H 'Host: play.example.org' http://<VM address>/up   # straight to kamal-proxy on the VM
curl -i https://play.example.org/up                          # through the tunnel
```

**Building your own image.** To run a modified copy, or a commit that has no release, build it instead of pulling one. In `config/deploy.yml` set `image` back to a name of your own and `registry.server` to a registry you can push to (`localhost:5555` makes Kamal start a throwaway registry on the deploy machine and forward its port to the VM over SSH, needing no account or token, but Docker must run on the deploy machine), then run `bin/kamal deploy` with no `--skip-push`. To have the About page say the build is a release, pass the version and commit under `builder.args`, as the commented example in the file shows. Say what you changed on the About page (`TRUCEBEARER_MODIFICATIONS`, see "About this instance").

**Backups.** There are none in the app. Until after 1.0, backups are the VM host's snapshots, so make sure they include the `web_storage` volume.

## Pull request media

A pull request that changes a screen or an interaction shows it: phone-width screenshots, and for an interaction a short GIF (with an MP4 of the same clip). The files are never committed to `main` or a feature branch. They live on `pr-media`, an orphan branch that shares no history with `main`, in one folder per pull request (`pr-media/<number>/`), and the description embeds them by raw URL.

Capture happens in system specs, and only when `MEDIA=1`; a normal `bundle exec rspec` and CI skip every example tagged `media: true` and never call ffmpeg. `spec/system/pr_media_example_spec.rb` is the pattern to copy. Inside `with_viewport(360, 640)`, `media.screenshot("name")` saves `tmp/pr-media/name.png`; `media.frame("clip")` takes one frame of a clip, at the step you put it, and `media.finish("clip")` builds `clip.gif` and `clip.mp4` from the frames (names are lowercase letters, digits, `-` and `_`). Frames are taken at explicit steps rather than on a timer, so a clip is the same on every run. `tmp/` is ignored by git.

Keep clips short: a handful of frames, a few seconds, and a GIF under about 2 MB (GIF frames are capped at 360 pixels wide and play at 2 per second). The GIF and MP4 need `ffmpeg` on your machine (`brew install ffmpeg`); it is a developer tool, not a gem or part of the image. Without it the screenshots still work and the clip step is skipped with a warning.

```sh
bin/pr-media                 # run the media specs with capture on; look at tmp/pr-media
bin/pr-media --dry-run 162   # show what would be published; nothing is run, written or pushed
bin/pr-media 162             # capture again, publish to pr-media/162/, print the Markdown for the description
bin/pr-media --only spec/system/sign_in_media_spec.rb 162   # the same, running just that spec file
bin/pr-media --no-run 162    # publish the files already in tmp/pr-media (to publish again)
```

`bin/pr-media` runs every spec tagged `media: true`, so pass `--only <spec file>` (repeatable) for your own media, or the folder of your pull request also gets the example's files and every other media spec's. Publishing works in a temporary worktree, so your checkout is untouched. It creates the `pr-media` branch the first time (this needs git 2.42 or newer), replaces that pull request's folder on a re-run, leaves other pull requests' folders alone, and pushes over https with your usual git credentials. Paste the Markdown it prints into the pull request description.

## Releasing

A release is a git tag `web-vX.Y.Z` on a commit of `main`. The tag is the version: there is no version file, and nothing in the app reads one. The "Web image" workflow publishes `ghcr.io/plainprogrammer/trucebearer:X.Y.Z` (and `:X.Y` and `:latest`) for the tag, built with `TRUCEBEARER_VERSION` and `TRUCEBEARER_COMMIT` so that the About page can say which release it is. `CHANGELOG.md` records each release, and its newest `## X.Y.Z (date)` heading is the last version released. `docs/repository-layout.md` in the repository root describes the image job.

Entries go under "Unreleased" in `CHANGELOG.md` in the pull request that makes the change. To release, from a **clean checkout of main** (the script refuses any uncommitted change or untracked file anywhere in the repository), in this folder, run the commands below. A checkout whose own config lives in a private `deploy/` folder, which the repository ignores, is clean and releases from `main`. When your working copy carries local edits, such as a server address written into `config/deploy.yml`, use a second worktree, made with `git fetch origin && git worktree add --detach ../tb-release origin/main`, because git will not check `main` out twice.

```sh
git fetch --tags                 # the script compares the tags here with CHANGELOG.md
bin/release --dry-run 0.1.0      # prints the plan and writes nothing; the first release takes an explicit version
bin/release 0.1.0                # moves the Unreleased entries under 0.1.0, commits "Release web-v0.1.0", tags web-v0.1.0
```

After the first release, give `major`, `minor` or `patch` instead of the number. The script bumps from the newest heading of `CHANGELOG.md`, and stops, saying to run `git fetch --tags`, when that heading's tag is missing here, and stops too when a higher tag exists than the heading (the CHANGELOG is behind the tags). It never pushes, builds an image or deploys; it prints the push command. Prereleases (`web-vX.Y.Z-rc.1`) are not made by the script: the image workflow accepts such a tag, but make it by hand. Then, in order:

1. Push the commit and the tag together, the command the script prints: `git push --atomic origin HEAD:main web-vX.Y.Z` from a detached worktree, or `git push --atomic origin main web-vX.Y.Z` from a checkout of `main`.
2. Watch the "Web image" run for the tag go green. On the first release, make the package public and check it, as `docs/repository-layout.md` ("Checking the image job") says.
3. Deploy from where your config lives, `web/` or your private `deploy/` folder, with the registry variables exported (see "Self-hosting on a home lab"): `bin/kamal deploy --skip-push --version=X.Y.Z`.
4. Check `/up`, and the About page, which should name the release and its commit.
