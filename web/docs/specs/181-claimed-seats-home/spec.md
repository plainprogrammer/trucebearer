# Feature 181: Claimed seats on the home page

**Status:** Draft
**Version:** 0.1.0
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #181 ("List claimed seats on the home page")
**Branch:** `web/181-claimed-seats-home`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 0.1.0 | 2026-12-01 | First draft, for review and Gate A |

## Problem Statement

A player who claimed a guest seat with an account (spec 044) can reach that seat from any device where the account is signed in, but only by going to the account page and tapping "Open" on "Your seats". The home page's "Your games" (spec 043 D6) lists the games an account hosts and the games a browser's cookies prove, and nothing else, so a player who signs in on a new phone finds none of their claimed games where they look first. Spec 044 left this out on purpose (its D12, its Non-Goal and "Out of Scope"), so that it would not change the home page while spec 043 was still changing it. Spec 043 has landed, and the maintainer asked for the list in Issue #181.

**This spec reverses spec 044 D12 and its Non-Goal "claimed seats on the home page", at the maintainer's request (Issue #181).** Everything else in spec 044 stands.

## Goals

- A signed-in account sees every game it holds a claimed seat in under "Your games" on the home page, in a browser that has no cookie for that game (D1).
- A game the account both hosts and holds a seat in is one card (D2).
- A seat that was released or reissued no longer lists its game (D3).
- The home page's number of database queries does not grow with the number of claimed seats (D5).

## Non-Goals

- Any change to claiming, releasing, reissuing, `seat_of`, the account page's "Your seats", or what a seat page shows (spec 044).
- Any new card design, route, column, stylesheet rule or words. The card is the one that exists (spec 028 D3, spec 043 D6).
- Showing an order, a submission state, or anything about a seat's owner on the home page (D6).
- Listing games for a signed-out browser. A signed-out browser is listed by its cookies alone, as before.
- Any change to `adjudicator/`, `.github/`, root files or `docs/architecture.md`, which already says a claimed seat opens on any device where the account signs in.

## Users and Context

**Primary user:** a player on a phone who claimed their seat on one device and is now signed in on another, or a signed-in player whose cookie is gone.
**Context:** the home page, a 360-pixel phone, between sessions of a long game.
**Mental model:** "My games are on the home page. I signed in, so my seat's game is there."

## Decisions

**D1. A claimed seat is one more source of "Your games".** For a signed-in browser, "Your games" lists each game in which the account holds a claimed seat (a seat whose account is this account), whether or not the browser holds any cookie of that game. The list is built by `ResumableGames` from its list of sources (spec 043 D6 reserved the place), so the claimed seats are one more source of rows `[game, host, seat]`, and a game that more than one source names is one card (spec 043 D6). The source examines at most `LIMIT` (40) games, newest game first, as the account's hosted games do (spec 043 D6) and as the cookie source examines at most 40 ids (spec 028 D2). A signed-out browser has no such source.

**D2. One card per game.** A game that is a claimed seat and also hosted by the account, or named by a verified cookie of the browser, is one card, as spec 043 D6 says for a game that is both hosted and held. The card says "You host this game" when the account hosts the game, and it shows the power of the account's seat (spec 028 D3). When a verified cookie and the account both name a seat in the game, the cookie's seat is the one shown (the cookie source comes first in the list of sources, and the merge keeps the first seat). Where the card links is unchanged: the host's own seat page when the browser holds the host's own seat, otherwise the host page for a hosted game; for a game the account only holds a seat in, the game's page (D4).

**D3. A released or reissued seat is gone from the list.** The source reads the claim as it is when the page is drawn. A release (spec 044 D9) and a reissue (spec 044 D7) clear the seat's account, so the game is not listed because of that seat from the next request on. A game that a cookie or a hosting account still names stays listed for that reason. Nothing is cached.

**D4. A claimed-seat card links to the seat page.** The card for a game the account only holds a seat in links to the game's own page, `/games/<public id>`, which is the seat page: `seat_of` answers the account's claim when the browser has no valid seat cookie (spec 044 D5), and a browser whose cookie is valid keeps its cookie's seat (the cookie wins). No new link, route or word is needed.

**D5. The home page's queries do not grow with the claims.** The claimed-seat source loads the games and their seats in a fixed number of queries (the account's claimed game ids as a subquery of one games query, then the seats of those games, which the existing `host_seat` and `seat_of` read), and the phases are still loaded once for all sources (spec 046 D11). A spec counts the queries with one claimed seat and with many, and the two are equal. The count is one more games query and one more seats query than the account's hosted games cost, and no query is made for a signed-out browser.

**D6. Order secrecy and who sees what.** The home page shows no order and no submission state, as before. A claimed seat is listed only for the account that holds it: the source filters on the signed-in account, and no other account, cookie or request can list another account's claimed games. A signed-out browser, a browser signed in as another account, and an account that released the seat all see nothing of the claim. A game with no phase at all is dropped from the list, as for every source (spec 043 D6, spec 046 D11).

**D7. A claimed game under "Claim your games".** A playtest game a browser's host cookie still proves (spec 043 D5) is listed under "Claim your games" and, by spec 043 AC-6.6, not as a cookie game. If the signed-in account also holds a claimed seat in that very game, the claimed-seat source still lists it under "Your games": the two cards answer two different questions (play my seat, take over hosting). The account page and the claim page are unchanged.

## Amendments to other specs

This spec amends the following, each with a new version row and no other change to its text: spec 044 to 1.1.0 (D12, AC-8.1, FR-5, the Known-limits line and "Out of Scope": claimed seats are listed on the home page without a cookie; AC-8.2 stands), spec 028 to 1.5.0 (D2 step 2 and step 4: the account's claimed seats are an added source, the query count is as D5 says), and spec 043 to 1.1.1 (D6 and D10: the claimed-seat source is built by #181).

## User Stories

### Story 1: A new device finds the claimed game

- [ ] **AC-1.1** Given an account that claimed a seat in a game, signed in on a browser with no cookie of that game When the home page is drawn Then "Your games" has a card for that game, showing the game's title, the power's name and badge, and the phase header, and it does not say "You host this game"
- [ ] **AC-1.2** Given AC-1.1 When the card is followed Then it opens the game's page as the account's seat (the seat page), with no cookie set or deleted by the home page
- [ ] **AC-1.3** Given a signed-out browser, or a browser signed in as another account, with no cookie of that game When the home page is drawn Then the game is not listed
- [ ] **AC-1.4** Given a game over (spec 046 D11) in which the account holds a claimed seat When the home page is drawn Then it is listed with its last phase's header, as for every source

### Story 2: One card per game

- [ ] **AC-2.1** Given an account that hosts a game and holds a claimed seat in it When the home page is drawn Then the game is one card, says "You host this game", and shows the power of the claimed seat
- [ ] **AC-2.2** Given a browser that holds a valid seat cookie of a game and whose account also claimed a seat in it When the home page is drawn Then the game is one card, with the cookie's seat
- [ ] **AC-2.3** Given an account that holds a claimed seat in a game that a valid host cookie of the browser proves claimable (spec 043 D5) When the home page is drawn Then the game is in "Your games" as the claimed seat (D7) and in "Claim your games" as the claimable game, and neither list changes otherwise
- [ ] **AC-2.4** Given claimed games and hosted games together When the page is drawn Then the cards are in one list, newest game first (spec 028 D3)

### Story 3: A seat that ended no longer lists

- [ ] **AC-3.1** Given a claimed seat the account released (spec 044 D9) and no cookie When the home page is drawn Then the game is not listed
- [ ] **AC-3.2** Given a claimed seat the host reissued (spec 044 D7) and no cookie When the home page is drawn Then the game is not listed
- [ ] **AC-3.3** Given a released seat and a valid seat cookie of that game When the home page is drawn Then the game is listed, because of the cookie

### Story 4: Queries and limits

- [ ] **AC-4.1** Given a signed-in account with one claimed seat and a signed-in account with many claimed seats, no cookies When the home page is drawn Then both make the same number of queries on `games`, `seats` and `phases`, and a signed-out request for a page with claimed games makes none for them
- [ ] **AC-4.2** Given an account with more than 40 claimed seats When the home page is drawn Then the claimed source lists the 40 newest games and no more
- [ ] **AC-4.3** Given an account with no claimed seat When the home page is drawn Then the page is as it was before this spec (the same cards and the same `.empty-state`)

### Story 5: Secrecy

- [ ] **AC-5.1** Given any listing of a claimed seat When the home page is drawn Then it contains no order, no submission state and no text of another account, and the other seats' powers are not shown
- [ ] **AC-5.2** Given the secrecy sweeps (`resume_secrecy_spec`) When they run Then they pass unchanged and `GET /` stays classified `shows: :none`

### Story 6: The specs and the media

- [ ] **AC-6.1** Given spec 044, spec 028 and spec 043 When this Issue is built Then each carries the new version row of "Amendments to other specs", and no spec or spec file still says a claimed seat is not listed on the home page without a cookie
- [ ] **AC-6.2** Given the pull request When it is opened Then its body shows the home page with a claimed-seat card at phone width, and a short clip of signing in on a browser with no cookie, finding the card and opening the seat (the standing pull request media rule)

## Functional Requirements

- **FR-1:** `ResumableGames::SOURCES` gains a claimed-seat source; every source returns rows `[game, host, seat]` and the merge is the existing one (D1, D2).
- **FR-2:** The source returns `[]` for a signed-out request and otherwise the account's claimed games, newest first, at most `LIMIT`, with their seats loaded (D1, D5).
- **FR-3:** A row's `host` is false and its seat is the account's claimed seat of that game. The merge keeps `host` true when another source says the account hosts the game (D2).
- **FR-4:** Nothing in `GameAccess`, `Seat`, `Game`, the routes, the views or the stylesheet changes (D4).

## Non-Functional Requirements

- **Queries:** D5, AC-4.1. The page's total stays a small fixed number of queries on `games`, `seats` and `phases`.
- **Security:** D6. The source reads `Current.account` and nothing a request names.
- **Layout and accessibility:** unchanged; the card is the existing one (one tap target of 44 pixels or more, spec 028 D3).

## Error Scenarios

- A claimed game that has been left with no phase is dropped, not an error (D6).
- A request with an expired session is a signed-out request: no claimed source (D1).

## Open Questions

- None. The card's link is settled by spec 044 D5 (D4).

## Needs

- #44 (merged).

## Out of Scope (Future Considerations)

- A separate "Your seats" heading, a badge that says "claimed", or a release control on the home page.
- Listing a game for an account that never claimed or hosted it.
