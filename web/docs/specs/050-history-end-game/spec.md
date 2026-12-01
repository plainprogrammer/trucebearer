# Feature 050: The game history, and ending a game

**Status:** Approved
**Version:** 1.0.7
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #50
**Branch:** `web/50-history-end-game`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.7 | 2026-12-01 | Amended by spec 043 (host accounts, #43). Where this spec says "the host cookie" or "the host link", the host is now the signed-in account that hosts the game (spec 043 D9). No behaviour changes. |
| 1.0.6 | 2026-12-01 | Fix for #175, a bug, no new feature: a draw declared during a fall retreat phase now counts the centers the fall's change of ownership gives. **D7** says the standings read such a draw's stored position through the gem's `capture_centers` (as `RulesEngine.capture_centers`) when it is a retreat position, a retreat phase's orders being unplayed and a dislodged unit capturing nothing; **AC-3.2** and the new **AC-3.6** say so; the **Known limit** that said the capture was not counted is replaced by a narrower one: a retreat that was never played is not counted. A draw in any other phase reads as stored |
| 1.0.5 | 2026-12-01 | Patch after the maintainer read the screenshots: every event row is one sentence that names who acted, with its time inline after the verb phrase and the power chip hidden from a screen reader (D4, new AC-2.9). The rows now read "The host stepped in for France at 6:42 PM UTC.", "The host reissued Germany's seat at …", "The host changed the board: NWY given to Germany at …", "France said the board doesn't match the table at …; the host changed the board at …", "The host reopened Spring 1903 · Movement at … (revealed at …); Fall 1903 · Movement was removed." and "The host declared a draw that the table agreed at …; <title> was removed.", then the link "Results it replaced". No behavior, route or style changes |
| 1.0.4 | 2026-12-01 | Patch after the implementation review, no change of behavior: D4 and D11 name the per-kind templates and the real view files; the standings table's power cell is a row header; each "Results it replaced" link carries the phase and reopening in its accessible name; and a Known limit says a draw declared during a fall retreat phase counts centers as that phase's stored position holds them, before the year's change of ownership |
| 1.0.3 | 2026-12-01 | Patch after #49 merged: the history lists a board flag as a row (kind :board_flag, no note) and a removed phase's drift flags in the host-only lines; no other change |
| 1.0.2 | 2026-12-01 | Patch after the build, no change of behavior: AC-4.2's example sentence reads "It holds 2 saved orders and 1 step-in." because the sentence leaves out a zero count (spec 047 D4's words, reused); D5's confirmation line says the draw can be taken back by opening the latest phase again (the words avoid the constant name that a boundary scan watches) |
| 1.0.1 | 2026-12-01 | Patch at Gate B, no change of behavior, approved by the coordinator: (1) D4: a new kind of event is one template per kind chosen by its `kind`, not a branch of one partial, and the row's `li` is written by the event-log partial alone; (2) D11: the history for a viewer is a read model (`GameHistory`) with a viewer concern (`ReadingAccess`), the replaced-results view is `replaced_results/show`, and the history page has no step-in bar and shows no game name; (3) D7 and AC-4.10: in a drawn game the seat page, the host page and the last results page say "Game over: the table agreed a draw." and the history says it by the draw's row, once; (4) D3: the last results page's game-over line carries no history link of its own (its back link serves); (5) D5: the draw confirmation says reopening takes the draw back, the host's link reads "Declare a draw after <title>", and `Game#host_history` also lists draws; (6) AC-9.3: spec 022's FR-9 route table gains the four routes |
| 1.0.0 | 2026-12-01 | Approved at Gate A by the coordinator under the maintainer's delegation. P5 is decided as recommended (the replaced results are linked from each reopening row), and the removed-phase lines stay host-only. No other change to the text |
| 0.2.1 | 2026-12-01 | After round 2 of the Fable review (approve with minor fixes, 10 non-blocking, all taken): the locked block applies every refusal again; the scan and amendment lists are completed; a withdrawn draw shows in the host's open-phase block; a tiebreak orders draws and reopenings; the standings do not count dislodged units; the merge point is described as three additions with a test seam |
| 0.2.0 | 2026-12-01 | After round 1 of the Fable review (4 blocking, 12 non-blocking, all taken): the draw's withdrawn rule is a stored reopening count (D6), the draw routes carry the latest revealed phase's number and a precedence (D5), the host always has the history and sees the open phase's block with its reopening row (D3, D4), the host page offers the draw (D5), the standings of a draw come from the removed phase's stored position (D6, D7), the draw's removed lines are shown (D4), and the list of amended specs is completed (AC-9.3) |
| 0.1.0 | 2026-12-01 | First draft, for review. The maintainer answered P1 to P4 as recommended (relayed by the coordinator); P5, the replaced results, is written at the recommended answer and is still pending |

## Problem Statement

A game at the table runs for dozens of phases, and the app shows only the latest one. Spec 025 shows a phase's results while it is the latest; after that a seat's page keeps a bare list of earlier titles, and the host's page keeps a list of what the host did. Nothing lets the table look back over the whole game: what each phase's orders and results were, when the host stepped in, reissued a seat, corrected the board or took a reveal back, and how the game ended. And a game can end only one way, the gem's solo victory (spec 046 D11). A table that agrees to a draw has no way to say so, and the game never stops. This feature gives the game one history page that every seat and the host can browse, and a way for the host to end the game by a draw the table agreed in person.

## Goals

- Every seat and the host can browse every past phase of the game, in order, with its orders and outcomes (through the existing results pages), after that phase's reveal and never before.
- The history lists what the host did to a phase: step-ins, seat reissues, board corrections and reopenings, each with its power, its time and no order.
- The host can end a game by declaring a draw after the table agrees in person, behind a confirmation.
- A game that has ended, by a solo victory or a draw, says how it ended on every page that says "game over", and shows its final standings.
- The history keeps the results a reopening replaced (decision #33) and shows them.
- Order secrecy holds everywhere in the history: no order of an open phase is visible to anyone who could not see it before.
- Another feature can add its own kind of event to the history by three small, named additions (board drift, #49).

## Non-Goals

- Board drift flags and their events (#49), absent-player notes (#48), accounts (#42 to #44): this feature gives them a place to appear, and builds none of them.
- Other ways to end a game: a seat's resignation, a year limit, the elimination of a power, a vote on the phones, ending a game with no result. A solo victory ends a game as spec 046 D11 says; this feature changes none of its rules.
- A per-year supply-center table (P4), charts, statistics or a rendered map.
- Undoing a draw other than by reopening the latest revealed phase (D8), or ending a game again after it has been reopened by any route but a reveal or a draw.
- Reopening or editing any earlier phase.
- Any change to the rules or the adjudication. Any edit to `adjudicator/`.

## Users and Context

**Primary users:** the players and the host at a physical table, on phones about 360 pixels wide, mid-game ("what did I order in spring 1903?") and at the end ("who finished where?").
**Secondary users:** the agent who builds board drift (#49), who records an event in this history.
**Usage context:** the table argues about what happened two years ago, or has agreed to stop and needs the app to say so. Nobody may be able to use the history to read an order that is still secret.
**User mental model:** "A list of every turn, newest first, that I can open. What the host changed shows up in it. When we agree a draw, the host says so and the game is over."

## Product questions

P1 to P4 were answered by the maintainer on 1 December 2026, each as recommended. P5 was decided by the coordinator under the maintainer's delegation, as recommended.

- **P1. Who sees the history. Decided.** Recommended: every seat and the host see every phase after its reveal. The event rows (step-ins, reissues, board edits, reopenings, the draw) are visible to all, as who, what and when, never an order, and an event appears only once its phase is revealed. Alternatives: only the host sees the event rows; or only the host sees the history. (D1, D4)
- **P2. How a draw is agreed. Decided.** Recommended: the host declares it on the host page after the table agrees in person. Alternative: every surviving seat confirms on its phone. (D5)
- **P3. Who ends a game, and whether it is reversible. Decided.** Recommended: only the host ends a game by draw; a solo victory ends it by itself at the reveal. A draw is withdrawn only by reopening the latest revealed phase (spec 047), which also takes a solo victory back. Declaring a draw removes the phase that is open, with its saved orders, after a warning that gives the same count spec 047 D4 gives. Alternative: a draw is final. (D5, D6, D8)
- **P4. The supply-center table. Decided.** Recommended: `.sc-table` shows the final standings only, on the game-over page of every seat and the host (and on the history page). Alternative: also a count after every year. (D7)
- **P5. The replaced results. Decided** (by the coordinator under the maintainer's delegation, 1 December 2026, because it follows from P1 and from decision #33). Recommended: the history links each reopening to the results it replaced, visible to everyone who can see the history (they were revealed once). Alternative: leave them stored and unseen, as spec 047 does. (D9)

## Decisions

**D1. One history page, for the seats and the host.** `GET /games/:public_id/history` is the one page. It answers a browser that holds the host cookie (the host's view, even when the browser also holds a seat cookie, which is the host's own seat) or a seat cookie (a seat's view); anyone else gets the stranger response, with the same body and headers as every other stranger response. It is never a stepped-in page. It writes nothing and sets no cookie, and its answer to a viewer is `no-store`, as the results pages are. It lists, in this order: how the game ended and the standings when it has ended (D7), the host's block of the open phase (D4), then the timeline (D2) with the event log under each phase (D4). A game with nothing to list says "No phase has been revealed yet." (for the host, when it has no reveal row, no reopening row and no event; for a seat, when the timeline is empty).

**D2. The timeline.** `.timeline` is an ordered list of the game's revealed phases, newest first. Each item is one link row: the phase's title (the header form, "Spring 1901 · Movement"), "revealed" and the time of its latest reveal, and it goes to that phase's results page: the host's results page in the host's view, the seat's own results page in a seat's (spec 025 D4, D8). Those pages show the orders and outcomes, including the changed marker of a phase that was reopened and revealed again (spec 047 D11). A phase that is open, or open again after a reopening, is not in the timeline. The latest revealed phase's results page keeps what it shows today. Under its row each phase lists its events (D4). Every results page gains a link back to the history.

**D3. The links in.** The host page always carries a link "Game history", at every stage of a game, because the host's history holds what the host page's History section held (spec 026 D6, D11, spec 047 D12), which is removed from the host page. The seat page carries it once a phase has been revealed. The "Game over" line of an over game carries it too. The seat page's "Earlier results" list stays. No seat page, order screen or picker links to anything of the draw (D5).

**D4. The events.** `.event-log` is the list under each phase's row, oldest first, of what was done to that phase: a step-in ("<power> stepped in", spec 026), a seat reissue ("<power> seat reissued"), a board change ("board changed: …", spec 027's words) and a reopening ("reopened", with when the results it replaced were revealed, spec 047). One row is one sentence that names who acted ("The host stepped in for France at 6:42 PM UTC."), with its time inline after the verb phrase and never on a line of its own, and, when it is about one power, a power chip before it for scanning that a screen reader skips, because the sentence names the power. A reopening row is one sentence with both times: "The host reopened Spring 1903 · Movement at 6:50 PM UTC (revealed at 6:42 PM UTC); Fall 1903 · Movement was removed.", then the link "Results it replaced". It holds no order, no count and no token. An event belongs to the phase it was made in and is shown under that phase once that phase is revealed. The rest follow from that:
- *The open phase's block* is the host's alone. It sits above the timeline, headed with the open phase's title, and lists the open phase's own events and, when the open phase has been reopened, that reopening's row with what the removed phase held (below), without a "Results it replaced" link while the phase is open. A seat's history has no such block: a reopened phase shows no row of its own to a seat until it is revealed again, and its reopening row then appears under it. (A seat is told of a reopening by the notice spec 047 D6 gives, not by the history.)
- *Reopenings.* A reopening row sits under the phase it reopened. What the removed phase held (its step-ins, reissues and board changes, kept in the record by spec 047 D2) is listed under that row **for the host only**, because the removed phase was never revealed. A seat sees "<title> was removed" and nothing more.
- *The draw* (D5, D6). A draw that stands is the newest thing in the game, so its row is the first row of the history, above the standings, and not under a phase. A draw that was withdrawn (D8) is under the phase it followed, in that phase's event log, in time order; while that phase is open again (reopened out of the draw) the host's open-phase block lists it, because the removed phase's step-ins and reissues live only in the draw's record and the host would otherwise lose them. Like a reopening row it names the removed phase, for everyone, and lists what that phase held, for the host only. At one instant a draw whose phase had k reopenings when it was declared sorts just before that phase's reopening number k + 1, so draw, reopening, draw read in the order they happened.
- *The merge point.* The page reads its events from one list on `Game`, a list of sources, one reader for each kind of event, sorted in the order spec 026 D11 gives. Every kind that joins it answers `kind` (a symbol with a place in the kind order), `created_at`, `phase`, `id` and `host_only?` (false unless the kind says so). A new kind is three small additions: a reader in the list, a place in the kind order and a template for the kind (`histories/entries/_<kind>.html.erb`, patch 1.0.1). Board drift (#49) records a flag in this shape: `kind` `:board_flag`, the power's id, an optional note of one line, and a `host_only?` that #49's spec decides; its fields are #49's. Since 1.0.3 it is built: the flag is a row with the power, the time and how it ended (the host changed the board, the host left it as it is, or still open when the phase was revealed), the entry carries no note and the flag is never host-only, and a removed phase's drift flags are lines of the host-only removed lines.

**D5. Ending a game by a draw.** The host declares it; the table has agreed in person (P2). The routes carry the number of the latest revealed phase, the phase the draw follows, as a reveal's and a reopening's do, so a stale tap can never end a game after a different phase than the one on the host's screen: `GET /games/:public_id/host/phases/:number/draw` is a confirmation page (the `.confirm` page, danger variant, spec 022): it says the game ends, that the results of every phase stay, that no phase can be ordered after it, that everyone is told, that the draw can be taken back by opening the latest revealed phase again, and what the open phase holds that is lost. It writes nothing. `POST` the same path declares it. In one transaction, under the lock every writer of a phase takes, and with every refusal below checked again under it (the second of two taps finds the game already over and writes nothing): the open phase is removed with everything in it, its append-only records and its position snapshotted into the draw's record first as spec 047 D2 does for a reopening, and one `draws` row is written for the phase the number names. The game then has no open phase, so it is over (spec 046 D11), with no winner. After the commit every phone is sent the content-free results refresh a reveal sends (spec 025 D1). The host is sent to the host page (303) with the `info` banner "The game ended in a draw." and no count. The confirmation's count sentence is spec 047 D4's, the same total over all seats; it is given on this page and on the reopening's confirmation, to the host, and nowhere else.

The host page's Host section offers "Declare a draw" (a link to the confirmation, naming the phase) exactly when the game is not over, a phase has been revealed and the open phase is not a reopened one.

A request is answered in this order, the first that matches. A number that is not a plain number, or names no phase or a phase after the current one, is the stranger response. Otherwise a banner on the host page (303), nothing written:
1. the game is over: "The game is already over.";
2. the open phase is itself a reopened phase: "Reveal Spring 1901 · Movement again before declaring a draw." (the reopening's own record must keep its phase, spec 047 D3);
3. no phase has been revealed: "Reveal a phase before declaring a draw.";
4. the number is not the latest revealed phase: "The game has moved on. Check the host page and try again.".

A seat, a stranger and the host of another game get the stranger response and nothing is written. A writer that meets the removed phase (a reveal, a save, a submit, a step-in) ends as spec 047 D10 says, with nothing stored and no error page, and every request that finds the game has no open phase (a reissue, a position edit) ends as spec 046 D11 and AC-7.5 say.

**D6. The draw's record: a `draws` table.** One row per draw, append-only like the other records (update and destroy raise): the phase it follows (foreign key), how many reopenings that phase had when the draw was declared, the snapshot of what the removed phase held (the shape of spec 047 D5's `discarded`, naming the removed phase and listing its step-ins, reissues and board changes), that phase's position in the hash form, and the time declared. It holds no order, no count of orders and no token. It is **withdrawn** when its phase has more reopenings than the row says; the reopening that withdrew it is that phase's reopening number "reopenings before, plus one", and a withdrawn draw never stands again, whatever the clock says. A game may be declared a draw again after a withdrawal, so a game can have several rows, at most one standing: the latest one that is not withdrawn. The removed phase's position is kept because the final standings (D7) are the board as the table had it, including a host's correction of the board in that phase.

**D7. How a game ended, and the final standings.** A game that has ended says how:
- *Solo victory*: "Game over: <Power> won with <n> supply centers." (spec 046 D11, unchanged).
- *Draw*: "Game over: the table agreed a draw." On the history page the draw's own row (D4), which names the time, is the statement: the page does not also draw the "Game over" line.
- *Neither* (a game ended by an older build with no winner): "The game is over." (unchanged).

The text comes from one helper for every page that shows "Game over" (the seat page, the host page, the last results page, the history). `.sc-table`, the final standings (P4), is shown on the game-over page of every seat and the host, and on the history page of a game that has ended. It has one row for each of the seven powers, with the power's badge, its supply centers and its units; a power with no center and no unit reads "Out" (a dislodged unit, which a retreat position holds apart from the units on the board, is not counted as a unit); rows are ordered by centers, then by the gem's order. The numbers are read from the draw's stored position for a draw, except that a draw declared during a retreat phase reads that position after the gem's change of ownership for the fall (`TA.capture_centers`, called through `RulesEngine.capture_centers`; interface.md, "Ownership after a fall"): the phase's orders are unplayed, so the capture runs on the position as it stands, a dislodged unit captures nothing, and a spring retreat position comes back unchanged. A draw in any other phase is read as stored: an adjustment phase was given its ownership when it opened, and a movement phase has not been played. The capture can leave a power with 18 or more centers in a draw, which the table agreed. A game that did not end by a draw is read from the position the gem's next-phase step gives for the last revealed phase (the same read spec 046 D11 makes for the winner, so a center captured in the last fall is counted). One partial draws it in three places: the seat page and the host page of a game that has ended (below the "Game over" line) and the history page. It is the only standings: an open game has none, and no other page has one.

**D8. Reopening and a draw.** Spec 047 lets the host reopen the latest revealed phase of a game that has ended. For a drawn game it does so too: the confirmation says "The table agreed a draw after this phase. Reopening it withdraws the draw: the game goes on from here until a reveal ends it again, or the host declares a draw again." (spec 047 D9's winner sentence stays for a solo victory), and the reopening writes its record as for any phase. The draw is withdrawn by that reopening and by nothing else (D6): its row stays in the history, under its phase, marked "withdrawn when the host reopened <title>". The removed phase does not return: it stays only in the draw's record. A reopened solo victory reads the same way: the reopening row follows the phase's reveal.

**D9. The replaced results (P5).** A reopening's row in the event log has a link "Results it replaced" to `GET /games/:public_id/phases/:number/replaced/:reopening`, where the last segment is the reopening's number among that phase's reopenings, 1 for the first. It shows the results the record kept (spec 047 D5), drawn by the same results section with the position they were adjudicated from, labelled with the time they were revealed and the time they were replaced, and carrying no changed marker. The host cookie gets the host's reading view (spec 025 D8's banners are not drawn), a seat cookie the seat's. A number that is not a plain number, a phase or reopening that does not exist, a phase that is open (so its reopening row is not drawn to a seat, D4) and a request from anyone else are the stranger response. They are results that were public once, and nothing about an open phase is shown.

**D10. Who and when, in every case.** The history, and the replaced results, answer the host and every seat; the draw routes answer the host only. No page, row or link shows an order of a phase that is not revealed. A viewer who loses access (a seat reissued while on the page) gets the stranger response at the next request, as every other page does.

**D11. Files touched (the plan lists each with its reason).**
- New: a migration and `Draw` (model); `HistoriesController`, `DrawsController`, `ReplacedResultsController`; the views `histories/show`, `histories/_timeline`, `histories/_event_log`, `histories/entries/_<kind>`, `draws/show`, `replaced_results/show`, `shared/_standings`; a helper for the game-over words and the standings; the routes.
- Changed: `game.rb` (the list of sources and the history for a viewer, the draw, the standings, the kind order), `phase_results.rb` (a reopening's record as the source of a set of results), `games/show`, `hosts/show`, `step_ins/_history` (removed), `reopenings/show` (the drawn-game sentence), `game_over_helper.rb`, `shared/_game_over`, `results/show`, `host_results/show`, `components.css`, the styleguide view and helper, `docs/design-system.md`, `spec/support/secrecy_routes.rb`, the scan specs, the specs this feature amends (listed in AC-9.3) with `spec/docs/spec_amendments_spec.rb`, and `web/CHANGELOG.md`.
- Never `adjudicator/`. `docs/architecture.md` says a phase stays open until the host reveals it and lists no way to end a game but the gem's; it needs a line for the draw, which is a root change owed to its own pull request (root `AGENTS.md`), named in this pull request's description.

## User Stories and Acceptance Criteria

### Story 1: Browse the game's history

**As a** player or host **I want** to open a list of every past phase **So that** I can look back at any turn.

- [ ] **AC-1.1** *(the first test, a request spec)* Given a game with phases 1 and 2 revealed and 3 open When a seat opens `/games/:id/history` Then the timeline lists "Fall 1901 · Movement" then "Spring 1901 · Movement" (newest first), each with "revealed" and a time and a link to that phase's results page, and phase 3 is not in it.
- [ ] **AC-1.2** Given the host's cookie When the host opens the history Then each link goes to the host's results page, and for a seat to the seat's own; and given a browser holding both the host cookie and the host's own seat cookie Then it is the host's view.
- [ ] **AC-1.3** Given a game with no revealed phase and no event When the history is opened by the host or by a seat Then it says "No phase has been revealed yet." and has no timeline; and given a game whose only phase was revealed and reopened Then the host's history has the reopening's row (D4) and not that sentence, and a seat's has it.
- [ ] **AC-1.4** Given a stranger, a junk cookie and another game's host When each asks for the history Then each gets the stranger response, byte for byte the same as every other stranger response, and nothing is written and no cookie is set; and given a seat or the host Then the response is `no-store`.
- [ ] **AC-1.5** Given a phase reopened and open again Then it is not in the timeline until it is revealed again, and then it is, once.
- [ ] **AC-1.6** Given the host page Then it links to the history in a game with no revealed phase, in an open game, in a reopened game and in an over game; and given the seat page Then it links once a phase has been revealed and not before; and an over game's "Game over" line has the link on both pages.
- [ ] **AC-1.7** Given the host page Then it has no History section of its own, and every kind of row the old section showed (a reveal, a reopening with what its removed phase held, a step-in, a reissue and a board change, each with its time) is on the history page for the host, including those of a phase that is not revealed yet.
- [ ] **AC-1.8** Given a results page and a replaced-results page Then each links back to the history.

### Story 2: What happened to each phase

**As a** table **I want** the history to say what the host changed **So that** nobody argues about what was done.

- [ ] **AC-2.1** Given a step-in, a reissue and a board change made in phase 1, and phase 1 revealed When a seat opens the history Then under phase 1 the event log lists, oldest first, "<power> stepped in", "<power> seat reissued" and "board changed: …" each with a time, and no order, province of an order, count or token.
- [ ] **AC-2.2** Given those events made in the open phase 2 When a seat opens the history Then none of them is on the page; and When the host opens it Then they are, in one block headed with the open phase's title above the timeline, and they carry no order.
- [ ] **AC-2.3** Given events at one frozen instant Then the log lists them in spec 026 D11's kind order, and a later phase's rows never sort before an earlier phase's.
- [ ] **AC-2.4** Given phase 1 reopened and revealed again, with a phase 2 removed that held a step-in, a reissue and a board change When a seat opens the history Then under phase 1 a reopening row says "reopened" with the time and "it had been revealed at" a time, and "<title of phase 2> was removed" with nothing it held; and When the host opens it Then the host also reads one line for each of what phase 2 held (power and time, or the board change's words).
- [ ] **AC-2.5** Given a reopening of a game that had ended Then its row has no removed-phase line.
- [ ] **AC-2.6** Given phase 1 reopened and still open, with phase 2 removed When the host opens the history Then the open phase's block has the reopening row with the removed phase's lines and no "Results it replaced" link, and a seat's history has no row of it.
- [ ] **AC-2.7** *(the merge point)* Given a test source injected into `Game`'s list of sources, with a place in the kind order and a row template for its kind, producing an entry of D4's shape (`kind`, `created_at`, `phase`, `id`, `host_only?`) Then it appears in the log in order under its phase once the phase is revealed, a `host_only?` entry never appears in a seat's history, and the readers of the existing kinds and their order are untouched.
- [ ] **AC-2.8** Given a phase revealed more than once Then its events are listed once, under the phase, and a reopening row for each reopening, oldest first.
- [ ] **AC-2.9** Given any event row (a step-in, a reissue, a board change, a board flag, a reopening, a draw, and each line of what a removed phase held) Then its text, read without the power chip, is one sentence that begins with who acted ("The host …" or "<Power> said …"), has its time inline as "at <time>" after the verb phrase and no time of its own beside the sentence, and the power chip, when there is one, is hidden from assistive technology so that the sentence is read once.

### Story 3: Ending by a solo victory, and the standings

**As a** table **I want** the end of the game written down **So that** we know who won and where everyone finished.

- [ ] **AC-3.1** Given a game whose last reveal named a winner Then the history, the seat page, the host page and the last results page say "Game over: <Power> won with <n> supply centers." exactly as before (spec 046 AC-7.2), and the history, the seat page and the host page have the standings.
- [ ] **AC-3.2** Given a game that has ended Then the seat page, the host page and the history each show `.sc-table`: seven rows in descending centers and then the gem's order, each with the power's badge, its centers and its units, a power with neither shown as "Out", with a solo victory's centers counted as the winner's are (after the fall's change of ownership) and a draw's read from its stored position (AC-4.14), after the fall's change of ownership when the draw ended a retreat phase (AC-3.6); dislodged units are not counted as units.
- [ ] **AC-3.3** Given a game that has not ended, and one that was reopened out of its ending Then no page has the standings.
- [ ] **AC-3.4** Given a game that ended by a solo victory When the host reopens the last phase Then the history keeps the phase's reveal and shows the reopening, the standings are gone, and the game is not over (spec 047 D9).
- [ ] **AC-3.5** Given a game ended by an older build whose last results name no winner Then every page reads "The game is over." and the history, the seat page and the host page have the standings.
- [ ] **AC-3.6** *(model spec)* Given a draw declared in a fall retreat phase, in which a unit stands on a center that is unowned or owned by another power Then the standings count that center for the unit's power, as the gem's change of ownership at the end of the fall gives it, and a dislodged unit captures nothing and is not counted as a unit; and given a draw declared in a spring retreat phase, an adjustment phase, a spring movement phase or a fall movement phase Then the standings are read as the stored position holds them (`spec/models/game_standings_spec.rb`).

### Story 4: The host declares a draw

**As a** host **I want** to end the game when the table agrees a draw **So that** the app stops asking for orders.

- [ ] **AC-4.1** *(a request spec)* Given phase 1 revealed, phase 2 open with orders saved by two seats and a step-in When the host POSTs the draw for phase 1 Then the game is over (no open phase), phase 2 and its orders, submissions and step-in rows are gone, one `draws` row exists for phase 1 naming phase 2 and the step-in in its snapshot and holding phase 2's position, with no order, and the response is a 303 to the host page with "The game ended in a draw." and no count.
- [ ] **AC-4.2** Given the same game When the host opens the confirmation Then the `.confirm` page (danger variant) says the game ends, every phone is told and the results stay, gives "It holds 2 saved orders and 1 step-in." (spec 047 D4's words and counts: the sentence leaves out a zero count), offers "Declare a draw" and "Back", and writes nothing and sets no cookie; and with nothing saved it says "Nothing has been saved in it, so nothing is lost."
- [ ] **AC-4.3** Given the confirmation Then it shows no order, province, seat or submitted state.
- [ ] **AC-4.4** Given an over game, an open phase that is a reopened one (including phase 1 reopened), a game with no revealed phase, and a number that is not the latest revealed phase When the host asks for the confirmation or the draw Then in that precedence the banners of D5 answer (303 to the host page) and nothing changes; and given two POSTs for the same number at once Then one draw is written and the other is the banner "The game is already over."; and given a number that is not plain (`01`, `1.5`, `abc`), unknown or after the current phase Then it is the stranger response.
- [ ] **AC-4.5** Given the host page Then "Declare a draw" is offered exactly when the game is not over, a phase has been revealed and the open phase is not reopened, and names the latest revealed phase; and given a seat page, an order screen and a picker Then none has a link to the draw routes.
- [ ] **AC-4.6** Given a seat, a stranger, a junk cookie and another game's host When any asks for the draw routes Then each gets the stranger response and nothing is written.
- [ ] **AC-4.7** Given forgery protection on When the draw is posted without a form token Then it is refused and nothing changes.
- [ ] **AC-4.8** Given a failure partway (the write of the record raises) Then nothing is changed and the failure is not swallowed.
- [ ] **AC-4.9** Given a draw for phase N and the reveal of the open phase N + 1 run one after the other in either order Then if the draw came first and the reveal is past its access check (simulated by removing the phase before the write) it finds its phase gone and ends as spec 047 D10 says, with nothing stored; and if the reveal came first the draw is the banner of D5's step 4 (the number is no longer the latest revealed phase) and removes nothing; and the game always has either one open phase or none.
- [ ] **AC-4.10** Given a drawn game Then the seat page, the host page, the last results page and the history say "Game over: the table agreed a draw.", offer no order, reveal, status, step-in, edit or reissue control, every route spec 046 AC-7.5 lists answers as for a game that has ended (a reissue and a position edit that find no open phase end as that criterion says), and the host page offers the reopen entry as its only control that writes game state.
- [ ] **AC-4.11** Given a seat on its seat page, a seat on its order screen for the removed phase and the host's own seat page When the host declares the draw in a third session Then within 5 seconds each is on a page that says the game is over, without a tap.
- [ ] **AC-4.12** Given the test cable adapter When a draw is declared Then exactly one message is sent on the game's results stream (the content-free refresh, byte for byte), nothing carries an order, a count, a number or a title, a refused or failed draw sends nothing, and given the adapter raises Then the draw is stored and one warning naming only the exception class is logged.
- [ ] **AC-4.13** Given the history of a game with a standing draw Then the draw is the first row of the page, above the standings and the timeline: "The table agreed a draw", the time and "<title> was removed" for everyone, and for the host one line for each step-in, reissue and board change the removed phase held.
- [ ] **AC-4.14** Given a draw declared after a host's board correction in the removed phase Then the standings show the corrected board.

### Story 5: A drawn game is reopened

**As a** host **I want** to take a draw back **So that** the game can go on when the table changes its mind.

- [ ] **AC-5.1** Given a drawn game When the host opens the reopening's confirmation Then it says "The table agreed a draw after this phase. Reopening it withdraws the draw: the game goes on from here until a reveal ends it again, or the host declares a draw again.", has no count sentence, and the winner sentence is not shown.
- [ ] **AC-5.2** Given the reopening is made Then the game is not over, the phase is open with its orders as saved, the removed phase does not return, the game has no standing draw, the host's open-phase block lists the draw's row with what its removed phase held, and, once the phase is revealed, every viewer's history shows the draw's row under that phase marked "withdrawn when the host reopened <title>".
- [ ] **AC-5.3** Given a draw withdrawn by a reopening, then the phase revealed again and a second draw declared, all at one frozen instant Then the first draw is withdrawn and the second stands, the history shows both, in the order draw, reopening, draw, and a re-reveal that names a winner reads as a solo victory and not as a draw.
- [ ] **AC-5.4** Given the `draws` row Then it is append-only: update and destroy raise; a refused, repeated or failed draw writes none.

### Story 6: The results a reopening replaced (P5)

**As a** player **I want** to see the results a correction replaced **So that** I can check what changed.

- [ ] **AC-6.1** Given phase 1 reopened, corrected and revealed again When a seat or the host follows "Results it replaced" from the reopening row Then the page shows the results the reopening kept (equal, in hash form, to what phase 1 had when it was reopened) with the position they were adjudicated from, the time they were revealed and the time they were replaced, no changed marker, and for the host the reading view without the dislodged-unit banners.
- [ ] **AC-6.2** Given a phase reopened twice Then the first reopening's link shows the first replaced results and the second's the second's.
- [ ] **AC-6.3** Given a number that is not plain (`01`, `1.5`, `abc`), a phase without that reopening, an unknown phase, a stranger and another game's host Then each is the stranger response.
- [ ] **AC-6.4** Given a phase that is open again after a reopening (not yet revealed again) Then its replaced results are the stranger response for everyone, and the host's open-phase block has no link to them.

### Story 7: Secrecy and the boundary

**As a** table **I want** the history never to show an order early **So that** the game stays fair.

- [ ] **AC-7.1** *(secrecy, route table and sweep)* Given `spec/support/secrecy_routes.rb` Then each new route is classified: `GET /games/:public_id/history` (`shows: :none`, `revealed: :all`, swept), `GET /games/:public_id/phases/:number/replaced/:reopening` (`shows: :none`, `revealed: :all`, swept), `GET /games/:public_id/host/phases/:number/draw` (`shows: :count`, as the reopening's confirmation is, with `sweep: :count_page` and an example of its own in two worlds with different numbers of saved orders: its only difference is the count sentence, for the host, and every other viewer gets the stranger response in both) and `POST` of the same path (`shows: :none`); the file's comment on `:count` and the `MOUNT /cable` reason name the draw; the route table spec fails on a route that is not classified; and the invariance sweep also runs in a world with events, a reopened phase and a draw, where every readable page answers every viewer but England identically whatever England has ordered in an open phase.
- [ ] **AC-7.2** Given an open phase with saved orders by every seat Then no page of this feature, for any viewer, contains an order, a province of an order, an order count (except the draw confirmation's, D5, to the host), a power's submitted state, or any text drawn from a saved order.
- [ ] **AC-7.3** Given the code Then `Draw` is named only by its model, `Game`, `DrawsController`, the history and results views and helpers that read it, and the migration and schema (a scan spec); no view or helper names a gem class; and `broadcast_results_refresh` is named only in `game.rb` (its definition, the reopening and the draw) and `phase.rb` (the reveal): the scans of specs 024 AC-2.7 and 025 AC-4.6 are updated and pass.
- [ ] **AC-7.4** Given `PhaseResults` Then it reads only hash forms (spec 025 FR-1); and given the standings Then they are drawn from hash forms, and the gem reads they need (the next-phase step, as `Game#victory` makes, and `capture_centers` for a draw in a retreat phase, D7) go through `RulesEngine`, the only file that names the gem.

### Story 8: The screens at a phone

**As a** player or host **I want** the history to work on my phone **So that** I can read it at the table.

- [ ] **AC-8.1** *(system spec)* Given a 360-pixel viewport When a seat opens the history of a game with many phases and events, the host opens it with the removed-phase lines, the draw confirmation, and the history of a drawn game with the standings Then nothing scrolls sideways, every link and button is at least 44 pixels high, a long row wraps and the standings fit; the pull request shows screenshots and a short GIF on the `pr-media` branch (none are committed).
- [ ] **AC-8.2** *(system spec)* Given the host declares a draw with a seat watching Then the seat's phone, without a reload, goes from its page to the game-over page, and the flow is captured for the pull request.
- [ ] **AC-8.3** *(request spec)* Given a game of 5 phases and one of 60 phases with events Then the history page runs the same number of queries for both.

### Story 9: The parts, the docs and the older specs

**As a** maintainer **I want** the catalog and the older specs to say what this feature changed **So that** the docs stay true.

- [ ] **AC-9.1** Given `/styleguide` Then it shows `.timeline`, `.event-log` (with a nested host-only list) and `.sc-table`, each drawn only through the partial that owns it.
- [ ] **AC-9.2** Given `docs/design-system.md` Then its catalog rows for `.timeline`, `.event-log` and `.sc-table` say "built (#50)".
- [ ] **AC-9.3** Given the specs this feature changes Then each has a changelog row naming spec 050 and the criteria changed, and `spec/docs/spec_amendments_spec.rb` checks them: 022 (an open phase can also be removed by a draw, not only revealed); 024 (the scan of the status stream and the results broadcast); 025 (a results page links back to the history; D3 and AC-4.6, the callers of `broadcast_results_refresh`); 026 D6 and D11 and 027 D4 (the host page's History moved to the history page; the open phase's events stay host-only); 046 D11 and AC-7.5 ("what is #50's": the standings and the draw are built, and playing on after a win is not; the draw's sentence); 047 AC-3.10 and the boundary scans (`spec/models/reopening_boundary_spec.rb` restricts the word `reopenings` as well as the constant, and forbids the constant in any controller, so the replaced route reaches the record through `Phase` or `Game`; the removed `step_ins/_history` leaves its list), AC-6.5 and its Known limit (the replaced results are shown by D9), D2 and D10 and the comments in `step_in.rb`, `reissue.rb` and `position_edit.rb` (a draw also moves the rows of a removed phase into a record), D4, FR-3 and Known limits (the count is given on two pages), AC-3.9 and the `:count` comment in `secrecy_routes.rb`, D9 (a drawn game's sentence), D12 and AC-5.3 (the host page's History moved), and AC-8.1 (the host page's History).
- [ ] **AC-9.4** Given `web/CHANGELOG.md` Then it has the feature's entry under Unreleased, in its own lines.
- [ ] **AC-9.5** Given the stylesheet Then its total weight is within spec 020's cap as it stands on `main` when this merges, the byte count before and after is in the plan, and the cap is not raised without the maintainer's word.

## Functional Requirements

### FR-1: One transaction for a draw

The draw is one transaction under the phase lock, with every refusal of D5 checked again under it: the removal of the open phase with its records (snapshotted first) and the draw's record. All of it is stored or none. The broadcast follows the commit.

### FR-2: The gem decides every rule

Nothing about adjudication, the next phase or the winner changes. A draw is a table's agreement, not a rule: the gem neither reports nor ends it. The standings of a solo victory read the gem's next-phase position, as the winner does.

### FR-3: Secrecy

An event or a result shows only after its phase is revealed, except to the host, who sees the open phase's events and removed-phase lines (they hold no order). The history carries no order, no count of orders and no token. The only count is spec 047 D4's, on the confirmation of a reopening or a draw, for the host.

### FR-4: Words

Every sentence is the app's own, and cites no rule text.

### FR-5: Phone layout

New pages meet the base stylesheet's rules (44-pixel targets, no sideways scroll), at 320 and 390 pixels. A long list of phases stays one column.

## Non-Functional Requirements

### Performance

The history reads one game's rows with a fixed number of queries, not one per phase or per event (AC-8.3).

### Security

Four new routes: the history and the replaced results behind the seat or host check, the draw's confirmation and POST behind the host check, the POST also behind the form token. No new order data leaves the app.

### Reliability

A game with no draw reads as it did. A migration adds one table and changes no row. Every game from before this feature has its history built from the rows it already has.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A stranger, junk cookie, another game's host, or a seat asks for a host route | The stranger response, nothing written (AC-1.4, AC-4.6) |
| The host asks for the draw of a game that is over, whose open phase is reopened, with nothing revealed, or with a stale number | A banner on the host page (303), nothing changed, in D5's precedence (AC-4.4) |
| The host taps "Declare a draw" twice | One draw; the second is the banner "The game is already over." |
| A reveal or a save meets a phase the draw removed | Refused as spec 047 D10 refuses ("That phase was taken back." where a sentence shows), nothing stored (AC-4.9) |
| A reissue or a position edit finds no open phase | As spec 046 D11 and AC-7.5 say (AC-4.10) |
| The draw's write fails partway | Nothing changed, the request fails (AC-4.8) |
| The cable fails | The draw stands, one warning with the class (AC-4.12) |
| A bad number in a history route | The stranger response (AC-4.4, AC-6.3) |
| A game ended by an older build, no winner | "The game is over." (AC-3.5) |

## Known limits

- A draw declared during a fall retreat phase counts the centers after the fall's change of ownership, on the position as it stands (D7). The retreats of that phase were never played, so a center that a dislodged unit would have retreated onto is not counted for it: a retreat that was never played captures nothing, and a power with a dislodged unit may hold fewer centers than it would have at the next phase. A host's edit of the owner of an occupied center in that phase is overridden by the capture, as the gem's next step would have done.
- A phone on the game-over page, or on a results page, is redrawn at its next tap or reload, as spec 047 says; a phone on a live page is redrawn by the refresh.
- The draw confirmation's count can be read again and again (spec 047's limit): it is the cost of warning the host.
- A seat's history has no row for a phase that was removed by a reopening or a draw, only its title under the reopening's or the draw's row; the host also reads what it held.
- A draw does not record who agreed it. The host says the table did.

## Open Questions

- None. P1 to P5 are decided.

## Out of Scope (Future Considerations)

- A per-year supply-center count, a leaderboard across games, an export of the history.
- Ending a game by any other route (a year limit, an elimination, resignation, a phone vote), and playing on after a win other than by reopening.
- Board drift and absent players (#49, #48): they add kinds to the event log through D4's merge point.
- The line in `docs/architecture.md` about the draw: a root change, its own pull request.

## Traceability

| Issue #50 or decision | Where |
|---|---|
| Every past phase with its orders and outcomes | D2, Story 1 |
| Host step-ins and edits | D4, Story 2 |
| Reissues and reopenings, with the replaced results (decision #33) | D4, D9, Story 2, Story 6 |
| Ending a game by a solo victory | D7, Story 3 |
| #175: the standings of a draw in a fall retreat phase | D7, AC-3.2, AC-3.6, Known limits |
| Ending a game by an agreed draw | D5, D6, Story 4 |
| Reopening the phase that ended a game (spec 047 D9) | D8, Story 5 |
| `.timeline`, `.event-log`, `.sc-table` | D2, D4, D7, Story 9 |
| Order secrecy and the boundary | D10, FR-3, Story 7 |
