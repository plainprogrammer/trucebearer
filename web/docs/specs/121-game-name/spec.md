# Feature 121: An optional name for a game

**Status:** Approved
**Version:** 1.0.3
**Created:** 2026-11-29
**Last Updated:** 2026-12-01
**Issue:** #121
**Branch:** `web/121-game-name`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.3 | 2026-12-01 | Amended by spec 043 (host accounts, #43). **AC-2.3, AC-4.1 and AC-4.2:** the host page "needs the host cookie" reads as it needs the signed-in account that hosts the game (spec 043 D9); the name rules are unchanged. No behaviour changes. |
| 1.0.2 | 2026-11-30 | Amended by spec 042 (sign-in, #42). **D2, FR-1:** the cleaning of a name moved, unchanged, from `Game.clean_name` into the shared module `CleanName`, which an account's optional name uses too; `Game.clean_name` now calls `CleanName.call`, and `Game::NAME_LIMIT` is `CleanName::LIMIT`. No behaviour of a game's name changes, and every example of this spec passes as written |
| 1.0.1 | 2026-11-29 | Patch while planning (Opus plan review): FR-3 has no `game_title` helper; the card partial draws the title branch itself, so the AC-3.6 scan of the helper's file can hold. No other change |
| 1.0.0 | 2026-11-29 | Approved at Gate A by the coordinator under the maintainer's delegation: D1 to D8 as written (not on the seat page, no edit after creation, host text unfiltered). The spec 022 amendment is numbered 1.10.0, because PR #132 (#51) already adds 1.9.0 and a `GET /about` row to spec 022 |
| 0.2.1 | 2026-11-29 | Minor fixes from the second Fable review (approved with minor fixes): the amended specs are three in Goals and AC-6.4, the model normalises the attribute (D1, FR-1), the echo is the cleaned name everywhere, AC-3.6 scans whole words, three accepted edge cases of D2 are recorded, and the style guide's intro sentence is listed |
| 0.2.0 | 2026-11-29 | Changed after the first Fable review (verdict: changes required, 6 blocking, 12 non-blocking, all taken).<br>• **B1, B2:** D2's normalisation is reordered and completed: invisible and format characters are removed first (a tab or newline is whitespace, not a control to delete), a name with no visible character is none, and the bidirectional marks are covered by the same rule.<br>• **B3:** AC-4.3 is an exact set (the name appears in a response if and only if the allowed pair holds), it runs in the sweep's base game and after one reveal (so the real results pages are covered), the sweep's name differs from the style guide's sample name, and `create_game` gains `name:`.<br>• **B4:** the markup ACs look inside `main`, not the whole page (the importmap script is in every page).<br>• **B5:** the host page's name lines are fixed markup (D3, FR-3), and the scans name their files.<br>• **B6:** D8 lists everything that would become false: spec 028 FR-2, D9, AC-3.2, AC-8.1, AC-8.2; spec 021 D1 and AC-1.4; spec 022 FR-9's host page row (a third amended spec, 1.9.0), and the style guide gets a fourth, named sample instead of changing the three.<br>• Non-blocking: the echo is the cleaned name cut to 40; the privacy and logging wording is accurate; combining marks and invalid encoding are recorded; the test rate limit and the budget order are noted; D7's reason is stated more strongly; the reach of the name for a host with a seat is noted for Gate A |
| 0.1.0 | 2026-11-29 | First draft, for review and Gate A |

## Problem Statement

A group with more than one game on the go has no way to tell them apart. The home page's `.game-card` (spec 028) says only when a game started, the phase and the viewer's power; two games begun on one day with the same power differ by phase alone. Spec 021 left names out (D1, FR-9) and spec 028 chose the start date (D4, option (a) there was deferred to this Issue). The host knows the table's own word for the game ("Friday group", "Dad's table") and has no place to type it.

## Goals

- The create form has an optional name field with a length limit; a blank name is stored as none (D1, D2).
- The `.game-card` and the host page show the name when there is one and "Started <date>" when there is not (D3).
- The name is user text shown on shared screens, so it is normalised, length-limited and always escaped (D2, D5).
- A name is shown only to a browser that already belongs to the game: one whose host or seat cookie verifies. Nothing else shows it, and the secrecy sweeps prove it (D6).
- Specs 021, 028 and 022 and the design-system catalog are amended, each spec with a changelog row (D8).

## Non-Goals

- Changing or removing the name after the game is created (D4). It is a follow-up if wanted.
- Showing the name on the seat page, the join page, the results pages, the stranger page, a `<title>`, a Turbo stream or a log line (D3).
- A name for a player, or any other game setting.
- Uniqueness of names. Two games may share one; the card's date line tells them apart (D3).
- Filtering words in a name (D7).
- Any change to `adjudicator/`, `.github/` or root files.

## Users and Context

**Primary users:** The host, creating a game on a phone at about 360 pixels wide, and every player who later sees the game's card on the home page.
**Secondary users:** The host on the host page.
**Usage context:** At the table, or on the way to it. The host is already typing a passphrase; the name must cost nothing when skipped.
**User mental model:** "I call it Friday group. When I open the app I see Friday group."

## Decisions

**D1. One nullable column, `games.name`, and a blank name is none.** A string column, null for "no name". The model normalises the attribute on assignment, through `Game.clean_name` (D2, FR-1), so that `""`, spaces and any other whitespace-only text become `nil`; a database check constraint (`name IS NULL OR length(name) BETWEEN 1 AND 40`, in the manner of `phases_reveal_is_all_or_nothing`) backs it so no path stores an empty or over-long name. Games made before this feature have a null name and keep showing the date. `Game.start!` gains `name: nil`; every existing caller is unchanged.

**D2. The length limit is 40 characters, counted after normalisation; the server refuses a longer name.** 40 holds "Friday night group, the long one" with room to spare, and still wraps in a 360-pixel card (D3). `Game.clean_name(value)` does this, in order:

1. A value that is not a String (an array or hash sent by a hand-made request) is no name.
2. Every character in the Unicode categories control (`Cc`) or format (`Cf`) is removed, except those that are whitespace (`[[:space:]]`: tab, newline, carriage return, next line) and the joiners U+200C and U+200D, which emoji sequences and several scripts need. This takes out the bidirectional controls and marks (U+202A to U+202E, U+2066 to U+2069, U+200E, U+200F, U+061C), which could make a name on a shared screen read in an order the host did not type, and the invisible spaces (U+200B, U+2060, U+FEFF, U+00AD).
3. Every run of whitespace (`[[:space:]]`, which includes the no-break space and the ideographic space) and of the five blank-looking fillers U+115F, U+1160, U+3164, U+FFA0 and U+2800 becomes one space, and leading and trailing space is removed. So a name is always one line.
4. A result with no letter, number, punctuation or symbol in it (`[\p{L}\p{N}\p{P}\p{S}]`, so a name of joiners or combining marks alone) is no name. An empty result is no name.

"No name" is `nil`. The limit is then checked on the result with `String#length` (characters, that is code points, not bytes, and SQLite's `length()` agrees). A name over 40 is refused with status 422 and "Keep the name to 40 characters or fewer.", no game is made and no cookie is set. The field also carries `maxlength="40"` so a phone stops typing at the limit; that is a convenience, not the check. (A browser counts UTF-16 units and the server counts code points, so a name with emoji may be stopped earlier in the browser than the server would refuse it. The server is the rule.) The error is shown after the passphrase and power errors, which keep their order and their one message each. A refused form is shown again with the cleaned name in the field, cut to its first 40 characters, so a huge post is not echoed back and a long name that is cut shows the host exactly what one more tap would create; the passphrase is not echoed (it is not today).

Five limits are recorded and accepted: leading or trailing joiners (U+200C, U+200D) survive and count toward the 40; the subdivision flag emoji (England, Scotland, Wales) lose their tag characters and show as a plain flag; private-use and unassigned code points survive beside a visible character and may draw as a box; and the limit counts code points, so 40 stacked combining marks pass it and can draw over the line above on a shared screen (the card and the host page clip nothing and do not scroll, so the worst case is ugly text, not a layout break); and, fifth, a request whose `name` is not valid UTF-8 is answered by Rails with a 400 before the controller runs, as spec 021 records for an invalid percent escape.

Truncating a long name silently was the alternative. Rejected: the host would find "Friday night group, the lon" on every phone and not know why.

**D3. Where the name shows, and what it replaces.**

| Place | With a name | With none |
|---|---|---|
| `.game-card` title line (`.game-card__title`) | the name | "Started <date>" |
| `.game-card` note line (`.game-card__note`, which exists for "You host this game") | a line "Started <date>" before any "You host this game" | none |
| Host page, under the `h1` | two paragraphs: `<p data-game-name><strong>name</strong></p>`, then `<p class="text-muted" data-game-started>Started <date></p>` | the second paragraph only |

The date is the one `game_started` already draws (a `<time>` in the table's zone, spec 028 D4). With a name, the date moves to the note line, so two games both called "Friday group" are still told apart; this is the one addition to the Issue's wording ("the date otherwise") and costs no CSS, because the note class exists. The host page's markup is that of the table and nothing else (no `<br>`, no link). The `h1` stays "Your game" and the `<title>` is unchanged: a name is user text, and a heading or tab title is the wrong place to let it be the most prominent text on a page (D7).

The name appears in no other place. In particular it is not on the seat page, the join page (a join code is held by anyone who has seen the QR code, so the join page's reader has not yet "already belonged"), the results pages, the stranger page, a `<title>`, a flash, a stream message, `RulesEngine`, or a log line written by the app. (Rails' request log lists parameters, as it lists every form field; the name is not a secret and `name` is not added to the filter.) A long name wraps inside the card and the host page (the body already breaks long words); no ellipsis, no truncation on screen.

A host who holds their own seat is sent by their card to the seat page (spec 028 D3), which shows no name, so such a host sees the name on the home page's card and on the host page they reach from the seat page's "Host controls" link. That satisfies the Issue; showing it on the seat page too is a one-paragraph follow-up and is raised at Gate A.

**D4. The host cannot change the name after creation, in this Issue.** A later edit needs a route, a confirmation page or form, a host-only check, a `GET`/`POST` classification in the secrecy table, a spec and a screen. That is a feature of its own and not trivial. A typo is avoided by showing the typed name back on an error (D2) and by the field being on the create form, where the host is already looking. If wanted, the follow-up is a small Issue; it is listed in the pull request as owed to the maintainer. (Recommended; the coordinator may confirm or widen it at Gate A.)

**D5. The name is escaped by being drawn as text, and nowhere as markup.** The name is rendered only with `<%= %>` (or `tag` helpers, which escape), never with `raw`, `html_safe`, `sanitize` or `simple_format`, and it is never put in a link, an attribute other than the form field's own `value`, or a script. It is plain text: no Markdown, no links, no line breaks (D2). The form's `value` attribute is escaped by Rails. Hostile names (`<script>alert(1)</script>`, `"><img src=x onerror=alert(1)>`, `&amp;`, `'; DROP TABLE games; --`) are drawn as the characters typed: the proof is in the DOM (no `script`, no `img`, no extra attribute) and in the text (it equals what was typed after normalisation), not in an escaping routine of our own. SQL is not an issue: Active Record binds the value.

**D6. Secrecy: the name is game data, shown only where the page already proves the right.** A name appears on exactly two kinds of page (and, to the host who typed it, in the form's field when a post is refused, which is the host's own text and shows no game):

- the home page, only on the card of a game the request's cookies verify for (spec 028 D2: the cards are built only from a game that passed `host?` or `seat_of`), and
- the host page, which needs the host cookie.

Both responses are already `no-store`, so a shared cache or Back does not keep a name. No new route and no new query: the card reads `game.name` from the game record the home page already loaded for a verified game, and the host page from the game it already found. Because the name is in the `games` table the page reads for every game id in the cookies, the card partial must not be given a game that failed verification; spec 028's ordering (verify, then read) is unchanged and is proved again with names.

The proof is two checks that work together:

1. `spec/requests/resume_secrecy_spec.rb` (spec 028) gives its three games distinct names and asserts that each browser's home page holds exactly its own games' names and none of the others', for the browsers that hold their own cookies, a junk cookie, a cookie for a missing game and no cookie.
2. The sweep in `spec/requests/order_secrecy_spec.rb` names its game (`create_game` in `spec/support/game_flow.rb` gains a `name:` keyword; the name is a made-up word that appears nowhere else in the app, so it differs from the style guide's sample name), then requests every readable GET route of `SecrecyRoutes::APP` as each of its six viewers, in the base game and in the "after one reveal" game (where the real results pages are served; in the base game they answer 404 to everyone), and asserts an exact set: the name is in the response if and only if it is `GET /` for a viewer whose cookies verify (every viewer but the stranger), or `GET /games/:public_id/host` for a viewer who holds the host cookie (the host with a seat, the host with no seat, the host with France's cookie, the host stepped into France). Every other response (the stranger's, every seat page, order page, results page and picker, the style guide) is without it, and every allowed pair is shown to hold it, so the check can neither pass because the name appears nowhere nor fail to notice a new page. A later page that starts to show a name fails it.

`GET /` and `GET /games/:public_id/host` stay `shows: :none` as to orders; their `why` text in `spec/support/secrecy_routes.rb` says they may show the game's name to a verified browser, and the `POST /games` row says it creates a game with an optional name.

**D7. The words rule (spec 020 AC-6.5) is for our code and fixtures, not for a host's name.** Spec 020's scan forbids the trademarked word and any word starting with its three-letter prefix in `app/`, `lib/`, `spec/` and `config/routes.rb`, and `web/AGENTS.md` bars it from our own screens' prominent text. A host's name is the host's own text on their own table's screens, like a player's name would be. The app has no filter on it: the host's text is not ours, and a word list of "forbidden names" would be a policy the maintainer has not asked for. No spec uses the forbidden words as a fixture: fixtures are "Friday group", "Dad's table" and the like. A host who types the game's name into the field sees it on their group's screens, as any text. The name is never the page's `h1` or `<title>` (D3), which keeps it out of the most prominent places. Raised for the maintainer in the pull request; the recommendation is to accept.

**D8. Amendments to specs 021, 028 and 022, and the catalog.** Every place that would become false or stale:

- **Spec 021 (1.6.0):** D1 (a pointer: a name is added by #121); Non-Goals ("A name for a game" is lifted; a player's display name and the "my games" list stay out); AC-1.1 (the page also has an optional name field); AC-1.2 (the game stores the cleaned name or none); AC-1.3 and AC-1.5 (a refused form keeps the cleaned name in the field); AC-1.4 (its sameness holds for requests that post the same name, or none); a new AC-1.9 (the limit and the refusal); FR-1's `/games/new` row; the error table; FR-9's `games` table (a `name` column) and its "Must not" line, which no longer lists a game name; Out of Scope (the name line goes).
- **Spec 028 (1.1.0):** Goals and Non-Goals (the card shows the name when there is one); D3's card contents; D4 (the title is the name or the date; option (a) is built by #121); D9's catalog words and its "three variants"; FR-2 (the card's words); AC-1.1's card text; AC-3.2 (the list of what another game's page must not hold gains the name); AC-8.1 (the style guide holds four cards, the fourth named) and AC-8.2 (the catalog words); the Out-of-Scope line.
- **Spec 022 (1.10.0, the next free minor after #51's 1.9.0; the number is checked again when `main` is merged in):** FR-9's row for `GET /games/:id/host` lists what the page shows; the game's name is added to it. The table is about orders, and the name is no order; the row is amended so it stays an accurate list.
- **`docs/design-system.md`:** the `.game-card` row reads "Name or start date, phase header, your power", names #121, and keeps "#28" and "built". `spec/docs/design_system_spec.rb` (which looks for "Start date" at its line 77) is changed to the new words.
- **The style guide:** the three samples (one game with no name) stay and a fourth, named, sample is added, so the no-name form stays shown; `spec/requests/styleguide_spec.rb` expects four cards, and the section's intro sentence (`styleguide/show.html.erb`) says the card shows the name or when the game started.
- Each amended spec records the change in its own changelog, and `spec/docs/spec_amendments_spec.rb` checks the rows (as 028 did for 021 and 022), finding each by the text "spec 121".
- `web/README.md` gets one sentence in "Coming back to a game": a game can be given a name when it is created, and a game with none shows when it started.

## URLs

| Path | Method | Change |
|---|---|---|
| `/games/new` | GET | The form gains the optional name field, after the passphrase and before the power tiles |
| `/games` | POST | Takes an optional `name` (D2). The refusals are 422 pages of the form |
| `/` | GET | A card shows the name (D3) |
| `/games/<id>/host` | GET | The host page shows the name line (D3) |

No route is added.

## User Stories

### Story 1: The host names a game (the first test)

**As a** host
**I want** to type a name when I create a game
**So that** my group can tell it from our others

**Acceptance criteria:**

- [ ] **AC-1.1** *(the first test, a request spec)* Given the right passphrase, a power and the name "Friday group" When it is posted to `/games` Then one game is created with `name` "Friday group", the response redirects to the host page, and the host page shows "Friday group"
- [ ] **AC-1.2** Given `/games/new` Then there is a text input named `name` with a visible label "Game name (optional)", `maxlength="40"`, `autocomplete="off"`, a hint saying it is optional and up to 40 characters, placed after the passphrase field and before the power tiles; the page still shows seven power tiles
- [ ] **AC-1.3** Given no `name`, an empty one, `"   "`, a tab, a newline, a no-break space, a zero-width space (U+200B), a name of joiners only (U+200D), a combining mark only, or U+3164 alone Then the game is created with `name` null
- [ ] **AC-1.4** Given `"  Friday\t\nnight   group\u00A0 "` Then the stored name is "Friday night group" (a tab or newline between words is a space, never a deletion); given a name holding a NUL, an escape, U+202E, U+2066, U+200E or U+200B between letters Then they are removed and the letters stay; given "Friday \u200B group" Then the stored name is "Friday group" (one space); given a name with an emoji joined by U+200D (a family emoji) Then it is stored whole
- [ ] **AC-1.5** Given a name of exactly 40 characters Then the game is created; given 41 characters Then no game and no seat is created, no cookie is set, the page is the form again with status 422 and the one message "Keep the name to 40 characters or fewer."; and the field holds the cleaned name, cut to 40 characters (the first 40 characters of the 41 typed, so one more tap would create exactly that)
- [ ] **AC-1.6** Given a name of 40 multi-byte characters (for example "é" repeated, and an emoji repeated) Then it is accepted, and one of 41 is refused: the limit counts characters
- [ ] **AC-1.7** Given a name of 41 characters before normalisation that is 40 or fewer after it (padding spaces) Then it is accepted
- [ ] **AC-1.8** Given a wrong passphrase with a valid name Then the response is the page of spec 021 AC-1.3 (status 422, "That passphrase isn't right.") and holds the cleaned name in the field; given a wrong passphrase and a name over 40 Then the passphrase message shows and no name message; given a right passphrase, no power and a valid name Then the power message shows and the field holds the name; given a right passphrase, no power and an over-long name Then the power message shows. The wrong-passphrase variants of spec 021 AC-1.4 that post the same name (or none) still give identical responses
- [ ] **AC-1.9** Given a huge `name` (100,000 characters) Then the response is the 422 of AC-1.5, no game is created and the field holds at most 40 characters of it
- [ ] **AC-1.10** Given `name` sent as an array or a hash Then it is treated as no name and the game is created with `name` null
- [ ] **AC-1.11** Given a game created before this feature (a null name) Then every page that follows D3 shows its date and no error

### Story 2: The name on the game card and the host page

**As a** player or host
**I want** to see the name where I see the game
**So that** I know which game a card is

**Acceptance criteria:**

- [ ] **AC-2.1** Given a game named "Friday group" and a browser that holds a seat in it When it requests `/` Then the card's title line (`.game-card__title`) is "Friday group", the card's note line holds "Started <date>" (the `<time>` of spec 028 D4), the card's link and phase header are unchanged
- [ ] **AC-2.2** Given a game with no name Then the card's title line is "Started <date>" and the card has no second date line, exactly as spec 028 shipped it
- [ ] **AC-2.3** Given a host who also holds the host cookie When it requests `/` Then the named card shows the name, the date line, then "You host this game"
- [ ] **AC-2.4** Given the host page of a named game Then under the `h1` there is a `p[data-game-name]` holding a `strong` with the name and then a `p.text-muted[data-game-started]` reading "Started <date>" (a `time`); the `h1` is still "Your game" and the `<title>` is unchanged; and for a game with no name there is no `[data-game-name]` and the `[data-game-started]` paragraph is there alone
- [ ] **AC-2.5** Given two games named alike ("Friday group") with different start days Then their cards are told apart by the date line
- [ ] **AC-2.6** Given the name is shown Then it is plain text: the card holds no link but itself, and the `[data-game-name]` and `[data-game-started]` paragraphs hold no link, no `<br>` and no element other than the `strong` and the `time`
- [ ] **AC-2.7** Given the host page and the home page Then both still send `Cache-Control: no-store`
- [ ] **AC-2.8** Given a named game Then the seat page, the join page, the results pages (after a reveal), the stranger page and every `<title>` hold no name (the sweep of AC-4.3 covers every route; this names the pages the Issue leaves out)

### Story 3: A name is escaped and drawn as text

**Acceptance criteria:**

- [ ] **AC-3.1** Given a game named `<script>alert(1)</script>` When the card and the host page are parsed Then `main` holds no `script` element (the layout's importmap script is outside `main`), the title line's text is exactly `<script>alert(1)</script>` and the raw body holds `&lt;script&gt;`
- [ ] **AC-3.2** Given `"><img src=x onerror=alert(1)>`, `&amp;`, `<b>bold</b>` and `'; DROP TABLE games; --` Then each is drawn as the characters typed: no `img` or `b` element appears in `main`, `&amp;` shows as the five characters `&amp;`, and the games table is intact
- [ ] **AC-3.3** Given a refused form with `"><input autofocus onfocus=alert(1)>` as the name Then the field's `value` attribute is the escaped text, and parsing the page shows one `input` named `name` and no second input
- [ ] **AC-3.4** Given a name with a bidirectional control or an escape character Then the card text and the host page's name hold none (AC-1.4)
- [ ] **AC-3.5** Given the names `Friday group`, `Dad's table` and `Tuesday "board" night` Then they are drawn unchanged, with quotes and apostrophes as the characters typed
- [ ] **AC-3.6** Given the source of `app/views/home/_game_card.html.erb`, `app/views/hosts/_game_name.html.erb`, `app/views/games/new.html.erb` and `app/helpers/game_cards_helper.rb` Then a scan finds none of the words `raw`, `html_safe`, `sanitize`, `simple_format` or `safe_join` (whole words, so "draw" in a comment is no hit) in them (so the name can only reach the page through the escaping helpers)

### Story 4: A name is shown only to a browser that belongs to the game

**As a** player
**I want** nobody to learn a game's name who has no cookie for it
**So that** a name (which may be a family's word for the table) is private to the table

**Acceptance criteria:**

- [ ] **AC-4.1** Given three games A, B and C with distinct names (and the browsers of spec 028 AC-3.1: A's seat; B's seat and C's host cookie; no cookie; junk cookies for all three) When each requests `/` Then the first page holds A's name and neither B's nor C's, the second B's and C's and not A's, and the third and fourth none of them; and each page holds no name of a game with no card (also read from the raw body, not only the cards)
- [ ] **AC-4.2** Given a game named with a distinctive word and the cookie shapes of spec 028 AC-3.3 (a raw value of another game, a re-signed value under another name, the host cookie holding the seat token, a reissued seat's old token, an unsigned value, a tampered value, a cookie for a game that does not exist) Then `/` holds no name, and the stranger page and `/games/<id>/host` for the game hold none either
- [ ] **AC-4.3** Given the invariance sweep's six viewers and a named game When each requests every GET route of `SecrecyRoutes::APP` that has a `sweep` path Then the name is in a response if and only if it is `GET /` to a viewer that holds a cookie for the game (all but the stranger) or `GET /games/:public_id/host` to a viewer that holds the host cookie; every other response, to every viewer, holds no name; and the same exact set is read in the game after one reveal, where the real results pages are served. The sweep's name is not the style guide sample's name (D6)
- [ ] **AC-4.4** Given the stranger's responses of spec 021 AC-5.5 for an existing named game and a missing game Then they are still identical in status, body, headers and cookies, so the name is no oracle for a game's existence
- [ ] **AC-4.5** Given a join code of a named game When `/join`, `/join/<code>` and `/join/<code>/seat` are requested with and without a code Then no response holds the name
- [ ] **AC-4.6** Given a named game Then `seat_status_message` and `results_refresh_message` hold no name
- [ ] **AC-4.7** Given the route table Then `GET /` and `GET /games/:public_id/host` are still `shows: :none` for orders, their `why` says they may show a game's name to a browser whose cookies verify, and the existing guards on which routes may show orders pass unchanged
- [ ] **AC-4.8** Given the source of `home/_game_card.html.erb`, `hosts/_game_name.html.erb` and `game_cards_helper.rb` Then a scan finds no read of `saved_orders`, `SavedOrder`, `Submission`, `submitted?`, `ordered_count` or `orders_for`, so a name line cannot draw an order (as spec 028 AC-3.12)

### Story 5: The screens at 360 pixels, in a real browser

**Acceptance criteria:**

- [ ] **AC-5.1** *(system spec)* Given a browser at 360 pixels When a host creates a game with the name "Friday group" Then the host page shows the name, and `/` in a second browser that joined shows a card with the name and the date line; and a game created with no name shows "Started <date>"
- [ ] **AC-5.2** Given a name of 40 wide characters with no spaces (`W` repeated) Then the create form, the host page and the home page have no sideways scroll at 360 pixels, the name's text sits inside the card and inside the page, the card is at least 44 pixels tall, the phase title and badge do not overlap, and the name field's tap target is at least 44 pixels tall
- [ ] **AC-5.3** Given the name field Then its label is visible and tied to it, it takes focus, and the focus ring is the `focus` token's
- [ ] **AC-5.4** With `SCREENSHOTS=<dir>` the spec writes screenshots of the create form with a name, the home page with a named and an unnamed card, and the host page with a name, at 360 pixels; the pull request holds them under `docs/specs/121-game-name/screens/`

### Story 6: The component, the budget and the documents

**Acceptance criteria:**

- [ ] **AC-6.1** Given `/styleguide` Then the `game-card` section holds four cards, the three of spec 028 (with no name) and a fourth with a name, and `spec/requests/styleguide_spec.rb` expects four and checks the named one
- [ ] **AC-6.2** Given `web/docs/design-system.md` Then the `.game-card` line names #28 (built) and #121 and reads "Name or start date, phase header, your power", and `design_system_spec.rb` checks those words
- [ ] **AC-6.3** Given the stylesheets Then the six files together stay at or under 32,768 bytes, measured as `stylesheet_rules_spec` sums them, on this branch and again after #51's footer (PR #132) is merged in, whichever of the two lands second (it leaves 1,711 bytes today and about 520 after #51); and `stylesheet_rules_spec` passes; the feature uses existing classes and adds a rule only if the system spec shows one is needed, in which case it uses tokens only and no more than 200 bytes
- [ ] **AC-6.4** Given spec 021 Then its version line is at least 1.6.0 and its changelog has a row for spec 121 that names D1, AC-1.1, AC-1.4, AC-1.9, FR-9 and Non-Goals; given spec 028 Then its version is at least 1.1.0 and its changelog has a row for spec 121 that names D3, D4, D9, FR-2, AC-1.1, AC-3.2 and AC-8.1; given spec 022 Then its version is at least 1.10.0 and its changelog has a row for spec 121 that names FR-9 and the host page; `spec_amendments_spec.rb` checks all three rows, and the row of each is found by the text "spec 121"
- [ ] **AC-6.5** Given `web/README.md` Then "Coming back to a game" says a game can be named when it is created and that a game with none shows when it started
- [ ] **AC-6.6** Given the words of spec 020 AC-6.5 Then the scan of `app/`, `lib/`, `spec/` and `config/routes.rb` still passes: no file, comment or fixture of this feature holds the forbidden words (D7)

## Functional Requirements

### FR-1: The column

A migration adds `games.name` (string, null) and the check constraint of D1. It is reversible. `db/schema.rb` is regenerated. `Game.clean_name(value)` is the one place D2's steps live: it calls `CleanName.call`, the shared module that holds them (spec 042). `Game` normalises the `name` attribute with it on assignment (`normalizes`), so no caller stores an uncleaned name, `Game.start!` takes `name: nil`, and `Game` validates the length (`NAME_LIMIT` = 40); the controller calls `clean_name` first so that it can refuse a long name with the form before any game is made.

### FR-2: The form and the controller

`games/new` gains the field of AC-1.2 (inside the existing `field` markup). `GamesController#create` reads `params[:name]`, cleans it, and passes it to `Game.start!(power:, name:)`. A refusal re-renders `new` with the cleaned name (cut to 40 characters) in `@name`. The passphrase check still runs first and in the same way (spec 021 AC-1.7).

### FR-3: Showing it

The card's title line is drawn in the partial `home/_game_card` as the name, escaped by `<%= %>`, or "Started <date>" through the existing `game_started`; there is no title helper, so the scan of AC-3.6 (which forbids `safe_join` and its kin) holds for the helper's file. The note line uses `game_started` when there is a name. The host page's two paragraphs (D3) are a partial, `hosts/_game_name.html.erb`, rendered under the `h1`. No other view reads `game.name`, except `games/new` for the echo. The style guide's fourth sample is a second sample game that has a `name`; the first stays as it is.

## Non-Functional Requirements

### Security

- A name is user input shown to other people. It is drawn as text only (D5), limited (D2) and shown only on pages that already verify the right to see the game (D6).
- The app writes no log line of its own that holds a name, and puts it in no stream, flash, cookie or `<title>`. Rails' request log lists the parameters of a `POST /games` as it lists every form field; `name` is not a secret and is not added to the filter.
- The form keeps forgery protection (spec 021 AC-11.1) and the rate limit of `POST /games` (10 per 5 minutes, which also bounds how often a name can be posted). The specs that post many variants clear the cache between posts, as spec 021's do, or share one example list.

### Reliability

- A refused name never creates a game, a seat or a cookie. The check constraint is the last line of defence.
- A migration on a database with games keeps every game, with a null name.

### Accessibility and layout

- The field has a visible label and a hint tied to it (`aria-describedby`), is at least 44 pixels tall and uses the `control` class. A name wraps rather than scrolling sideways at 360 pixels.

## Error Scenarios

| Situation | Result |
|---|---|
| No name, blank name, whitespace only | A game with no name |
| Name over 40 characters after normalisation | 422, "Keep the name to 40 characters or fewer.", form again with the cleaned name cut to 40, no game |
| Wrong passphrase, valid or invalid name | 422, "That passphrase isn't right.", name echoed (cut to 40), no game |
| Right passphrase, no power, any name | 422, "Pick one of the seven powers." |
| `name` is not a string | No name |
| A name holding markup | Drawn as the characters typed |
| A game made before this feature | The date, as today |

## Open Questions

None. Four choices are marked for Gate A: D3 (the date line stays when a game has a name; and the name is not on the seat page, which a host with a seat reaches from the card), D4 (no editing after creation), D7 (the host's name is not filtered) and D8 (spec 022 is amended too).

## Out of Scope (Future Considerations)

- Renaming a game, or clearing its name (D4).
- The name on the seat page or in a page title.
- A player's display name, and a list of games tied to an account (1.0, #42 to #44).
- Searching or sorting games by name.

## Verification

| What | How |
|---|---|
| 1.x | Request specs, `spec/requests/game_name_spec.rb`, and model specs for `Game.clean_name` and the constraint |
| 2.x | Request specs of the card and the host page; the card's existing specs keep passing for unnamed games |
| 3.x | Request specs with hostile names, read through Nokogiri, and a source scan of the views |
| 4.x | `spec/requests/resume_secrecy_spec.rb` and the sweep in `spec/requests/order_secrecy_spec.rb`, extended with named games and the allowed set |
| 5.x | A system spec, `spec/system/game_name_spec.rb`, at 360 pixels |
| 6.x | The styleguide, design-system, stylesheet-rules, amendments and words specs, and a byte count of the stylesheets |
