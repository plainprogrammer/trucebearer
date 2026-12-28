# Feature 364: Let the host retire a game

**Type:** architectural
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Branch:** `web/364-retire-game`

---

## Problem Statement

A game ends only by a solo victory or a draw, and every game stays on "Your games" for good. A game that stalled, was set up by mistake or was only a test cannot be ended, and it stays on every player's and the host's home page. The host needs to end it as abandoned and take it off the lists, while the record stays.

## Goals

- The host can retire a game at any stage (never revealed, open, over) from the host page, through a danger confirmation page.
- A retired game takes no further play: no order, reveal, step-in, reissue, edit, draw, reopening, board flag or join.
- Nothing is erased, and nothing that was never public becomes visible to anyone.
- A retired game leaves "Your games" and stays readable to the people who could read it before.

## Non-Goals

- Deleting a game or any part of it.
- Retiring by anyone but the host, or retiring several games at once.
- Bringing a retired game back.

## Users and Context

**Primary users:** the host, a signed-in account, usually on a phone.
**Secondary users:** the seated players, whose home pages lose the game and whose open pages are refreshed.
**Usage context:** after a game has stalled or finished, or to clear a game made by mistake.
**User mental model:** "we are done with this one".

## Decisions from the Maintainer

- **Retire, never delete,** and at any stage behind a danger confirmation (the Issue).
- **The word is Retire:** "Retire this game", "Retire the game", "The host retired this game on 27 Dec 2026." It reads right for an open, an over and a never-started game.
- **It leaves "Your games" for every seat and the host.** Its own addresses keep working. The host also gets a short "Retired games" list on the account page; a claimed seat stays in "Your seats" there; a guest with no claim has a kept link or an open tab.
- **It is final.** The confirmation says it cannot be undone, and the reopen entry goes. Nothing is deleted, so an undo can be added later.

## User Stories

### Story 1: The host retires a game

**As a** host
**I want** to retire a game from its host page, after a confirmation
**So that** a game nobody is playing stops counting as one of ours

**Acceptance criteria:**

- [ ] **AC-1.1** Given the signed-in host of a game that is not retired (nothing revealed; open after a reveal; open on a reopened phase; won by a solo victory; drawn) When the host page is drawn Then it offers "Retire this game", linking to `/games/<id>/host/retire`.
- [ ] **AC-1.2** Given the host of a game that is not retired When they `GET` that address Then a full-page danger confirmation is drawn with the words under "Interface Contracts", `Cache-Control: no-store` and the Turbo no-cache tag; it writes nothing and shows no order, count, power or submitted state.
- [ ] **AC-1.3** Given that confirmation When the host posts it Then the game's retirement time is set, joining is closed if it was open, the response is a 303 to the host page with no banner (the page's own line says it), and no phase, saved order, submission or history record is created, changed or removed.
- [ ] **AC-1.4** Given a retired game When the host posts again (a double tap, a second tab) Then nothing is written, the first retirement time stands and the response is the same 303; a `GET` of the confirmation is that 303 too.
- [ ] **AC-1.5** Given a request from anyone but the host (a seat cookie, another account, a signed-out browser, a legacy host cookie, an unknown game) When it `GET`s or posts the address Then it is the stranger response and nothing is written.

### Story 2: A retired game accepts no play

**As a** table
**I want** every write refused once the game is retired
**So that** a stale page or a second tab cannot change it

**Acceptance criteria:**

- [ ] **AC-2.1** Given a retired game and a seat's order screen left open When it sends any `PUT`, for any phase number (a save, a submit, or a body that cannot be read) Then the response is the 409 page titled "Game retired", saying "This game was retired. Your orders were not saved.", with one button, "Go to your seat", to the seat page; it shows no order and nothing is stored.
- [ ] **AC-2.2** Given a retired game When a seat `GET`s its order screen or a picker for the unrevealed phase Then the response is a 303 to the seat page; for a revealed phase it goes to that phase's results, as now.
- [ ] **AC-2.3** Given a host stepped into a seat before the retirement When any stepped-in order address is requested Then it is the stranger response, and no page draws the "acting as" bar. Leaving the step-in still answers as now.
- [ ] **AC-2.4** Given a retired game When the host requests the reveal, reopening, draw, step-in, reissue or position-editor routes (`GET` or write), the board-flag dismissal, or the close-joining page or post Then the response is a 303 to the host page with no banner and nothing is written. The one-time QR page of a reissue made before the retirement still shows its code, because that token is the seat's only one.
- [ ] **AC-2.5** Given a retired game When a seat posts a board flag Then the response is a 303 to the seat page with "This game was retired. Nothing was sent to the host." and nothing is written.
- [ ] **AC-2.6** Given a game retired while joining was open When its join code is used Then every join route answers as for an unknown code, and a take-a-seat request makes no seat.
- [ ] **AC-2.7** Given a request that passed its page's checks before the retirement committed (a reveal, a save, a reissue, a step-in, a position edit, a flag, a dismissal, a reopening, a draw, a join, a close of joining) When it writes after the retirement Then it stores nothing, changes no time on the game and answers as above, never with an error page.

### Story 3: Pages say the game was retired, and show nothing that was never public

**As a** player
**I want** the game's pages to say it was retired, without showing what was never revealed
**So that** my secret orders stay secret

**Acceptance criteria:**

- [ ] **AC-3.1** Given a retired game When a seat page is drawn Then it shows the phase header, "The host retired this game on <date>.", the history link, the latest and earlier revealed results, and the step-in notice if the host entered this seat in the unrevealed phase; it shows no order link, order count, status list, board check, or board-change, reopening or skipped-phase notice.
- [ ] **AC-3.2** Given a retired game When the host page is drawn Then it shows the retirement line, the latest revealed results, the history link and the Seats list without links; it shows no reveal, edit, step-in, reissue, draw, reopen, retire or close-joining control, no QR code or join code, no status list and no board flag.
- [ ] **AC-3.3** Given a game that was won or drawn and then retired When its seat, host or history page is drawn Then the "Game over" line, the draw row and the final standings show as before, with the retirement line added.
- [ ] **AC-3.4** Given a game retired with neither winner nor draw When any of its pages is drawn Then no "Game over" line, no "The game is over." and no final standings show.
- [ ] **AC-3.5** Given a retired game When a results page or the replaced-results page is drawn Then it carries the retirement line.
- [ ] **AC-3.6** Given England's orders entered before the retirement When every readable route is requested by every kind of viewer, England included Then each answer is the same whether England had none, some, all or different orders, submitted or not, and no response holds any of England's order text, order JSON or counts.
- [ ] **AC-3.7** Given a retired game When a results address for the unrevealed phase is requested Then it is the stranger response (for a reopened phase, a seat or the host goes to their own page, 303, as now).
- [ ] **AC-3.8** Given a retired game When any of its pages is drawn for any viewer Then it carries no signed stream name.

### Story 4: The record stays readable

**As a** table
**I want** what was public before to stay readable
**So that** retiring a game loses nothing

**Acceptance criteria:**

- [ ] **AC-4.1** Given a retired game When the history page is drawn for the host or a seat Then its first row reads "The host retired the game at <time> on <date>.", followed by what the page showed before (a standing draw, how the game ended and the standings, the host's block of the unrevealed phase, the timeline).
- [ ] **AC-4.2** Given a game retired while a reopened phase was open When a seat draws the history page Then, in a block headed with that phase's title, it shows in the seat's form every reopening row of that phase, with "Results it replaced", every draw of it, and the step-ins, reissues, board changes and board flags made in it strictly before its latest replaced reveal (the `revealed_at` of its latest reopening record); it shows none of those four kinds made after that reveal, and nothing a removed phase held.
- [ ] **AC-4.3** Given the same game and a board flag raised before the latest replaced reveal When a seat draws the history page Then the flag's row gives its ending only if the flag ended before that reveal; otherwise, ended later or never ended, it reads that the flag was still open when the phase was revealed.
- [ ] **AC-4.4** Given the same game When the host draws the history page Then the host's block of that phase shows what it showed before, and its reopening rows carry "Results it replaced"; a seat or the host who follows such a link gets those results.
- [ ] **AC-4.5** Given a retired game When a seat holder returns by their cookie, seat link or claimed seat Then the seat page opens as before, and claiming and releasing a seat still work.
- [ ] **AC-4.6** Given a retired game never revealed When a seat draws the history page, or the host draws it and the unrevealed phase has no events Then it shows the retirement row and "No phase has been revealed yet."

### Story 5: A retired game leaves the lists

**As a** player or host
**I want** a retired game gone from "Your games"
**So that** the home page holds only games we care about

**Acceptance criteria:**

- [ ] **AC-5.1** Given a retired game When the home page is drawn for a browser with its seat cookie, a claimed seat, or the host account Then it has no card for it. The home page carries the Turbo no-cache tag, so Back cannot restore a card for it.
- [ ] **AC-5.2** Given an account with 40 retired hosted or claimed games newer than an unretired one When its home page is drawn Then the unretired game is listed (retired games use none of the 40 places of the account's two lists). A retired game named by a cookie still uses one of the 40 cookie ids the page examines, as any dead cookie does.
- [ ] **AC-5.3** Given the host account of retired games When the account page is drawn Then a "Retired games" section lists up to 40 of them, most recently retired first, each with its name or "Started <date>", "Retired <date>" and a link "Open" to its host page; with none the section is not drawn; no other account sees it; the page's number of queries does not grow with them.
- [ ] **AC-5.4** Given a signed-in account with no card to show, whose hosted games or claimed seats include a retired game When the home page is drawn Then its empty sentence reads "You have no games in play. Create one, or join one with a code." and not "You have no games yet."; an account with no retired game reads what it reads now.

### Story 6: Every phone is told

**As a** player
**I want** my open phone to change when the game is retired
**So that** nobody keeps entering orders into a dead game

**Acceptance criteria:**

- [ ] **AC-6.1** Given open pages that listen for results (seat, host, order screen, picker, and the pages of an over game) When the host retires Then one content-free refresh is sent on the game's results stream after the commit; a repeated post sends nothing; no status or host-flag message is sent; a failed cable call is logged and the retirement stands.
- [ ] **AC-6.2** Given a phone that slept through the retirement When it resubscribes with any results name of that game (a phase number or an "over" stamp), or with its host-flag name Then it is sent the one refresh; the page it then draws carries no stream (AC-3.8), so it cannot loop.
- [ ] **AC-6.3** Given a retired game When a status subscriber arrives, or any write that committed before the retirement broadcasts after it (a save, a reveal, a reissue, a join, a position edit, a reopening) Then nothing is sent on the status stream.

## Functional Requirements

### FR-1: Retirement is a fact about the game

Two words that the rules below keep apart. A phase is **unrevealed** when it has no reveal time: a fact about the phase. A game has a phase **open for play** when it has an unrevealed phase and is not retired: a fact about the game.

**Must:**
- Store the retirement once, on the game, by one write that does nothing to a game already retired.
- Give a retired game no phase open for play, so every writer and every screen that plays refuses it, and treat it as over.
- Keep the rules about what may be read on "unrevealed", which retiring does not change, with the two exceptions under "Secrecy rules this adds or changes": a seat no longer reads its own unrevealed orders, and reads a reopened phase's public record again.
- Decide on each page whether the game is over from one read of the game and its phase.

**Must not:**
- Remove, reveal or adjudicate the unrevealed phase, or remove any row.
- Name a winner, a draw or an ending the game did not have.
- Give a retired game what only a game that can be reopened has: the reopen entry and routes, a results stream, a home-page card, the reveal stamp in a stream name, or the line "The game is over."

### FR-2: The unrevealed phase stays secret for good

**Must:**
- Keep the unrevealed phase's saved orders and submissions stored and read by no page. The reveal stays the only reader of a whole phase's orders, and it is refused.
- Refuse every screen that shows a seat its saved orders or count for that phase, the seat's own screens and every refusal page included.

**Must not:**
- Show the host any count of saved orders: retiring discards nothing, so the confirmation has nothing to warn of.

### FR-3: Every write is refused, under the lock too

**Must:**
- Check retirement inside each writer's transaction, read fresh from the database.
- Set the time joining closed only where it is unset and the game is not retired, so a close that was in flight cannot move it.

**Must not:**
- Rely on a check made before the write lock, or answer a refused write with an error page.

### FR-4: The record stays readable

**Must:**
- Keep every access rule for reading: a seat and the host read what they read before; a stranger gets the stranger response.
- Give a seat back what was public of a reopened phase that will never be revealed again.

**Must not:**
- Make anything readable that was never shown to every seat and the host.

### FR-5: Lists and telling

**Must:**
- Leave a retired game off the home page for everyone, and list it to its host on the account page.
- Send the content-free results refresh once, on the retirement.

**Must not:**
- Add a stream or put anything in a message.

## Design and Contracts

### Data Model

- `games.retired_at`: nullable datetime, null until the host retires the game, then set once. One column and not an append-only table, because it happens at most once, like `joining_closed_at`. The history row is read from it. An undo, if ever added, would need a record of its own.
- Retiring sets `joining_closed_at` when it is null, in the same statement. Closing joining frees the join code.
- No other table changes. The history reads the retirement from the game, not from a new event source, because it belongs to no phase and is always the first row.

### Interface Contracts

| Method and path | Who | Answer |
|---|---|---|
| `GET /games/<id>/host/retire` | host | The confirmation; 303 to the host page if retired; stranger otherwise |
| `POST /games/<id>/host/retire` | host | Retire, 303 to the host page; the same 303 if retired; stranger otherwise |

The address carries no phase number, unlike a reveal's or a draw's: retiring is allowed at every stage, so a stale page cannot act on the wrong phase. The `GET` route is a sheet in the native path-configuration rules and in the spec table of pages.

**Words.** Confirmation, heading "Retire this game", danger button "Retire the game", "Back" to the host page. Paragraphs, in order:

1. Without a winner or a draw: "Retiring ends the game for everyone, with no winner and no draw." With one: "The game is already over, and how it ended stays."
2. "It leaves Your games on every phone. Nothing is deleted: the results and the history stay."
3. Only with an unrevealed phase: "<Phase title> will never be revealed. Its orders are never shown to anyone."
4. Only while joining is open: "Joining closes, and the join code stops working."
5. "Every phone is told. This can't be undone."

Other words: page line "The host retired this game on 27 Dec 2026." (an info banner, the date in the table's zone); history row "The host retired the game at 8:47 PM UTC on 27 Dec 2026."

The confirmation is drawn from the game as it is when the page is drawn. A reveal or join between drawing and posting does not stop the retirement.

### Where retiring differs from a draw, and why

A draw is the pattern followed: a host-only danger confirmation, one transaction under the phase lock, a results refresh after the commit, a row in the history. It differs as follows.

- **It removes nothing.** A draw removes the open phase into its record; retiring keeps the phase, its orders and its records, because nothing is to be erased, and a never-revealed game would otherwise have no phase at all.
- **No count on the confirmation**, because nothing is lost.
- **No banner after the post**, because the page it lands on says it.
- **Any stage**, so no phase number in the address and no refusal but "already retired".
- **Final**: no reopening withdraws it.
- **It closes joining and leaves the lists.**
- **No standings of its own.** It ends nothing the table agreed.
- **Its pages carry no stream**, because nothing can change them again. An over game's pages listen for a reopening; a retired game has none. Pages keep the no-cache tag.

### Secrecy rules this adds or changes

For approval, because `docs/behavior/secrecy.md` gains them.

1. A retired game's unrevealed phase is never revealed. Its saved orders and submissions are kept and shown to nobody, the seat that entered them included; a step-in ends. The stepped-into seat keeps its own notice on its seat page. Other seats are never told of a step-in, reissue or board change of a phase that was never public, as after a draw, so the words "the table is told after the reveal" of a step-in into a power nobody holds are not kept when no reveal comes.
2. **A reopened phase that was open at retirement gives its public record back.** While a game goes on, a seat reads nothing of it until it is revealed again. A retired game never reveals it, so a seat reads, of that phase: every reopening row and its replaced results; every draw, which stood on every seat's history; and the step-ins, reissues, board changes and board flags made before the latest replaced reveal. A flag's ending shows only if the flag ended before that reveal, because a flag left open can be ended after a reopening; otherwise it reads as still open when the phase was revealed. All of this was public before. The one row no seat's history has shown is the latest reopening's own, whose facts (when it was made, when the replaced reveal was, the removed phase's title) every seat saw on its notice, timeline and header. Nothing else made after that reveal shows, and no order but those already revealed.
3. A game's name, shown today on the home page, the host page, and the account page's "Your seats" and release confirmation (to the account that claimed the seat), also shows to its host under "Retired games" on the account page.
4. No new stream, no new message and no new count. The results channel refreshes any name of a retired game.

### How the proofs cover the retired state

- The invariance sweep gets a retired game: England's orders are saved while the game is unretired (the writer refuses afterwards), then the game is retired; the sweep compares every viewer, England included. Between states the test clears the retirement directly and retires again at the same frozen instant, so the retirement line and the history row do not differ.
- The name check allows, for a retired game, the host page and the account page to the host viewers, and no home page.
- The route table classifies both new routes as showing no order. The scan that limits who may send the results refresh gains the retirement.

## Non-Functional Requirements

### Performance

- The home page's number of queries does not change for a browser with a card; the empty sentence may cost one more. The history page's number does not grow with the phases.

### Security

- Both routes go through the one host check; a request without the right is the stranger response. The post keeps Rails' forgery protection.

### Reliability

- One transaction; the cable call is made after it and rescued with one warning naming the exception's class.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| Reveal and retire at the same moment | The lock orders them. Reveal first: the phase is revealed and the game is then retired. Retire first: the reveal stores nothing and goes to the host page |
| Save and retire at the same moment | Save first: stored, and never shown. Retire first: 409 page, nothing stored |
| Two retire posts | One write, one refresh; the second writes and sends nothing |
| Draw or reopening form posted after retirement | 303 to the host page, no banner, nothing written |
| The game was reassigned to another account | The old host gets the stranger response |
| Cable failure | Retirement stands; one warning line |

## Open Questions

None.

## Out of Scope (Future Considerations)

- Undoing a retirement. It would need its own record, would have to say whether joining reopens, and would have to end any step-in made before.
- Deleting a game.
- A list of retired games for guests without a claimed seat.
- Any change to the shells' bundled rules (the mobile side keeps its own copy).

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-27 | Initial draft |
