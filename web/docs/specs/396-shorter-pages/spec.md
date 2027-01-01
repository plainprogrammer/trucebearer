# Feature 396: Shorter seat and host pages after a reveal

**Type:** architectural
**Status:** Draft
**Version:** 1.0.0
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Branch:** `web/396-shorter-pages`

---

## Problem Statement

After a reveal the seat and host pages are several screens long at 390 by 844 with seven powers (measured: up to 4.7 for a seat and 6.4 for the host). Results are most of that height, and on the host page the controls add another two screens, so a player hunts for their own results and a host scrolls past everything to reach the Reveal button. The maintainer has ruled what folds and what moves (Issue #396, the ruling comment).

## Goals

- A player sees their own power's results first, without opening anything.
- A host reaches "Who has submitted" and "Reveal orders" at the top of the host page.
- Everything else stays on the page, one tap away, in a closed section that says what is inside.
- A live refresh never closes a section a person has opened.
- On a movement turn with seven powers at 390 by 844, the seat page is about 2 screens and the host page about 2.2.

## Non-Goals

- No change to the results pages (seat, host, replaced results) or the history: they show everything unfolded.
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

- [ ] **AC-1.1** Given a seat whose power has a group in the latest revealed results When the seat page is drawn Then that group is the first group of the Results section and is not inside any closed section.
- [ ] **AC-1.2** Given other powers have groups When the seat page is drawn Then all of them are inside one closed section named "The other powers" that says how many powers and orders it holds ("6 powers, 26 orders"), and opening it shows each group as today, in the gem's power order.
- [ ] **AC-1.3** Given a seat's power has a dislodged unit in the latest results When the seat page is drawn Then its "Dislodged" tag is visible without opening anything.
- [ ] **AC-1.4** Given a seat's power has no group in the latest results (it has no units and owes nothing, or it had nothing to retreat) When the seat page is drawn Then the Results section says "<Power> had no orders in this phase." and the other powers are in the closed section.
- [ ] **AC-1.5** Given two or more revealed phases When the seat page is drawn Then "Earlier results" is a closed section that says how many phases it links ("4 phases", "1 phase"), with the same links inside. Given one revealed phase Then there is no such section.
- [ ] **AC-1.6** Given a game that is over (won, drawn, or retired after a reveal) When the seat page is drawn Then AC-1.1 to AC-1.5 hold there too.
- [ ] **AC-1.7** Given a seat's results page, the host's results page or a replaced results page When it is drawn Then every group is open, with no closed section.

### Story 2: A host reveals and reads the results

**As a** host **I want** who has submitted and the Reveal button at the top, and the results folded by power **so that** I reach the button at once and open the power I am asked about.

- [ ] **AC-2.1** Given an open phase When the host page is drawn Then a block headed "Reveal", holding "Who has submitted" and "Reveal orders", comes above the results and below the turn block, "Your own seat", the skipped-phase note, the reopening notice and the board flag banners; the status list and the button appear only there.
- [ ] **AC-2.2** Given 390 by 844, joining closed, some power not yet submitted and no notice or flag banner When the host page is drawn Then "Reveal orders" is within the first screen.
- [ ] **AC-2.3** Given revealed results When the host page is drawn Then each power's group is a section of its own, in the reading order, closed, whose name is the power's badge followed by its outcomes counted by tag word ("5 held, 1 bounced"); opening it shows the group as today.
- [ ] **AC-2.4** Given a group holds a dislodged unit When the host page is drawn Then that section is drawn open. The dislodged banners, the paradox banner and the changed-marker sentence stay outside every closed section.
- [ ] **AC-2.5** Given a group with no rows (a power owed builds that made none) When the host page is drawn Then its summary says "no orders" and its note is inside.
- [ ] **AC-2.6** Given a phase revealed again after a reopening, with changed rows in a group When the host page is drawn Then that group's summary also ends with the count ("3 held, 1 changed").
- [ ] **AC-2.7** Given revealed results When the host page is drawn Then below the groups a button "Read every power's results" links to the host's results page of that phase.
- [ ] **AC-2.8** Given a game that is over When the host page is drawn Then there is no "Reveal" block, and the results fold as above.

### Story 3: A host finds the other controls

**As a** host **I want** the rarely used controls folded under names that say what they hold **so that** the page is short and I still find them.

- [ ] **AC-3.1** Given the host page When it is drawn Then the "Host" section shows "Game history" and whether joining is open without opening anything.
- [ ] **AC-3.2** Given the host page When it is drawn Then the seat list, and in an open phase the stand-in paragraph, are in a closed section "Seats" that says how many seats are held and, if any, how many are not ("5 held, 2 not held").
- [ ] **AC-3.3** Given joining is open When the host page is drawn Then the QR code, the join code, the sentence about joining and "Close joining" are visible and "Seats" is drawn open. Given the host then closes joining When the host page comes back Then "Seats" is closed.
- [ ] **AC-3.4** Given an open phase When the host page is drawn Then "Step into a seat" is a closed section ("order for a player who can't") holding the paragraph and rows of today.
- [ ] **AC-3.5** Given the host page When it is drawn Then a closed section "Change or end the game" holds, of "Edit the board", "Declare a draw after …", "Reopen …" and "Retire this game", those offered today, and its summary names exactly those ("edit the board, draw, reopen, retire"). Given none is offered Then there is no section.
- [ ] **AC-3.6** Given any closed section this feature adds When a person uses a keyboard or a screen reader Then its name is a heading inside its summary, it opens and closes from the keyboard, its state is announced, and its summary is at least the tap-target size tall.

### Story 4: What a person opened stays open

**As a** player or host **I want** a live refresh to leave my opened sections alone **so that** I can go on reading.

- [ ] **AC-4.1** Given a person has opened a closed section on a live page When a refresh redraws the page and the section is for the same thing (the same phase's results, the same control) Then it is still open. This holds for every closed section in the app, "Check the board" and "The board in words" included.
- [ ] **AC-4.2** Given a new reveal When the page refreshes Then the sections of the new results are as the page draws them (closed, a dislodged group open on the host page), whatever was open before.
- [ ] **AC-4.3** Given the page draws a section open that was closed (a board change to check) When a refresh redraws the page Then it opens.
- [ ] **AC-4.4** Given scripts are off When a person taps a summary Then the section opens and closes.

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

### FR-3: A refresh keeps what is open

**Must:**
- Leave an open section open when a refresh redraws the same section.

**Must not:**
- Stop a refresh from opening a section, or from changing what is inside one.

## Design and Contracts

### Data Model

No change.

### Interface Contracts

**Seat page, top to bottom:** heading, phase header, turn block (open game) or game-over lines, standings and map link (over game); Results heading and its lines and banners; the seat's own group; "The other powers" (closed); "Earlier results" (closed); the rest as today.

**Host page, top to bottom:** heading, game name, phase header, turn block, "Your own seat", skipped-phase note, reopening notice, board flag banners; "Reveal" block (open phase); Results heading and its lines and banners; one section per power; "Read every power's results"; "Host" section: "Game history", joining (QR block while open), "Seats", "Step into a seat", "Change or end the game"; the "Your seat isn't open here" paragraph as today.

The "Reveal" block uses the host section's look. A power's heading on the host page is inside its summary, and the group draws no second heading.

**Identity across refreshes:** each section carries an id. A results section's id names the phase, so the next reveal starts fresh. The "Seats" id differs between joining open and joining closed, so closing joining starts it fresh. The refresh rule itself lives with the app's other page scripts: when a page is redrawn in place, the open state of a disclosure section is not removed.

### Documents to update when this ships

- `behavior/results-and-history.md` (where the results sit; own group first and open; what folds).
- `behavior/live-updates.md` (the refresh keeps an open section; where the host's status list is).
- `behavior/board.md` (where "Edit the board" is on the host page).
- `design-system.md` and `/styleguide` (the closed section).
- `CHANGELOG.md`, "Unreleased".

## Non-Functional Requirements

### Performance

- No new database query per power or per phase.

### Security

- No change to who sees what, to the cache headers or to the streams. Nothing new is drawn about the open phase.

### Reliability

- Without scripts both pages work; only keeping a section open through a live refresh needs them, and without them there is no live refresh.

### Styles

- The stylesheets stay within the 34,816 bytes of `web/docs/design-system.md`. No inline style attribute and no `!important`.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A refresh arrives while a section is open | It stays open and its contents are up to date |
| A refresh arrives after a person closed a section the page draws open | It opens again |
| A retired game with no control left | No "Change or end the game" section |
| Retired or over game reached before any reveal | No results, no results sections |
| Seat page of a power with no group | The sentence of AC-1.4, then "The other powers" |

## Open Questions

- None.

## Out of Scope (Future Considerations)

- The guide's capture scripts will need a step that opens a section before `04-results` scrolls to another power's row, and before the host scenes tap "Reissue seat", "Step in", "Edit the board", "Reopen" and "Declare a draw"; the storyboard's host steps will need the new order.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2027-01-01 | Initial spec |
