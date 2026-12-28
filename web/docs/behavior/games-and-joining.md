# Games and joining

How a game is made, named and joined, how its players find it again, and what the home page lists. Every screen is a normal page with its own URL and works without JavaScript.

Who may do what in a game is in `access.md`; what a stranger is shown, and the limits on guessing, are in `secrecy.md`.

## Creating a game

- **A signed-in account creates a game and is its host.** The new-game page (which the home page's "Sign in to host a game" button opens) and the create request from a signed-out browser redirect to the sign-in page (303; a signed-out `GET /games/new` stores its own path first, so signing in lands on Create a game, and the create request stores none, `access.md`, "Accounts and signing in"). A game has no host link and no host cookie: its host is the account that made it, on any phone (`access.md`, "Hosts").
- **Who may create one** depends on whether the instance is invite-only (`admin.md`, "Who may create a game"). The check is on the server, on the new-game page and the create request.
- **The form** has an optional game name (below) and seven power tiles, each a button that names its power. The host takes one of the seven powers; the host is also a player.
- **What a refusal shows.** The form is drawn again with status 422 and one message, checked in this order: the power ("Pick one of the seven powers."), then the name length. No game, seat or cookie is made by a refused form. The name field holds the cleaned name the host typed, cut to its first 40 characters, so a huge post is not echoed back.
- **What a success does.** In one transaction the game, the host's seat (with a fresh seat token, so a game never exists without it) and the first phase (`phase-lifecycle.md`, "Phases") are made. The host's phone gets its seat cookie (`access.md`, "Seat tokens and cookies"), and the response redirects to the host page. Creating is limited to 10 requests in 5 minutes per client (`secrecy.md`, "Guessing is slowed down").

## The game name

A host may name a game at creation: "Friday group", "Dad's table". The name is the table's own word for the game, so people with more than one game on the go can tell them apart.

- **One nullable column.** A blank name is none. The model cleans the attribute whenever it is assigned and the database checks that a stored name is 1 to 40 characters long, so no path stores an empty or over-long name. A game made without a name shows when it started instead.
- **Cleaning** (`CleanName`, the one place the steps live; an account's own name and a passkey's label use it too), in order:
  1. A value that is not a string (an array or hash from a hand-made request) is no name.
  2. Every control or format character is removed, except whitespace and the joiners U+200C and U+200D, which emoji sequences and several scripts need. This takes out the bidirectional marks that could make a name read in an order the host did not type, and invisible spaces.
  3. Every run of whitespace, and of five blank-looking filler characters (U+115F, U+1160, U+3164, U+FFA0, U+2800), becomes one space, and leading and trailing space goes, so a name is always one line.
  4. A result with no letter, number, punctuation or symbol in it is no name.
- **The limit is 40 characters,** counted after cleaning, in characters (code points) and not bytes. A longer name is refused with status 422 and "Keep the name to 40 characters or fewer.", never cut silently, because the host would find the cut name on every phone and not know why. The field carries `maxlength="40"` only as a convenience: a browser counts UTF-16 units and the server counts code points, so the server is the rule. Five edge cases are accepted: leading or trailing joiners survive and count; the subdivision flag emoji lose their tag characters and show as a plain flag; private-use and unassigned code points survive beside a visible character and may draw as a box; 40 stacked combining marks pass the limit and may draw over the line above; a name that is not valid UTF-8 is answered by Rails with a 400 before the controller runs.
- **It is drawn as text and nowhere as markup.** Only `<%= %>` and the `tag` helpers draw it, never `raw`, `html_safe`, `sanitize`, `simple_format` or `safe_join`, and it is never put in a link, a script, or any attribute except the form field's own `value`. Markup typed into a name is shown as the characters typed. A scan of the three views and the helper that draw it keeps those helpers out.
- **Where it shows.** On a game's card on the home page (below) and on the host page, under the heading "Your game", as a paragraph with the name in bold followed by a muted "Started <date>" paragraph. With no name only the date paragraph shows. The page heading and the page title never hold the name: it is user text, and a heading or tab title is the wrong place to let it be the most prominent text on a page.
- **Where it does not show.** The seat page, the join page (a join code is held by anyone who has seen the QR code, so the join page's reader has not yet proved they belong), the results pages, the stranger page, a page title, a flash, a stream message, `RulesEngine` and any log line the app writes (Rails' request log lists a form's parameters, `name` among them; a name is not a secret, so it is not in the log filter). A name appears in a response only to a browser that already belongs to the game (on the home page for a game the browser's cookies or account prove, and on the host page for the host), and to an admin in the lists of hosts and games (`admin.md`, "The admin area"). The secrecy sweep (`secrecy.md`, "What the sweeps prove") asserts this as an exact set of page and viewer pairs, so a new page that starts to show a name fails it.
- **Not changed after creation.** A later edit would need its own route, confirmation and classification in the secrecy table, so it is a feature of its own. A typo is avoided by showing the typed name back on an error.
- **Not filtered.** The words rule of `AGENTS.md` is for the app's own code and screens, not a host's text on their own table's screens. The app has no word list for names.

## The join code

- Six characters from an alphabet of 22: `A C D E F G H J K M N P R T W X Y 3 4 6 7 9`. The alphabet leaves out `0 O Q` (round), `1 I L` (upright strokes), `2 Z`, `5 S`, `8 B` and `U V`, so no two characters are easy to mistake for each other on a phone screen. That is 113,379,904 codes, far more than the number of open games.
- Made with `SecureRandom` and nothing else.
- Unique among games whose joining is open: the database refuses two open games with the same code (a unique index only where joining is open), and the creating request tries up to five times when the code or the public id clashes, then fails. Closing joining frees the code, so a new game may hold a closed game's code.
- Read forgivingly: upper-cased, spaces and hyphens removed. Anything else not in the alphabet is a wrong code; one character is never converted into another.
- Shown in two groups of three (`ABC DEF`), in mono type at least as large as the `--text-2xl` size and fitting on one line at 360 pixels, as text a person can select and read aloud.

## The QR code

- **Drawn on the server as inline SVG** with the `rqrcode` gem (and its encoder `rqrcode_core` and `chunky_png`, which `rqrcode` requires; all MIT, pure Ruby). No JavaScript, no image request, no third party. A QR code is a standard (ISO/IEC 18004) with error correction and mask scoring, which is not worth writing again.
- **What it holds** is the absolute join link `<base URL>/join/<code>`, built from the request's own scheme, host and port, never from a stored or configured name. The same link is shown as text under the code, so a person who cannot scan can copy it or read it out.
- **The SVG** is one `<path>` with a `viewBox`, an accessible name, no `fill` or `style` attribute (the gem writes a `fill`, which the app removes), colored by the stylesheet from the `text` token on the card's white `surface`. It carries its own quiet zone of four modules and an error correction level of at least M. It is at least 200 pixels wide at 360 pixels of screen, and at most 18 rem.
- **Behind the tunnel.** The scheme comes from `assume_ssl` or `X-Forwarded-Proto`, and the host from `X-Forwarded-Host` or `Host`, as Rails reads them (`docs/architecture.md`, "Hosting"). With `assume_ssl` on, every request is treated as https, so plain http in production is not redirected and not supported. If a proxy rewrote `Host`, the code would be wrong, so the proxy must not.
- **Never stored.** If the gem cannot make a code, the page shows the link as text and no code, and logs it.
- The QR card, the join code, the power tile and the host section are components of `design-system.md`.

## Joining a game

- **By scanning or typing.** A phone opens `/join/<code>` from the QR code, or types the code at `/join`, in any case, with spaces, tabs or hyphens in it or around it, and is redirected to `/join/<CODE>`. The page shows seven power tiles: an open power is a button that names its power; a taken power is plain text with a dashed edge that says "Taken" in muted text, and is not a link or button, so no tile relies on color alone. Taken powers are shown only to someone who already holds a valid code of an open game.
- **Taking a power** creates one seat for that power, stores the seat's cookie, and redirects to the player's page, `/games/<id>`. The seat is made inside the transaction that checks joining is still open, so a seat is never created after joining closed. The database keeps one seat per power per game, so two phones taking the same power at the same moment make exactly one seat, and the other phone gets "<Power> has been taken. Pick another." with the tiles again and status 422.
- **A power that is not one of the seven, or none,** is refused with "Pick one of the seven powers." and status 422. The seven powers and their names come from the rules engine (`RulesEngine.powers`), and a spec keeps the app's badge names in step with them.
- **A phone that already holds a seat in the game** is redirected to the player's page from the join page and from the take request; it never takes a second seat, and its cookie is unchanged.
- **When all seven are taken** the page shows seven "Taken" tiles and a sentence saying every seat is taken.
- **Wrong, closed and malformed codes look the same.** An unknown code, a closed game's code and a code that is not six characters from the alphabet get one answer on each route, with one status, one message ("That code doesn't match a game that is open for joining.") and one body that never echoes the code: `POST /join` and `POST /join/<code>/seat` answer 422 with the code page, `GET /join/<code>` answers 404 with the same page. A malformed code reaches the controller and never Rails' own 404 page, because `/join/<code>` takes any single path segment. An invalid percent escape such as `%FF` is answered by Rails before any controller, and is out of scope. The only things that look different are an open game and a right code, which joining needs. The defense against guessing codes is the size of the code space and the limits in `secrecy.md`, "Guessing is slowed down", not constant-time lookup.
- **The player's page** for a phone with a seat shows its power's badge with the name and "Keep this page. The host reveals each phase when the table is ready.", and nothing of any other seat.

## Closing joining

- The host opens a confirmation page that says closing cannot be undone and that the players who joined keep their seats, with a danger button and a link back; posting it closes joining and redirects to the host page, which then says joining is closed and shows no QR code or join code.
- Closing sets a time on the game, and a game with a time set is closed for good: there is no reopening. Closing a closed game changes nothing and redirects the same way. The time is set by one conditional write, and retiring a game sets it in its own write (`phase-lifecycle.md`, "Retiring a game"), so a close that was in flight at the retirement cannot move it.
- A closed game's code answers as an unknown one, and the seats already held keep working.
- A request from anyone but the host is the stranger response.

## The home page

The home page lists the games the browser can resume, and never redirects. A phone in one game reaches it with one tap, and the page stays the only page that links "Create a game" and "Join a game", so a redirect for a player in one game would hide them, and the stranger page's link back to the home page would bounce a player into a game they did not ask for.

- **Where the list comes from.** Three sources, merged: the games the browser's seat cookies verify for (`host_` and `seat_` cookie names with a public id of the right shape; only the first 40 distinct ids in the order the request sent them are examined, because a browser holds two cookies per game and keeps only a few hundred cookies per site); the games the signed-in account hosts; and the games the signed-in account holds a claimed seat in, read as the claim is now, so a released or reissued seat does not list its game (`access.md`, "Seat claims"). The hosted-games and claimed-seats sources are each capped at the 40 newest games, and the cookie source examines at most 40 ids, so the whole list can hold more than 40 cards. A game that more than one source names is one card. A signed-out browser is listed by its cookies alone.
- **A retired game is on no list,** from any source, because nobody is playing it. It uses none of the 40 places of the account's two sources; a cookie that names one still uses one of the 40 cookie ids examined, as any dead cookie does. Its own addresses keep working, and a claimed seat stays under "Your seats" (`access.md`, "Seat claims").
- **The host's retired games** are listed on the account page under "Retired games", to the hosting account alone: up to 40, the most recently retired first, each with its name or "Started <date>", "Retired <date>" and a link "Open" to its host page. With none the section is not drawn, and the page's queries do not grow with them.
- **A cookie is only a claim.** A game is listed from a cookie only when the same signed-cookie and digest checks every game page uses accept it, and nothing is read about a game before that. A cookie that is unsigned, tampered, from another game, stale, reissued or for a game that does not exist fails, and its game is dropped before anything is read about it. Cookie names of the wrong shape are ignored. The home page sets and deletes no `host_`, `seat_` or `step_in_` cookie (Rails' own session cookie for the form token, and the sign-in session, are outside that), so a stale cookie stays until its own game's page is asked for. A browser that holds a playtest game's old host cookie is offered that game under "Claim your games" instead of "Your games" (`access.md`, "Playtest games and claiming"); a game is on one list or the other.
- **Nothing about an unproven game shows:** no count, id, phase, name, join code or text. The body of the page holds no other game's public id, join code, phase title, start date, name or power name, and no join code at all. The page for a browser with no valid cookie is the plain page plus the lost-seat line, and a junk cookie, a cookie for a missing game and no cookie give identical responses.
- **What a card shows.** An `h2` "Your games" opens the list (drawn only when there is at least one card, after the intro paragraph and before the buttons), then one card for each game, newest game first. A card is one link with a target at least 44 pixels tall, holding: the title (the game's name, otherwise "Started <date>", the date the game was created in the table's time zone, from `TRUCEBEARER_TIME_ZONE` or UTC, as a `<time>`); a note line "Started <date>" when there is a name; the phase header (the current phase's title in mono capitals, and the power badge of the seat shown); and "You host this game" for a game the account hosts. A card shows no order, no count of orders and no seat's submitted state.
- **Where a card links.** To the player's page `/games/<id>` for a seat the browser or account holds; for a game the account hosts, to the player's page when the seat shown is the host's own seat, and to the host page when it is another power's seat or there is none (a host on a phone with no seat of their own reaches the host controls and no power badge shows). When a cookie and the account both name a seat in a game, the cookie's seat is the one shown. Both pages draw the game's current phase, so after a reveal the same link leads to the new phase. A seat cookie of another seat in a game the account hosts is left alone by the home page; the player's page sends the host to that seat's step-in confirmation and removes it (`orders.md`, "Stepping into a seat").
- **A game that ended** stays listed, with its last phase's header; its link leads to a page that says "Game over". A game with no phase at all is dropped, never an error.
- **No cards.** A signed-in account with no card of any kind sees "You have no games yet. Create one, or join one with a code.", or, when a game it hosts or holds a claimed seat in was retired, "You have no games in play. Create one, or join one with a code.", which takes one more query or two. On an invite-only instance an account that may not create a game is offered no creating: either sentence ends "Join one with a code.", and in place of "Create a game" it is told that creating is by invitation (`admin.md`, "Who may create a game"). A signed-out browser sees the first button as "Sign in to host a game" where a signed-in one sees "Create a game"; "Join a game" is the same for both. A native shell sees the same two buttons: its bar carries the link to the account (`access.md`, "Accounts and signing in").
- **Queries do not grow with cookies or claims.** A browser that is not signed in makes at most three queries for games, seats and phases whatever the number of cookies (a "Claim your games" card adds one more phases query); the account's hosted games and claimed seats add two queries each, and the phases are loaded once for all sources, so a signed-in account with no cookies that hosts games and holds claimed seats makes five. A signed-out request with no cookie makes none.
- **Never cached.** The page varies with the cookies and with the account, so it sends `Cache-Control: no-store` in every case, and it carries the Turbo no-cache tag, so that Back cannot restore the card of a game retired since.
- **A lost cookie.** A static line, "Lost your seat? Ask the host for a new QR code.", is drawn below the buttons on the home page for everyone and on the stranger page. It is the same for every viewer and every request, names no game, power or person and has no link, so it tells nobody whether a game exists. The host's side is the reissue of the seat (`access.md`, "Seat links and reissue"). Recovering a lost host phone needs no seat: the host is the signed-in account.
- **A host who holds no seat on this phone.** The host page says "This phone doesn't hold your seat. To play here, reissue your own seat from the Seats list. That clears its saved orders for this phase." The link "Your own seat" is drawn only when this phone holds the host's own seat, by its cookie or by the account's claim. Neither shows in a game that ended; a game retired before it ended keeps the link and drops the sentence.
- **`GET /` shows no order** and is classified so in the secrecy table (`secrecy.md`, "What the sweeps prove"); the home page's response does not change with any seat's orders.

## What a game stores

| Column | Notes |
|---|---|
| `public_id` | 12 random alphanumeric characters, unique. Every URL uses it, never a counter, so URLs do not reveal how many games exist. It is not a secret and grants nothing: every page that needs a right checks the host or seat |
| `host_account_id` | The account that hosts the game. A playtest game made before accounts has none until it is claimed, and has a `host_token_digest` instead; the database says a game has exactly one of the two (`access.md`, "Playtest games and claiming") |
| `join_code` | The six-character code. Unique only while joining is open |
| `joining_closed_at` | Null while joining is open; set once when the host closes it or retires the game |
| `retired_at` | Null until the host retires the game, then set once (`phase-lifecycle.md`, "Retiring a game"). One column and not a table of events, because it happens at most once |
| `name` | Null, or the cleaned name of 1 to 40 characters |

A seat's columns are in `access.md`, "Seat tokens and cookies". Games and seats are in the primary database, with no new database file. Games and seats store no token and no QR code.

## Pages and URLs

| Path | Method | What it is |
|---|---|---|
| `/` | GET | The home page: its intro, "Your games", "Claim your games" (playtest games this browser can claim), the two buttons ("Create a game", or "Sign in to host a game" when signed out, and "Join a game"; a native shell sees the same two), then the lost-seat line |
| `/games/new` | GET | The create form |
| `/games` | POST | Create a game |
| `/games/<id>` | GET | The player's page. Needs a seat (cookie or account claim) |
| `/games/<id>/host` | GET | The host page. Needs the host account |
| `/games/<id>/host/close` | GET, POST | Confirm closing, and close |
| `/join` | GET, POST | The code field, and the code lookup |
| `/join/<code>` | GET | The power tiles for an open game. The QR code's URL |
| `/join/<code>/seat` | POST | Take a power |

Every page has a `<title>` and one `<h1>`, uses no modal, sheet, dialog or overlay (a confirmation is a page), and shows every error as text near the top of the page. Every state-changing route is a POST (or PUT, PATCH, DELETE); forms keep Rails' forgery protection (`secrecy.md`, "Forgery protection and cookies").
