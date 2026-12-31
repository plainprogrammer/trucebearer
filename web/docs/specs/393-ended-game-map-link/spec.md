# Feature 393: link the board map from an ended game's seat page

**Type:** bounded
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-31
**Branch:** `web/393-ended-game-map-link`

## Problem

The map of an over game has its page (`GET /games/<id>/board`, headed "Board map", with "Final board" under the heading), but no page links to it: the only link is on the order screen, which an over game does not have. A player who wants to see how the board ended has to type the address.

## Acceptance Criteria

"The link" is a secondary button reading "See the board map" that leads to `/games/<id>/board`, the same button the order screen has. An "over" game is one that was won, drawn or retired.

- [ ] **AC-1.1** Given a game won by a solo victory When a seat opens its seat page Then the page holds the link once, after the "Game over" line and the final standings, before the results, and outside the action area.
- [ ] **AC-1.2** Given a game ended by a draw When a seat opens its seat page Then the page holds the link, as in AC-1.1.
- [ ] **AC-1.3** Given a game retired before it ended (never revealed, revealed at least once, or retired on a reopened phase) When a seat opens its seat page Then the page holds the link once, after the "retired" line, any step-in notice and the "Game history" button, and before any results.
- [ ] **AC-1.4** Given a game won or drawn and then retired When a seat opens its seat page Then the page holds the link, as in AC-1.1.
- [ ] **AC-1.5** Given a game with a phase open for play (a won or drawn game that was reopened included) When a seat opens its seat page Then the page holds no link to the board map.
- [ ] **AC-1.6** Given an over game's seat page open on a phone When the host reopens the last phase Then the link goes from the page without a reload.
- [ ] **AC-2.1** Given an over game's seat page at a 390 pixel wide screen (won, and retired before it ended) When it is drawn Then the link is at least 44 pixels high and nothing on the page scrolls sideways. It may share a line with "Game history" where both fit, as the two buttons of the results page do.
- [ ] **AC-2.2** Given an over game's seat page When the player taps the link Then the map page shows "Final board", and its "Back to your seat" button leads back to the seat page.
- [ ] **AC-2.3** Given the map page reached by the link When the player uses the browser's Back Then the seat page is shown again with the link.
- [ ] **AC-3.1** Given the system documents When they are read Then they say what is true:
  - `board.md`, "The board map", the "Where it is opened from" point: an over game's seat page has the link; the seat page of an open phase and a stepped-in order screen have none.
  - `phase-lifecycle.md`: the game-ended point, the retired seat page's list of what it keeps, and the "Its map stays" point each say the seat page links the map.
  - `design-system.md`: the board map entries name the partial where it is and the two pages that use it.

## Retired games

Every over game links the map, a retired one included (the maintainer's ruling): the map page already serves that board, the board is public and holds no order, and the seat page of a game retired before it ended shows no board at all.

## Contracts

- The seat page (`GET /games/<id>`) is the only page that changes: in an over game it gains one link, drawn by one line in one place for every over game alike.
- The order screen's link partial moves to the shared partials and is used by both pages, so the words and the look are written once, the button's space below it included. The order screen is drawn as before. Comments that describe the partial or the seat page's contents are made true.
- The seat page of an over game is already refreshed when the host reopens its last phase; the link comes and goes with that redraw, with nothing new sent.
- No route, controller, model, stored data or script changes. The map page, its image and their access check (a seat only) are unchanged; the link holds nothing the seat page does not already hold.
- A line under "Unreleased" in `web/CHANGELOG.md`, and pull request media for the changed screen.

## Out of Scope

- A link from the host page, the results pages, the history or the home page.
- A link on the seat page of an open phase: the order screen is where the map is opened from then.
- Any change to the map page or the drawing. Issue #403 is changing the drawing, so `web/app/models/board_map.rb` is not touched, and in `board.md` only the sentences about where the map is opened from are edited.
