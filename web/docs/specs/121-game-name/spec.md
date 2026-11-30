# Feature 121: An optional name for a game

**Status:** Draft
**Version:** 0.1.0
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #121
**Branch:** `web/121-game-name`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 0.1.0 | 2026-11-29 | First draft, for review and Gate A |

## Problem Statement

A group with more than one game on the go has no way to tell them apart. The home page's `.game-card` (spec 028) says only when a game started, the phase and the viewer's power; two games begun on one day with the same power differ by phase alone. Spec 021 left names out (D1, FR-9) and spec 028 chose the start date (D4, option (a) there was deferred to this Issue). The host knows the table's own word for the game ("Friday group", "Dad's table") and has no place to type it.

## Goals

- The create form has an optional name field with a length limit; a blank name is stored as none (D1, D2).
- The `.game-card` and the host page show the name when there is one and "Started <date>" when there is not (D3).
- The name is user text shown on shared screens, so it is normalised, length-limited and always escaped (D2, D5).
- A name is shown only to a browser that already belongs to the game: one whose host or seat cookie verifies. Nothing else shows it, and the secrecy sweeps prove it (D6).
- Specs 021 and 028 and the design-system catalog are amended, each with a changelog row (D8).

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

**D1. One nullable column, `games.name`, and a blank name is none.** A string column, null for "no name". The model normalises on assignment (D2) so that `""`, spaces and any other whitespace-only text become `nil`; a database check constraint (`name IS NULL OR length(name) BETWEEN 1 AND 40`, in the manner of `phases_reveal_is_all_or_nothing`) backs it so no path stores an empty or over-long name. Games made before this feature have a null name and keep showing the date. `Game.start!` gains `name: nil`; every existing caller is unchanged.

**D2. The length limit is 40 characters, counted after normalisation; the server refuses a longer name.** 40 holds "Friday night group, the long one" with room to spare, and still wraps in a 360-pixel card (D3). Normalisation, in order:

1. Anything that is not a String (an array or hash sent by a hand-made request) counts as no name.
2. Control characters (`\p{Cc}`) and the bidirectional controls (U+202A to U+202E and U+2066 to U+2069) are removed. The first have no place in a one-line name; the second could make a name on a shared screen read in an order the host did not type.
3. Every run of whitespace (`[[:space:]]`, which includes tabs, newlines, no-break space and the ideographic space) becomes one space, and leading and trailing space is removed. So a name is always one line.
4. An empty result is `nil`.

The limit is then checked on the result with `String#length` (characters, not bytes), and SQLite's `length()` agrees. A name over 40 is refused with status 422 and "Keep the name to 40 characters or fewer.", no game is made and no cookie is set. The field also carries `maxlength="40"` so a phone stops typing at the limit; that is a convenience, not the check. (A browser counts UTF-16 units and the server counts characters, so a name with emoji may be stopped earlier in the browser than the server would refuse it. The server is the rule.) The error is shown after the passphrase and power errors, which keep their order and their one message each. A refused form is shown again with the typed name in the field, cut to its first 40 characters so a huge post is not echoed back; the passphrase is not echoed (it is not today).

Truncating a long name silently was the alternative. Rejected: the host would find "Friday night group, the lon" on every phone and not know why.

**D3. Where the name shows, and what it replaces.**

| Place | With a name | With none |
|---|---|---|
| `.game-card` title line (`.game-card__title`) | the name | "Started <date>" |
| `.game-card` note line (`.game-card__note`, which exists for "You host this game") | a line "Started <date>" before any "You host this game" | none |
| Host page, one line under the `h1` | the name in bold, then "Started <date>" in `text-muted` on its own line | "Started <date>" |

The date is the one `game_started` already draws (a `<time>` in the table's zone, spec 028 D4). With a name, the date moves to the note line, so two games both called "Friday group" are still told apart; this is the one addition to the Issue's wording ("the date otherwise") and costs no CSS, because the note class exists. The host page's `h1` stays "Your game" and its `<title>` is unchanged: a name is user text, and a heading or tab title is the wrong place to let it be the most prominent text on a page (D7).

The name appears in no other place. In particular it is not on the seat page, the join page (a join code is held by anyone who has seen the QR code, so the join page's reader has not yet "already belonged"), the results pages, the stranger page, a `<title>`, a flash, a stream message, `RulesEngine`, or a log line written by the app. (Rails' request log lists parameters, as it lists every form field; the name is not a secret and `name` is not added to the filter.) A long name wraps inside the card and the host page (the body already breaks long words); no ellipsis, no truncation on screen.

**D4. The host cannot change the name after creation, in this Issue.** A later edit needs a route, a confirmation page or form, a host-only check, a `GET`/`POST` classification in the secrecy table, a spec and a screen. That is a feature of its own and not trivial. A typo is avoided by showing the typed name back on an error (D2) and by the field being on the create form, where the host is already looking. If wanted, the follow-up is a small Issue; it is listed in the pull request as owed to the maintainer. (Recommended; the coordinator may confirm or widen it at Gate A.)

**D5. The name is escaped by being drawn as text, and nowhere as markup.** The name is rendered only with `<%= %>` (or `tag` helpers, which escape), never with `raw`, `html_safe`, `sanitize` or `simple_format`, and it is never put in a link, an attribute other than the form field's own `value`, or a script. It is plain text: no Markdown, no links, no line breaks (D2). The form's `value` attribute is escaped by Rails. Hostile names (`<script>alert(1)</script>`, `"><img src=x onerror=alert(1)>`, `&amp;`, `'; DROP TABLE games; --`) are drawn as the characters typed: the proof is in the DOM (no `script`, no `img`, no extra attribute) and in the text (it equals what was typed after normalisation), not in an escaping routine of our own. SQL is not an issue: Active Record binds the value.

**D6. Secrecy: the name is game data, shown only where the page already proves the right.** A name appears on exactly two kinds of page:

- the home page, only on the card of a game the request's cookies verify for (spec 028 D2: the cards are built only from a game that passed `host?` or `seat_of`), and
- the host page, which needs the host cookie.

Both responses are already `no-store`, so a shared cache or Back does not keep a name. No new route and no new query: the card reads `game.name` from the game record the home page already loaded for a verified game, and the host page from the game it already found. Because the name is in the `games` table the page reads for every game id in the cookies, the card partial must not be given a game that failed verification; spec 028's ordering (verify, then read) is unchanged and is proved again with names.

The proof is two checks that work together:

1. `spec/requests/resume_secrecy_spec.rb` (spec 028) gives its three games distinct names and asserts that each browser's home page holds exactly its own games' names and none of the others', for the browsers that hold their own cookies, a junk cookie, a cookie for a missing game and no cookie.
2. The sweep in `spec/requests/order_secrecy_spec.rb` names its game, then requests every readable GET route of `SecrecyRoutes::APP` as each of its six viewers and asserts that the name is in a response only when it is `GET /` for a viewer whose cookies verify (every viewer but the stranger), or `GET /games/:public_id/host` for a viewer who holds the host cookie (the host with a seat, the host with no seat, the host with France's cookie, the host stepped into France). Every other response, including every response to the stranger and every seat page, order page, results page and picker, does not contain the name. The allowed set is written in the spec, so a later page that starts to show a name fails it.

`GET /` and `GET /games/:public_id/host` stay `shows: :none` as to orders; their `why` text in `spec/support/secrecy_routes.rb` says they may show the game's name to a verified browser, and the `POST /games` row says it creates a game with an optional name.

**D7. The words rule (spec 020 AC-6.5) is for our code and fixtures, not for a host's name.** Spec 020's scan forbids the trademarked word and any word starting with its three-letter prefix in `app/`, `lib/`, `spec/` and `config/routes.rb`, and `web/AGENTS.md` bars it from our own screens' prominent text. A host's name is the host's own text on their own table's screens, like a player's name would be. The app has no filter on it (a filter would need a word list in the code, which the scan would forbid) and no spec uses the forbidden words as a fixture: fixtures are "Friday group", "Dad's table" and the like. A host who types the game's name into the field sees it on their group's screens, as any text. The name is never the page's `h1` or `<title>` (D3), which keeps it out of the most prominent places. Raised for the maintainer in the pull request; the recommendation is to accept.

**D8. Amendments to specs 021 and 028, and the catalog.**

- **Spec 021 (1.6.0):** Non-Goals ("A name for a game" is lifted; a player's display name and the "my games" list stay out); AC-1.1 (the page also has an optional name field); AC-1.2 (the game stores the normalised name or none); AC-1.3 and AC-1.5 (a refused form keeps the typed name in the field); a new AC-1.9 (the limit and the refusal); FR-1's `/games/new` row; the error table; FR-9's `games` table (a `name` column) and its "Must not" line, which no longer lists a game name; Out of Scope (the name line goes).
- **Spec 028 (1.1.0):** Goals and Non-Goals (the card shows the name when there is one); D3's card contents; D4 (the title is the name or the date; option (a) is built by #121); the Out-of-Scope line; AC-1.1's card text; AC-8.2 (the catalog words).
- **`docs/design-system.md`:** the `.game-card` row reads "Name or start date, phase header, your power", names #121, and keeps "#28" and "built".
- Each amended spec records the change in its own changelog, and `spec/docs/spec_amendments_spec.rb` checks the rows (as 028 did for 021 and 022).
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
- [ ] **AC-1.3** Given no `name`, an empty one, `"   "`, a tab, a newline or a no-break space Then the game is created with `name` null
- [ ] **AC-1.4** Given a name with leading and trailing spaces, runs of spaces, tabs, newlines or no-break spaces inside, control characters and bidirectional controls Then the stored name is the normalised one of D2 (whitespace runs one space, ends removed, controls removed), and a name that is empty after that is null
- [ ] **AC-1.5** Given a name of exactly 40 characters Then the game is created; given 41 characters Then no game and no seat is created, no cookie is set, the page is the form again with status 422 and the one message "Keep the name to 40 characters or fewer."; and the typed name is back in the field
- [ ] **AC-1.6** Given a name of 40 multi-byte characters (for example "é" repeated, and an emoji repeated) Then it is accepted, and one of 41 is refused: the limit counts characters
- [ ] **AC-1.7** Given a name of 41 characters before normalisation that is 40 or fewer after it (padding spaces) Then it is accepted
- [ ] **AC-1.8** Given a wrong passphrase with a valid name Then the response is the page of spec 021 AC-1.3 (status 422, "That passphrase isn't right.") and holds the name in the field; given a wrong passphrase and a name over 40 Then the passphrase message shows and no name message; given a right passphrase, no power and an over-long name Then the power message shows. The wrong-passphrase variants of spec 021 AC-1.4 that post no name still give identical responses
- [ ] **AC-1.9** Given a huge `name` (100,000 characters) Then the response is the 422 of AC-1.5, no game is created and the page echoes at most 40 characters of it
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
- [ ] **AC-2.4** Given the host page of a named game Then one line under the `h1` shows the name in bold and "Started <date>" in `text-muted` under it; the `h1` is still "Your game" and the `<title>` is unchanged; and for a game with no name the line is "Started <date>" only
- [ ] **AC-2.5** Given two games named alike ("Friday group") with different start days Then their cards are told apart by the date line
- [ ] **AC-2.6** Given the name is shown Then it is plain text: the card's only link is the card, the host page's name line holds no link, no `<br>`, and no element other than a `<strong>` for the name and a `<time>` for the date
- [ ] **AC-2.7** Given the host page and the home page Then both still send `Cache-Control: no-store`
- [ ] **AC-2.8** Given the seat page, the join page, the results pages, the stranger page and every page's `<title>` of a named game Then none contains the name

### Story 3: A name is escaped and drawn as text

**Acceptance criteria:**

- [ ] **AC-3.1** Given a game named `<script>alert(1)</script>` When the card and the host page are parsed Then they hold no `script` element, the title line's text is exactly `<script>alert(1)</script>` and the raw body holds `&lt;script&gt;`
- [ ] **AC-3.2** Given `"><img src=x onerror=alert(1)>`, `&amp;`, `<b>bold</b>` and `'; DROP TABLE games; --` Then each is drawn as the characters typed: no `img` or `b` element appears in the card or the host page line, `&amp;` shows as the five characters `&amp;`, and the games table is intact
- [ ] **AC-3.3** Given a refused form with `"><input autofocus onfocus=alert(1)>` as the name Then the field's `value` attribute is the escaped text, and parsing the page shows one `input` named `name` and no second input
- [ ] **AC-3.4** Given a name with a bidirectional control or an escape character Then it is stored without it (AC-1.4), so the card text holds none
- [ ] **AC-3.5** Given the names `Friday group`, `Dad's table` and `Tuesday "board" night` Then they are drawn unchanged, with quotes and apostrophes as the characters typed
- [ ] **AC-3.6** Given the source of the views and helpers that draw the name Then a scan finds no `raw`, `html_safe`, `sanitize` or `simple_format` applied to it

### Story 4: A name is shown only to a browser that belongs to the game

**As a** player
**I want** nobody to learn a game's name who has no cookie for it
**So that** a name (which may be a family's word for the table) is private to the table

**Acceptance criteria:**

- [ ] **AC-4.1** Given three games A, B and C with distinct names (and the browsers of spec 028 AC-3.1: A's seat; B's seat and C's host cookie; no cookie; junk cookies for all three) When each requests `/` Then the first page holds A's name and neither B's nor C's, the second B's and C's and not A's, and the third and fourth none of them; and each page holds no name of a game with no card (also read from the raw body, not only the cards)
- [ ] **AC-4.2** Given a game named with a distinctive word and the cookie shapes of spec 028 AC-3.3 (a raw value of another game, a re-signed value under another name, the host cookie holding the seat token, a reissued seat's old token, an unsigned value, a tampered value, a cookie for a game that does not exist) Then `/` holds no name, and the stranger page and `/games/<id>/host` for the game hold none either
- [ ] **AC-4.3** Given the invariance sweep's six viewers and a named game When each requests every GET route of `SecrecyRoutes::APP` that has a `sweep` path Then the name appears in a response only for `GET /` to a viewer that holds a cookie for the game (all but the stranger) and `GET /games/:public_id/host` to a viewer that holds the host cookie; every other response, to every viewer, holds no name (the allowed set is written in the spec, so a new page that shows a name fails it)
- [ ] **AC-4.4** Given the stranger's responses of spec 021 AC-5.5 for an existing named game and a missing game Then they are still identical in status, body, headers and cookies, so the name is no oracle for a game's existence
- [ ] **AC-4.5** Given a join code of a named game When `/join`, `/join/<code>` and `/join/<code>/seat` are requested with and without a code Then no response holds the name
- [ ] **AC-4.6** Given a seat reissue, a step-in, a position edit or a reveal Then the broadcast messages (`seat_status_message`, `results_refresh_message`) hold no name, and the page title of every page is unchanged
- [ ] **AC-4.7** Given the route table Then `GET /` and `GET /games/:public_id/host` are still `shows: :none` for orders, their `why` says they may show a game's name to a browser whose cookies verify, and the existing guards on which routes may show orders pass unchanged
- [ ] **AC-4.8** Given the source of the card partial, the card helper and the host page's name line Then a scan finds no read of `saved_orders`, `SavedOrder`, `Submission`, `submitted?`, `ordered_count` or `orders_for`, so a name line cannot draw an order (as spec 028 AC-3.12)

### Story 5: The screens at 360 pixels, in a real browser

**Acceptance criteria:**

- [ ] **AC-5.1** *(system spec)* Given a browser at 360 pixels When a host creates a game with the name "Friday group" Then the host page shows the name, and `/` in a second browser that joined shows a card with the name and the date line; and a game created with no name shows "Started <date>"
- [ ] **AC-5.2** Given a name of 40 wide characters with no spaces (`W` repeated) Then the create form, the host page and the home page have no sideways scroll at 360 pixels, the name's text sits inside the card and inside the page, the card is at least 44 pixels tall, the phase title and badge do not overlap, and the name field's tap target is at least 44 pixels tall
- [ ] **AC-5.3** Given the name field Then its label is visible and tied to it, it takes focus, and the focus ring is the `focus` token's
- [ ] **AC-5.4** With `SCREENSHOTS=<dir>` the spec writes screenshots of the create form with a name, the home page with a named and an unnamed card, and the host page with a name, at 360 pixels; the pull request holds them under `docs/specs/121-game-name/screens/`

### Story 6: The component, the budget and the documents

**Acceptance criteria:**

- [ ] **AC-6.1** Given `/styleguide` Then the `game-card` section also holds a named card, and `spec/requests/styleguide_spec.rb` checks it
- [ ] **AC-6.2** Given `web/docs/design-system.md` Then the `.game-card` line names #28 (built) and #121 and reads "Name or start date, phase header, your power"
- [ ] **AC-6.3** Given the stylesheets Then the total stays at or under 32,768 bytes (measured after `main`, including #51's footer, is merged in) and `stylesheet_rules_spec` passes; the feature uses existing classes and adds a rule only if the system spec shows one is needed, in which case it uses tokens only and no more than 200 bytes
- [ ] **AC-6.4** Given spec 021 Then its version line is at least 1.6.0 and its changelog has a row for spec 121 that names AC-1.1, AC-1.2, AC-1.9, FR-9 and Non-Goals; given spec 028 Then its version is at least 1.1.0 and its changelog has a row for spec 121 that names D3, D4 and AC-1.1; `spec_amendments_spec.rb` checks both rows, and the row of each is found by the text "spec 121"
- [ ] **AC-6.5** Given `web/README.md` Then "Coming back to a game" says a game can be named when it is created and that a game with none shows when it started
- [ ] **AC-6.6** Given the words of spec 020 AC-6.5 Then the scan of `app/`, `lib/`, `spec/` and `config/routes.rb` still passes: no file, comment or fixture of this feature holds the forbidden words (D7)

## Functional Requirements

### FR-1: The column

A migration adds `games.name` (string, null) and the check constraint of D1. It is reversible. `db/schema.rb` is regenerated. `Game` normalises `name` (D2) in one place, `Game.clean_name(value)`, used by the model and by the controller, which asks it for the cleaned value and refuses one longer than `Game::NAME_LIMIT` (40) before any game is made. `Game` validates the length too, so no other caller stores a long name.

### FR-2: The form and the controller

`games/new` gains the field of AC-1.2 (inside the existing `field` markup). `GamesController#create` reads `params[:name]`, cleans it, and passes it to `Game.start!(power:, name:)`. A refusal re-renders `new` with the typed name (cut to 40 characters) in `@name`. The passphrase check still runs first and in the same way (spec 021 AC-1.7).

### FR-3: Showing it

One helper, `GameCardsHelper#game_title(game)`, returns the name when present (as plain, escaped text) and otherwise "Started <date>"; the card and the host page use it. The date line uses the existing `game_started`. No other view reads `game.name`. The styleguide's sample game gains a `name`.

## Non-Functional Requirements

### Security

- A name is user input shown to other people. It is drawn as text only (D5), limited (D2) and shown only on pages that already verify the right to see the game (D6).
- No name is logged by the app, put in a stream, a flash, a cookie or a `<title>`.
- The form keeps forgery protection (spec 021 AC-11.1) and the rate limit of `POST /games` (10 per 5 minutes, which also bounds how often a name can be posted).

### Reliability

- A refused name never creates a game, a seat or a cookie. The check constraint is the last line of defence.
- A migration on a database with games keeps every game, with a null name.

### Accessibility and layout

- The field has a visible label and a hint tied to it (`aria-describedby`), is at least 44 pixels tall and uses the `control` class. A name wraps rather than scrolling sideways at 360 pixels.

## Error Scenarios

| Situation | Result |
|---|---|
| No name, blank name, whitespace only | A game with no name |
| Name over 40 characters after normalisation | 422, "Keep the name to 40 characters or fewer.", form again with the typed name, no game |
| Wrong passphrase, valid or invalid name | 422, "That passphrase isn't right.", name echoed (cut to 40), no game |
| Right passphrase, no power, any name | 422, "Pick one of the seven powers." |
| `name` is not a string | No name |
| A name holding markup | Drawn as the characters typed |
| A game made before this feature | The date, as today |

## Open Questions

None. Three choices are marked for Gate A: D3 (the date line stays when a game has a name), D4 (no editing after creation) and D7 (the host's name is not filtered).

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
