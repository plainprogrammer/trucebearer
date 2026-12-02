# Feature 181: Claimed seats on the home page

**Status:** Approved
**Version:** 1.0.1
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #181 ("List claimed seats on the home page")
**Branch:** `web/181-claimed-seats-home`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.1 | 2026-12-01 | Patch at planning (Opus plan review): the Amendments list names one more existing spec that pins the old query count, `spec/requests/over_game_spec.rb`, whose bound of five queries becomes six (D5), and gives the amendment spec's path as `spec/docs/spec_amendments_spec.rb`. No behaviour changes |
| 1.0.0 | 2026-12-01 | Approved at Gate A by the coordinator under the maintainer's delegation, after two Fable reviews; no text change besides this row, the status and the version |
| 0.2.1 | 2026-12-01 | Minor fixes after the second Fable review (verdict: approved with minor fixes, 0 blocking, 6 non-blocking; all taken): the row-wording rules for spec 028 (Amendments), AC-3.7's true wording, D7 skips exactly the claim list, AC-6.1 leaves changelog rows and plans alone, AC-1.2 names the three game cookies, D2 follows the seat shown |
| 0.2.0 | 2026-12-01 | Changed after the first Fable review (verdict: changes required, 4 blocking, 9 non-blocking; all taken).<br>• **B1:** the amendments are inline wording changes, listed one by one, and AC-6.1 checks them (Amendments).<br>• **B2:** the amendment list now names every spec, spec file, document and comment that says the old thing, and the existing specs that pin it (Amendments, AC-6.1).<br>• **B3:** D2 and AC-2.1 are right for a host account that claimed another power's seat.<br>• **B4:** a game a valid host cookie proves claimable is listed only under "Claim your games", so spec 043 AC-6.6 stays true as written (D7, AC-2.3).<br>• Non-blocking: regression guards marked; ACs added for a game with no phase, a session ended elsewhere, two claimed games and the cap with both sources; AC-4.1, AC-4.3 and AC-5.1 made exact; FR-3 says where the seat comes from; the rows' wording hazard is noted |
| 0.1.0 | 2026-12-01 | First draft |

## Problem Statement

A player who claimed a guest seat with an account (spec 044) can reach that seat from any device where the account is signed in, but only by going to the account page and tapping "Open" on "Your seats". The home page's "Your games" (spec 043 D6) lists the games an account hosts and the games a browser's cookies prove, and nothing else, so a player who signs in on a new phone finds none of their claimed games where they look first. Spec 044 left this out on purpose (its D12, its Non-Goal and its "Out of Scope"), so that it would not change the home page while spec 043 was still changing it. Spec 043 has landed, and the maintainer asked for the list in Issue #181.

**This spec reverses spec 044 D12 and its Non-Goal "claimed seats on the home page", at the maintainer's request (Issue #181).** Everything else in spec 044 stands.

## Goals

- A signed-in account sees every game it holds a claimed seat in under "Your games" on the home page, in a browser that has no cookie for that game (D1).
- A game the account both hosts and holds a seat in is one card (D2).
- A seat that was released or reissued no longer lists its game (D3).
- The home page's number of database queries does not grow with the number of claimed seats (D5).

## Non-Goals

- Any change to claiming, releasing, reissuing, `seat_of`, the account page's "Your seats", or what a seat page shows (spec 044).
- Any new card design, route, column, stylesheet rule or words. The card is the one that exists (spec 028 D3, spec 043 D6).
- Showing an order, a submission state, or anything about another seat's owner on the home page (D6).
- Listing games for a signed-out browser. A signed-out browser is listed by its cookies alone, as before.
- Any change to `adjudicator/`, `.github/`, root files or `docs/architecture.md`, which already says a claimed seat opens on any device where the account signs in.

## Users and Context

**Primary user:** a player on a phone who claimed their seat on one device and is now signed in on another, or a signed-in player whose cookie is gone.
**Context:** the home page, a 360-pixel phone, between sessions of a long game.
**Mental model:** "My games are on the home page. I signed in, so my seat's game is there."

## Decisions

**D1. A claimed seat is one more source of "Your games".** For a signed-in browser, "Your games" lists each game in which the account holds a claimed seat (a seat whose account is this account), whether or not the browser holds any cookie of that game. The list is built by `ResumableGames` from its list of sources (spec 043 D6 reserved the place), so the claimed seats are one more source of rows `[game, host, seat]`, named last in the list, and a game that more than one source names is one card (spec 043 D6). The source examines at most `LIMIT` (40) games, newest game first, as the account's hosted games do (spec 043 D6) and as the cookie source examines at most 40 ids (spec 028 D2). Each source is capped on its own, so the whole list can hold more than 40 cards, as it already can. A signed-out browser has no such source.

**D2. One card per game.** A game that is a claimed seat and also hosted by the account, or named by a verified cookie of the browser, is one card, as spec 043 D6 says for a game that is both hosted and held. The card says "You host this game" when the account hosts the game. When a verified cookie and the account both name a seat in the game, the cookie's seat is the one shown (the cookie source comes first in the list of sources, and the merge keeps the first seat). The card's power and link follow the existing rule (spec 028 D3, D5; spec 043 D6): for a hosted game, when the seat shown (the cookie's first, else the account's) is the host's own seat the card shows that power and links to the game's page (the host's own seat page); when it is another power, or there is none, the card shows no power and links to the host page; for a game the account only holds a seat in, the card shows that power and links to the game's page (D4).

**D3. A released or reissued seat is gone from the list.** The source reads the claim as it is when the page is drawn. A release (spec 044 D9) and a reissue (spec 044 D7) clear the seat's account, so the game is not listed because of that seat from the next request on. A game that a cookie or a hosting account still names stays listed for that reason. Nothing is cached. An account whose session has ended is signed out (spec 042) and lists nothing by this source.

**D4. A claimed-seat card links to the seat page.** The card for a game the account only holds a seat in links to the game's own page, `/games/<public id>`, which is the seat page: `seat_of` answers the account's claim when the browser has no valid seat cookie (spec 044 D5), and a browser whose cookie is valid keeps its cookie's seat. No new link, route or word is needed.

**D5. The home page's queries do not grow with the claims.** The claimed-seat source loads the games and their seats in two queries (the account's claimed game ids as a subquery of one games query, then the seats of those games, which `host_seat` and `seat_of` read), however many claims there are. The phases are still loaded once for all sources (spec 046 D11). So a signed-in account with no cookies makes five queries on `games`, `seats` and `phases` when it both hosts games and holds claimed seats (two for the hosted games, two for the claimed ones, one for the phases), a signed-in account with no cookie names no more than that however many claims it holds, and a signed-out browser with no cookies makes none, and a signed-out browser makes no claimed-seat query at all. Cookies add the cookie source's own two as before: a signed-in browser that holds two seat cookies and hosts a game makes six (the example of `spec/requests/over_game_spec.rb`).

**D6. Order secrecy and who sees what.** The home page shows no order and no submission state, as before. A claimed seat is listed only for the account that holds it: the source filters on the signed-in account (`Current.account`) and reads nothing a request names, so no other account, cookie or request can list another account's claimed games. A signed-out browser, a browser signed in as another account, and an account that released the seat see nothing of the claim. A card shows only the viewer's own power. A game with no phase at all is dropped from the list, as for every source (spec 043 D6, spec 046 D11).

**D7. A playtest game a valid host cookie proves claimable is listed only under "Claim your games".** Spec 043 AC-6.6 says such a game is not under "Your games", and holds whatever seat cookie the browser also has. The claimed source follows the same rule: it skips exactly the games the claim list holds, that is the games among `cookie_loaded` whose host cookie is still a valid claim proof (spec 043 D5), so a game is on one list or the other and never on neither (the cookie source examines at most 40 ids, and a game beyond them is on neither claim list nor skipped); nothing is queried for it. The game stays reachable by the claim card, and by the seat page, and from any device that does not hold the host cookie it is listed as a claimed seat. After the host claims it, the cookie no longer proves anything and the game is listed as hosted.

## Amendments

The new rule is written into the older text, each place with a new version row. The rows name the sections they change and no more. The amendment specs find rows by their text, so the new row of spec 028 names "spec 181 (#181)", D2, AC-3.7 and `seat_of`, and cites no other spec by number (not 043, 044, 046 or 121); the rows of specs 044 and 043 are written the same way, checked against `spec/docs/spec_amendments_spec.rb` (the plan reads it).

- **Spec 044 to 1.1.0:** the Non-Goal about "a list of every game an account was ever in" (the home page part), D12 (rewritten: the claimed seats are listed without a cookie, by this spec), AC-8.1 (reversed), FR-5, the Known-limits line "The home page lists a claimed seat only for a game a cookie names", and "Out of Scope: Claimed seats on the home page". AC-8.2 stands.
- **Spec 028 to 1.5.0:** D2 step 2 ("a game with no cookie of the browser is never listed by the account" becomes the claimed source of this spec) and step 4, and AC-3.7 (the three-query bound is for a signed-out browser; a signed-in one adds a fixed number of queries per account source, which this spec's D5 counts). D2 step 4's "at most three queries" says the same.
- **Spec 043 to 1.1.1:** D6 and D10 (the claimed-seat source is the one this spec builds, #181, not #44).
- **Spec 042 D14** already says the list "can show a game a cookie names by the account's seat"; it stays true and is not amended.
- **Not specs:** the comments at the top of `resumable_games.rb` and at its `SOURCES` line, the `why` of `GET /` in `spec/support/secrecy_routes.rb`, `web/README.md` ("Coming back to a game" and the claiming paragraph), and an entry in `CHANGELOG.md` under "Unreleased".
- **Existing specs that pin the old behaviour:** the "lists no game the browser has no cookie of" example in `spec/requests/claimed_seat_access_spec.rb` is reversed, and the `SOURCES` example in `spec/requests/resumable_games_sources_spec.rb` (the list and its comment) names the new source. The query bound of five in `spec/requests/over_game_spec.rb` (the example that signs in the host's phone with two seat cookies) becomes six, because the claimed source always runs its games query.

## User Stories

### Story 1: A new device finds the claimed game

- [ ] **AC-1.1** Given an account that claimed a seat in a game, signed in on a browser with no cookie of that game When the home page is drawn Then "Your games" has a card for that game, showing the game's title, the power's name and badge, and the phase header, and it does not say "You host this game"
- [ ] **AC-1.2** Given AC-1.1 When the card is followed Then it opens the game's page as the account's seat (the seat page), and the home page set and deleted no `host_`, `seat_` or `step_in_` cookie
- [ ] **AC-1.3** Given a signed-out browser, a browser signed in as another account, and an account whose session was ended by "Sign out of other devices", each with no cookie of that game When the home page is drawn Then the game is not listed
- [ ] **AC-1.4** Given a game over (spec 046 D11) in which the account holds a claimed seat When the home page is drawn Then it is listed with its last phase's header, as for every source
- [ ] **AC-1.5** Given two claimed games and no cookies When the home page is drawn Then both are listed, newest game first, each linking to its own game page
- [ ] **AC-1.6** Given a claimed seat in a game that has no phase at all When the home page is drawn Then the game is dropped and the page is drawn without error

### Story 2: One card per game

- [ ] **AC-2.1** Given an account that hosts a game and holds the host's own seat by claim, with no cookie When the home page is drawn Then the game is one card, says "You host this game", shows that power and links to `/games/<id>`; and Given the account claimed another power's seat in its own game Then it is one card, says "You host this game", shows no power and links to `/games/<id>/host` (a guard for what `account_games` already does)
- [ ] **AC-2.2** Given a browser with a valid seat cookie of a game and an account that claimed a different seat in the same game When the home page is drawn Then the game is one card, with the cookie's power (a guard)
- [ ] **AC-2.3** Given an account that holds a claimed seat in a game whose valid host cookie the browser holds (spec 043 D5) When the home page is drawn Then the game is a card under "Claim your games" and not under "Your games" (D7); and Given the same account on a browser without that cookie Then it is under "Your games"
- [ ] **AC-2.4** Given claimed games and hosted games together When the page is drawn Then the cards are in one list, newest game first (spec 028 D3)

### Story 3: A seat that ended no longer lists

- [ ] **AC-3.1** Given a claimed seat the account released (spec 044 D9) and no cookie When the home page is drawn Then the game is not listed
- [ ] **AC-3.2** Given a claimed seat the host reissued (spec 044 D7) and no cookie When the home page is drawn Then the game is not listed
- [ ] **AC-3.3** Given a released seat and a valid seat cookie of that game When the home page is drawn Then the game is listed, because of the cookie (a guard)

### Story 4: Queries and limits

- [ ] **AC-4.1** Given a signed-in account with no cookies that hosts one game and holds one claimed seat, and the same with five hosted games and five claimed seats When the home page is drawn Then each makes five queries on `games`, `seats` and `phases` (D5); and Given a signed-out request with no cookies Then it makes none
- [ ] **AC-4.2** Given an account with more than 40 claimed seats When the home page is drawn Then the claimed source lists the 40 newest of them and no more; and Given 40 hosted games and 40 claimed games Then each source gives its 40 (D1)
- [ ] **AC-4.3** Given an account with no claimed seat When the home page is drawn Then it is as before: `spec/requests/home_games_spec.rb` passes unchanged, and an account with no card of any kind gets the `.empty-state`

### Story 5: Secrecy

- [ ] **AC-5.1** Given a claimed-seat card When the home page is drawn Then the page holds no order and no submission state, no other account's email address or name, and no other power's name
- [ ] **AC-5.2** Given the secrecy sweeps (`resume_secrecy_spec`) When they run Then they pass, and `GET /` is still classified `shows: :none` (its `why` text changes, see Amendments)

### Story 6: The specs, the documents and the media

- [ ] **AC-6.1** Given the Amendments list When this Issue is built Then each named spec carries its new version row and its inline change, the named documents, comments and existing specs say the new thing, and no spec or document outside changelog rows and plan files still says that a claimed seat is not listed on the home page without a cookie
- [ ] **AC-6.2** Given the pull request When it is opened Then its body shows the home page with a claimed-seat card at phone width, and a short clip of signing in on a browser with no cookie, finding the card and opening the seat (the standing pull request media rule)

## Functional Requirements

- **FR-1:** `ResumableGames::SOURCES` gains a claimed-seat source, last; every source returns rows `[game, host, seat]` and the merge is the existing one (D1, D2).
- **FR-2:** The source returns `[]` for a signed-out request and otherwise the account's claimed games, newest first, at most `LIMIT`, with their seats loaded, minus the games of D7 (D1, D5, D7).
- **FR-3:** A row's `host` is false and its seat is found in the game's loaded seats by `account_id`, the same seat `seat_of` answers for the account. The merge keeps `host` true when another source says the account hosts the game (D2).
- **FR-4:** Nothing in `GameAccess`, `Seat`, `Game`, the routes, the views or the stylesheet changes (D4).

## Non-Functional Requirements

- **Queries:** D5, AC-4.1.
- **Security:** D6. The source reads `Current.account` and nothing a request names.
- **Layout and accessibility:** unchanged; the card is the existing one (one tap target of 44 pixels or more, spec 028 D3).

## Error Scenarios

- A claimed game with no phase is dropped, not an error (D6, AC-1.6).
- A request with an expired or ended session is a signed-out request: no claimed source (D3, AC-1.3).

## Open Questions

- None. The card's link is settled by spec 044 D5 (D4); the maintainer's coordinator confirmed the version numbers of the amendments (spec 044 1.1.0, spec 028 1.5.0, spec 043 1.1.1).

## Needs

- #44 (merged).

## Out of Scope (Future Considerations)

- A separate "Your seats" heading, a badge that says "claimed", or a release control on the home page.
- Listing a game for an account that never claimed or hosted it.
