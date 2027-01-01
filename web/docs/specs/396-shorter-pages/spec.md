# Feature 396: Shorter seat and host pages after a reveal

**Type:** architectural
**Status:** Approved
**Version:** 1.1.0
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Branch:** `web/396-shorter-pages`

---

## Problem Statement

After a reveal the seat and host pages are several screens long at 390 by 844 with seven powers (measured: up to 4.7 for a seat and 6.4 for the host). Results are most of that height, and on the host page the controls add another two screens, so a player hunts for their own results and a host scrolls past everything to reach the Reveal button. The maintainer has ruled what folds and what moves (Issue #396, the ruling comment).

## Goals

- A player on the seat page, or on the seat's results page, sees their own power's results first, without opening anything.
- A host reaches "Who has submitted" and "Reveal orders" at the top of the host page.
- Everything else stays on the page, one tap away, in a closed section that says what is inside.
- A page redrawn in place never closes a section a person has opened.
- After a movement reveal with seven powers at 390 by 844, the seat and host pages are each at most 2.5 screens (measured on the prototype: 2.0 and 2.2).

## Non-Goals

- No folding on the results pages (seat, host, replaced results) or the history, and no change of order on the host's results page, the replaced results or the history.
- No change to the words or order of a result row, to who sees what, or to any route.
- No change to the order screens or pickers (Issue #398 is changing them).
- No change to `guide/`.

## Users and Context

**Primary users:** a player at the table just after a reveal; the host, who reveals, reads the results and now and then manages seats or the game.
**Usage context:** phones at a physical board, in a browser or a native shell, with the page refreshing itself on a reveal.
**User mental model:** "my results", then "what everyone else did"; for the host, "is everyone in, reveal, read it out".

## User Stories

### Story 1: A player reads their own results first

**As a** player **I want** my power's results at the top, open **so that** I can move my pieces without searching.

- [ ] **AC-1.1** Given a seat whose power has a group (rows, a note, or both) in the latest revealed results When the seat page is drawn Then that group is the first group of the Results section and is not inside any closed section.
- [ ] **AC-1.2** Given other powers have groups When the seat page is drawn Then all of them are inside one closed section named "The other powers" that says how many powers and orders it holds ("6 powers, 26 orders"), and opening it shows each group as today, in the gem's power order. Given no other power has a group Then there is no such section.
- [ ] **AC-1.3** Given a seat's power has a dislodged unit in the latest results When the seat page is drawn Then its "Dislodged" tag is visible without opening anything.
- [ ] **AC-1.4** Given a seat's power has no group in the latest results (no row and no note: it has no units and owes nothing, or it had nothing to retreat) When the seat page is drawn Then the Results section says "<Power> had no orders in this phase." before any closed section.
- [ ] **AC-1.5** Given two or more revealed phases When the seat page is drawn Then "Earlier results" is a closed section that says how many phases it links ("4 phases", "1 phase"), with the same links inside. Given one revealed phase Then there is no such section.
- [ ] **AC-1.6** Given a game that is over (won, drawn, or retired after a reveal) When the seat page is drawn Then AC-1.1 to AC-1.5 hold there too.
- [ ] **AC-1.7** Given a seat's results page, the host's results page or a replaced results page When it is drawn Then every group is open, with no closed section; the host's results page and the replaced results keep today's order.
- [ ] **AC-1.8** Given the first movement phase from the starting position revealed with seven powers, no unit dislodged, every seat held and no notice, at 390 by 844 When the seat page is drawn Then the page is at most 2.5 screens tall.
- [ ] **AC-1.9** Given a seat whose power has a group in a revealed phase When that seat's results page of the phase is drawn Then its group comes first and the others follow in the gem's power order.

### Story 2: A host reveals and reads the results

**As a** host **I want** who has submitted and the Reveal button at the top, and the results folded by power **so that** I reach the button at once and open the power I am asked about.

- [ ] **AC-2.1** Given an open phase When the host page is drawn Then a block headed "Reveal", holding "Who has submitted" and "Reveal orders", comes above the results and below the turn block, "Your own seat", the skipped-phase note, the reopening notice and the board flag banners; the status list and the button appear only there. When nobody is left to submit, the turn block's "Review and reveal" stays too.
- [ ] **AC-2.2** Given 390 by 844, a movement phase revealed, joining closed, every seat held including the host's own, some power not yet submitted, and no flash, notice or flag banner When the host page is drawn Then the whole "Reveal orders" button is within the first screen, with or without a game name.
- [ ] **AC-2.3** Given revealed results When the host page is drawn Then each power's group is a section of its own, in the reading order, closed, named by the power's badge and followed by its summary ("1 bounced, 5 held"; "Summary words" below); opening it shows the group as today.
- [ ] **AC-2.4** Given a group holds a dislodged unit When the host page is drawn Then that section is drawn open. The dislodged banners, the paradox banner and the changed-marker sentence stay outside every closed section.
- [ ] **AC-2.5** Given a group with no rows (a power owed builds that made none) When the host page is drawn Then its summary says "no orders" and its note is inside.
- [ ] **AC-2.6** Given a phase revealed again after a reopening, with changed rows in a group When the host page is drawn Then that group's summary also ends with the count ("3 held, 1 changed").
- [ ] **AC-2.7** Given revealed results with at least one group When the host page is drawn Then below the groups a button "Read every power's results" links to the host's results page of that phase.
- [ ] **AC-2.8** Given a game that is over When the host page is drawn Then there is no "Reveal" block, and the results fold as above.
- [ ] **AC-2.9** Given the first movement phase from the starting position revealed with seven powers, no unit dislodged, every seat held, joining closed and no notice or flag, at 390 by 844 When the host page is drawn Then the page is at most 2.5 screens tall.

### Story 3: A host finds the other controls

**As a** host **I want** the rarely used controls folded under names that say what they hold **so that** the page is short and I still find them.

- [ ] **AC-3.1** Given the host page When it is drawn Then the "Host" section shows "Game history" and whether joining is open without opening anything.
- [ ] **AC-3.2** Given the host page When it is drawn Then the seat list, and in an open phase the stand-in paragraph, are in a closed section "Seats" that says how many seats are held and, if any, how many are not ("5 held, 2 not held").
- [ ] **AC-3.3** Given joining is open When the host page is drawn Then the QR code, the join code, the sentence about joining and "Close joining" are visible and "Seats" is drawn open. Given joining is closed When the host page is drawn Then "Seats" is drawn closed.
- [ ] **AC-3.4** Given an open phase When the host page is drawn Then "Step into a seat" is a closed section ("order for a player who can't") holding the paragraph and rows of today.
- [ ] **AC-3.5** Given the host page When it is drawn Then a closed section "Change or end the game" holds, of "Edit the board", "Declare a draw after …", "Reopen …" and "Retire this game", those offered today, and its summary names exactly those ("edit the board, draw, reopen, retire"). Given none is offered Then there is no section.
- [ ] **AC-3.6** Given any closed section this feature adds When it is drawn Then it is the browser's own disclosure control with no role of its own, its name is a heading in its summary, Enter and Space on the summary open and close it, and the summary is at least 44 pixels tall.

### Story 4: What a person opened stays open

**As a** player or host **I want** my opened sections left alone when the page updates itself **so that** I can go on reading.

A page is **redrawn in place** by a live refresh and by a Turbo form whose redirect lands on the same address (a refused board flag, claiming a seat). Every closed section in the app is covered, "Check the board" and "The board in words" included.

- [ ] **AC-4.1** Given a person opened a closed section When the page is redrawn in place and the section is still on it Then it is still open, even when what is inside is new (the next reveal's results).
- [ ] **AC-4.2** Given the host opened a power's group and "Seats" When a seat raises a board flag and its banner appears above them, or the next reveal puts the groups in another order Then both are still open.
- [ ] **AC-4.3** Given a seat opened "Check the board" When they send a flag that is refused (a note over 140 characters) and the page comes back in place Then it is still open.
- [ ] **AC-4.4** Given a section the person did not open When the page is redrawn in place Then it is as the page now draws it: a board check the page now draws open (after a reopening with a board change to check) opens, and a section the page had drawn open and now draws closed ("Seats" after joining closed, a group whose dislodged unit is gone) closes.
- [ ] **AC-4.5** Given scripts are off When a person taps a summary Then the section opens and closes.

A page fetched afresh (Back, a link, a reload, and "Dismiss" on a board flag, which reloads the whole page) draws every section as above, opened or not: these pages are never restored from a cache, and that is accepted.

## Functional Requirements

### FR-1: One kind of closed section

**Must:**
- Use the browser's own disclosure control, the pattern of "Check the board".
- Say in the summary what is inside.

**Must not:**
- Need a script to open or close.
- Remove from either page any row, link, button or sentence it has today (the status list and "Reveal orders" move; nothing else goes).

### FR-2: Summaries say only what is already shown

**Must:**
- Count only the revealed results drawn inside the section, and, for "Seats", the seats listed inside it.

**Must not:**
- Read or count any order, submission or flag of the open phase.

### FR-3: A redraw keeps what a person opened

**Must:**
- Leave open a section a person opened, for as long as that section stays on the page.

**Must not:**
- Hold open a section only the page opened.
- Stop the page from opening a section, or from changing what is inside one.

## Design and Contracts

### Data Model

No change.

### Interface Contracts

**Seat page, top to bottom:** heading, phase header, turn block (open game) or game-over lines, standings and map link (over game); Results heading and its lines and banners; the seat's own group; "The other powers" (closed); "Earlier results" (closed); the rest as today.

**Seat results page:** as today, with the seat's own group first.

**Host page, top to bottom:** heading, game name, phase header, turn block, "Your own seat", skipped-phase note, reopening notice, board flag banners; "Reveal" block (open phase); Results heading and its lines and banners; one section per power; "Read every power's results"; "Host" section: "Game history", joining (QR block while open), "Seats", "Step into a seat", "Change or end the game"; the "Your seat isn't open here" paragraph as today.

The "Reveal" block uses the host section's look. A power's heading on the host page is inside its summary, and the group draws no second heading. "The other powers", "Earlier results", each power on the host page, "Seats", "Step into a seat" and "Change or end the game" are level-three headings; the groups inside "The other powers" keep their level-three headings; "Check the board" keeps its level two. A summary's counts sit beside the heading, not in it.

**Summary words.** Each part joins with ", ". Counts of one take the singular ("1 power", "1 order", "1 phase").

"Orders" counts rows, the holds the app supplied included.

| Section | After its name |
|---------|----------------|
| The other powers | "<n> powers" (groups inside), "<m> orders" (rows inside), then "<d> dislodged" if any row inside is, then "entered by the host" if any group inside says so |
| A power (host) | "<n> <tag word>" for each tag word among its rows, in lower case, "dislodged" first and the rest in the order of the app's table of tag words; a row with two tags counts under both; "Given" is written "support given", or "convoy given" for a convoy's order; "no orders" when there is no row. Then "<n> changed" if any, then "entered by the host" if the group says so |
| Earlier results | "<n> phases" |
| Seats | "<h> held" (a player has the seat), then "<u> not held" if any (open, or nobody holds it) |
| Step into a seat | "order for a player who can't" |
| Change or end the game | "edit the board", "draw", "reopen", "retire", those inside |

**Identity across redraws:** every closed section, the two the app has today included, carries an id on the disclosure element itself, unique on its page and the same from one draw to the next: one for each control and one for each power. Ids name no phase.

**What a person opened** is what the person's own tap or key on a summary opened, noted by the app's page script while that element lives. On an in-place redraw the script keeps the open state of those elements and of no other. A section the person closed and the page still draws open may open again.

### Documents to update when this ships

- `behavior/results-and-history.md` (where the results sit; own group first and open; what folds).
- `behavior/live-updates.md` (the refresh keeps an open section; where the host's status list is).
- `behavior/board.md` (where "Edit the board" is on the host page).
- `design-system.md` and `/styleguide` (the closed section, its long-press rule).
- `behavior/orders.md`, `access.md`, `phase-lifecycle.md` and `games-and-joining.md`, wherever a sentence says where a host control or the seat list sits.
- `CHANGELOG.md`, "Unreleased".

## Non-Functional Requirements

### Performance

- No new database query per power or per phase.

### Security

- No change to who sees what, to the cache headers or to the streams. Nothing new is drawn about the open phase.

### Reliability

- Without scripts both pages work; only keeping a section open through an in-place redraw needs them, and without them there is no in-place redraw.

### Accessibility

- The headings inside summaries are not announced as headings by every screen reader. A VoiceOver check on a real iPhone is listed in the pull request for the maintainer, beside the app's other device checks.
- A summary selects no text on a long press, like the app's other controls.

### Styles

- The stylesheets stay within the 34,816 bytes of `web/docs/design-system.md` (34,517 today, so 299 free), and the style guide's file within 6,144 (3,611 today). One set of rules serves every closed section, taking over the board check's own summary rule. If it cannot fit, stop and raise it with the numbers.
- No inline style attribute and no `!important`.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A redraw arrives while a section the person opened is on the page | It stays open and its contents are up to date |
| A redraw arrives after a person closed a section the page draws open | It may open again |
| A retired game with no control left | No "Change or end the game" section |
| A game with no revealed phase | No results and no results sections |
| A revealed phase where no power has a group | Seat page: the sentence of AC-1.4 alone. Host page: no power sections and no "Read every power's results" |
| A power with a note and no rows | It is a group: shown as the seat's own, counted among the others, or a section on the host page |

## Open Questions

- None.

## Out of Scope (Future Considerations)

- The guide's capture scripts will need a step that opens a section before `04-results` scrolls to another power's row, and before the host scenes tap "Reissue seat", "Step in", "Edit the board", "Reopen" and "Declare a draw"; the storyboard's host steps will need the new order. The list goes in the pull request description; the coordinator files the guide Issue.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2027-01-01 | Initial spec |
| 1.1.0 | 2027-01-01 | A summary says what was given; a closed section's summary words are body size in every section |
