# Feature 047: Correct a phase after the reveal

**Status:** Approved
**Version:** 1.2.2
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #47 (decision #33; recorded in `docs/architecture.md`, "Reopening a revealed phase")
**Branch:** `web/47-reopen-phase`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.2.2 | 2026-12-01 | Amended by spec 043 (host accounts, #43). Where this spec says "the host cookie" or "the host link", the host is now the signed-in account that hosts the game (spec 043 D9). No behaviour changes. |
| 1.2.1 | 2026-12-01 | Fix for #168, a bug, no new feature. **D10:** the reopening's checks under the lock (the phase to reopen, the chain, and the latest revealed phase) now read uncached, as the draw's do. The controller asks the same questions earlier in the request, and the query cache answered the re-reads from before the lock, so a reveal that committed after the controller's checks and before the lock could still pass the "latest revealed phase" check, reopen an earlier phase and remove the phase that reveal had opened. (A second tap was already refused, as a chain, because that check reads a phase the controller never asked about.) A locked query was never cached; the plain ones were. The snapshot the reopening records is read uncached too. Everything else stands |
| 1.2.0 | 2026-12-01 | Amended by spec 050 (the game history and ending a game, #50).<br>• **D2 and D10, and the "never deleted" sentences:** a draw also removes the open phase with what it holds and snapshots the step-ins, reissues and board changes into its own record, under the same lock; a writer that meets a phase a draw removed ends as D10 says.<br>• **D4, FR-3 and Known limits:** the count sentence is given on two pages, the reopening's confirmation and the draw's, to the host only, over the same total.<br>• **D9:** a game ended by a draw has its own sentence on the reopening's confirmation ("The table agreed a draw after this phase. ..."), and the reopening withdraws the draw.<br>• **D12, AC-5.3 and AC-8.1:** the host page's History moved to the game's history page; the reopening's row there links to the results it replaced.<br>• **AC-3.9, AC-3.10 and AC-6.5, and the Known limit on the replaced results:** the `:count` comment in `spec/support/secrecy_routes.rb` names the draw; `broadcast_results_refresh` is named three times in `game.rb` (its definition, the reopening and the draw); `spec/models/reopening_boundary_spec.rb` restricts the word `reopenings` as well as the constant, forbids the constant in any controller, view or helper, allows the draw's model and no longer lists the removed `step_ins/_history`; the replaced results are shown by the replaced results page. Everything else stands |
| 1.1.0 | 2026-12-01 | Amended by spec 049 (board drift, #49).<br>• **D2 and D5:** the snapshot in `discarded` gains a fifth list, `drift_flags` (for each flag in the removed phase: the power, when it was raised, and when and how it ended, or null for both), and **never the player's note**; every new row carries the key, and rows written before it read as having none. The flags' rows are removed with the phase.<br>• **D12:** the History's reopening row keeps the snapshot's flags and does not draw them until #50 does.<br>• **D4:** the warning's sentence is unchanged and does not count flags.<br>• A flag on the phase that is reopened is left as it was (D1) |
| 1.0.1 | 2026-12-01 | Patch at Gate B: AC-8.1's screenshots are published on the `pr-media` branch and not committed (the maintainer's rule). No change of behavior |
| 1.0.0 | 2026-12-01 | Approved at Gate A by the coordinator under the maintainer's delegation. No change to the text |
| 0.3.0 | 2026-12-01 | After round 2 of the Fable review (approve with minor fixes, all taken): a retreat given up is a changed row, not a taken-out order (the gem gives it an implied disband); the version header; D3 and D9 agree with the ACs; a step-in is active when made at or after the reopening; the chain refusal is in the error table and traceability |
| 0.2.0 | 2026-12-01 | After round 1 of the Fable review (7 blocking, 12 non-blocking, all taken): a chain of reopenings is refused while the open phase is itself reopened (D3); a step-in made before a reopening ends with it (D8); the History row lists what was removed (D12); the record keeps no count and keeps the replaced position (D2, D5); the order screen and picker of a removed phase go to the seat page and the channel catches up a phone whose phase is gone (D7); `Phase` owns the count and the removal of a phase's saved orders (D13); the marker also counts orders taken out (D11); and the smaller fixes |
| 0.1.0 | 2026-12-01 | First draft, for review. No product question is open: the maintainer's coordinator confirmed D2's snapshot of the removed phase's records, the answer for a game that has ended (D9) and the new table (D5) |

## Problem Statement

After the host reveals a phase the app opens the next one at once, and the revealed phase can never change again. At a real table a reveal sometimes turns out wrong: a player entered the wrong order, a phone was out of battery, someone realised only when the results were read aloud that a support was meant for another move. The only fix today is to edit the board by hand in the next phase, which leaves the record saying something that did not happen. Decision #33 settles what the app does instead: the host can take back the most recent reveal, the players correct their orders, and the host reveals again, with the history keeping what was replaced and the new results marked as changed.

## Goals

- The host can reopen the most recently revealed phase, behind a confirmation that says what will be lost, and no other phase.
- Reopening undoes the reveal: the phase is open again, with its saved orders as they were, and the phase that followed is removed with everything saved in it.
- Every phone is told, on the pages it already shows and live where the page is live.
- The players, and the host by step-in, correct the orders; the host reveals again; the next phase opens from the new results.
- The reopening is recorded with the results it replaced, so a later screen (#50) can show what changed and when.
- Results revealed again say so, and mark each result that differs from the one it replaced (`.changed-marker`).
- It works for every phase type (movement, retreat, adjustment) and for the phase that ended the game.
- Order secrecy holds: a reopening shows no order to anyone who could not see it before, and the only new fact the host reads is the count in the warning (D4).

## Non-Goals

- A screen that shows the history of corrections or the replaced results (#50 reads the record; this feature stores it and shows the marker where results already show).
- Reopening any phase but the latest revealed one, or undoing a reopening (the host reveals again instead).
- Fixing the board alone: that stays with the position editor on the open phase (#27, D8).
- Absent players and civil disorder (#48), board drift (#49), the game history screen, standings and ending a game (#50), accounts (#42 to #44).
- A seat reopening its own orders, or asking the host to.
- Any change to the rules: the gem adjudicates a reopened phase exactly as it did the first time.
- Any edit to `adjudicator/`.

## Users and Context

**Primary users:** the host, at a physical table, on a phone about 360 pixels wide, a minute after a reveal. The players, who learn the phase is open again and change an order.
**Secondary users:** the agent who builds #50 on the record this feature writes.
**Usage context:** the table has just read the results aloud and someone says "that's not what I meant". The host has to decide fast, the players must not be surprised, and nobody may be able to use the reopening to look at an order that is still secret.
**User mental model:** "Undo the last reveal. Everyone changes what they need to. I reveal again, and the app shows what came out different."

## Decisions

**D1. What reopening does.** The host reopens phase N, the latest revealed phase. In one transaction, under the lock every writer of a phase takes: (1) the phase after N, when there is one, is removed with everything in it (D2); (2) N loses its stored results and its revealed time, so it is the game's open phase again; (3) one `reopenings` row is written (D5). N's own saved orders and its submissions are left exactly as they were: reopening undoes the reveal and nothing the players did before it. N's position, which a reveal never changes, is not touched. The reveal that follows is the ordinary reveal (spec 022, 046): it adjudicates the saved orders as they are then, asks the gem for what follows and opens phase N + 1 again with a new position. Phase numbers stay in a line: N is N, and the phase after it is N + 1 again. A game that is over has no phase after N (D9). The phase removed is always a phase that was never reopened (D3), so no `reopenings` row is ever attached to it.

**D2. What is removed with the next phase, and what is kept of it.** The phase after N goes: its row, its saved orders, its submissions. Three kinds of append-only record may also be attached to it: the step-ins, the reissues and the position edits made in it (specs 026 D1, D10 and 027 D4). They are facts about the table that stay true (the host did enter a seat; a seat did change hands), so the reopening **snapshots them into its own record before they go** (`discarded`, D5), and removes the rows, which could not otherwise point at a phase that no longer exists. The snapshot holds, for each kind, the power (for a step-in or a reissue) or the edit's own detail (for a position edit) and the time, never an order and never a token. It holds no count of the saved orders and none of the submissions: nothing needs them after the warning (D4) has been read, and a stored count of a secret phase's orders would be one more fact to guard. This amends the "never deleted" sentences of specs 026 and 027: nothing is lost, it is moved into a record that is itself append-only. A draw removes the open phase the same way and snapshots the same three kinds into the draw's own record, which holds no order and no count either (spec 050 D5, D6). A seat's new token stays: a reissue made in the removed phase is not undone, only recorded.
*Why not refuse to reopen when such records exist:* it would strand a host who edited the board in the new phase before noticing the old reveal was wrong, which is the case reopening exists for. *Why not keep the removed phase's row:* every reader of "the open phase", "the latest phase" and "over" would need a filter, and a missed one would show a phase that was taken back.

**D3. Only the latest revealed phase, host only, behind a confirmation.** A reopening is addressed to a phase number, as a reveal is (spec 022 D7), so a stale tap can never reopen a different phase than the one on the host's screen: `GET /games/:public_id/host/phases/:number/reopen` is the confirmation page (it writes nothing), `POST` the same path does it. The number must be the latest revealed phase. A number that is the open phase gets the banner "That phase isn't revealed, so there is nothing to reopen." on the host page (303); one that is revealed but not the latest gets "Only the latest revealed phase can be reopened." (303); a later, unknown or malformed number (for example `3` when the game has two phases, `01`, `1.5`, `abc`) is the stranger response, as for the reveal. While the open phase is itself a reopened phase (it has a `reopenings` row and has not been revealed since), nothing can be reopened: the page says "Reveal Spring 1901 · Movement again before reopening an earlier phase." (303). Without this the host could walk back through every phase, which decision #33 rules out, and the removed phase could carry a record of its own. Only the host cookie reaches the routes: a seat, a stranger and the host of another game get the stranger response and nothing is written. No seat page, order screen or picker has a control for it. The confirmation is the `.confirm` page in its danger variant (spec 022). The host page offers the entry in its Host section for the latest revealed phase, including when the game is over (D9), unless the open phase is itself reopened. When a request matches both banners (a revealed phase that is not the latest, while the open phase is reopened), the chain refusal is the one shown.

**D4. The warning gives the count, and only there.** The confirmation page says what will be discarded, from the phase that will be removed: the total number of saved orders in it, and how many step-ins, reissues and board changes it holds ("It holds 3 saved orders, 1 step-in and 2 board changes."; "Nothing has been saved in it, so nothing is lost."; for a game that is over, no such sentence, D9). It never lists an order, a province, a seat or who has submitted. Decision #33 asks for this count; it is the one new fact about a secret phase that the app gives the host, and it is given on two pages only, this one and the draw's confirmation (spec 050 D5), which says the same sentence over the same total to the host: not in the banner after the reopening, not in the history, not over the cable, not in a log. It is a total over all seats, so one read does not say who ordered; a host who reloads the page while players tap could still infer activity, which is the cost of the decision and is listed in Known limits. The count is read when the page is drawn: orders saved before the host confirms are discarded without having been counted. The secrecy proofs name it (Story 3).

**D5. The record: a `reopenings` table.** One row for each reopening of a phase, append-only like `step_ins` and `reissues` (the model refuses update and delete):

| Column | Holds |
|---|---|
| `phase_id` | the phase reopened (foreign key, indexed) |
| `results` | the results it replaced, in the gem's hash form (`RulesObjectType.adjudication`) |
| `position` | the starting position of the phase when it was reopened, in the hash form, so the replaced results can be drawn later (the host may edit the board of a reopened phase, D8, and a revealed phase's position then differs) |
| `revealed_at` | when those results were revealed |
| `discarded` | the snapshot of D2, JSON: the removed phase's number and title (null when the game was over) and the lists of its step-ins, reissues and position edits |
| `created_at` | when the host reopened it |

*Why a new table.* A phase can be reopened more than once and each reopening must keep the results it replaced and the reveal time they had, which a column on `phases` cannot (a second reopening would overwrite the first). It follows the shape of the other append-only records (spec 026 D1, D10) and needs no new dependency. Who is the host, as in those specs, so there is no actor column. The table holds no order text, no token and no count of orders. Spec 046 said "no new table" about itself; this feature needs the one.

**D6. Every phone is told.** Three ways, none carrying an order or a count.
- *A notice on the page.* While the open phase has been reopened (it has a `reopenings` row and no reveal since), the seat page, the order screen (also while stepped in) and the host page show one `warning` banner built from `shared/banner`: "The host reopened Spring 1901 · Movement at 8:47 PM UTC. Your orders for it are still saved, and you can change them until the host reveals it again." (the host page says "Orders are still saved" in place of "Your orders for it are still saved"). It is drawn for every seat, including one that has nothing to order, with the time of the latest reopening in the table's time (spec 026 D6). It ends when the phase is revealed.
- *A refresh.* After the transaction commits, the reopening sends the same content-free results refresh a reveal sends (spec 025 D1) and the same status message (spec 024 D3), so a phone on the seat page or the host page reloads and shows the notice, and a phone on an order screen or a picker of the removed phase reloads into D7's answer. Nothing else is sent. A failed cable call never fails a reopening that is stored (spec 025 D3).
- *The host's own banner.* The host is sent to the host page with an `info` banner naming the phase now open and, when one was removed, the phase removed: "Spring 1901 · Movement is open again. Fall 1901 · Movement was removed."

**D7. A phone on a page the reopening takes away.**
- *The results page of the reopened phase.* The results pages do not subscribe (spec 025 D2), so a phone left there keeps the page until it reloads. A reload of that page now meets an open phase: for a seat or the host it goes to their own page (303: the seat page, or the host page) when the phase has been reopened, and it stays the stranger response for everyone else and for an open phase that was never reopened.
- *The order screen or picker of the removed phase.* A phone's own order screen or picker (not a stepped-in one, which no longer exists) for a number above the game's latest phase is, for a seat that holds the seat, a 303 to its seat page, where the notice is. It is still the stranger response for anyone who holds no seat. This amends spec 022's rule that a later number is the stranger response, for a seat's own screen only; a PUT for such a number stays the stranger response and saves nothing.
- *A phone that slept through the reopening.* Its page was drawn for the removed phase's number and subscribes to the results stream under it. `ResultsChannel` treats a validly signed name whose number is above the game's latest phase as a page that is behind: it streams and sends the one refresh, as it does for a phase revealed since. A phone that also slept through the next reveal, which recreates that number, cannot be told apart from a current one (Known limits).
- *A write already past its access check* ends as D10 says.
- *A phone on the "Game over" page* is not on a live stream (spec 046 D11) and is redrawn at its next tap or reload.

**D8. Correcting.** Nothing about entering orders changes. The reopened phase is the open phase, so the seats' screens, the host's step-in (recorded, noticed, spec 026) and the host's position editor (spec 027) all work on it as on any open phase. A seat that edits an order is no longer submitted, as always. A step-in made before the reveal does not come back with the reopening: a step-in is active only if it was made at or after the phase's latest reopening (the equal instant counts as after, so a frozen clock cannot hide a new step-in) (spec 026 D2 is amended), so the host confirms again for the reopened phase, which is a new record and a new notice. The notices that were true stay true: a seat still reads "The host entered your orders at …" for a step-in made in this phase before the reveal, and a board change made earlier still shows its notice. Because N's orders are open again they are secret again from everyone but their seat (and a recorded step-in): reopening gives nobody a look at an order that was not already public, and takes the results of N off every page until it is revealed again. A fix to the board alone stays with the position editor, and the confirmation page says so: when only a unit or a center is in the wrong place, "Edit the board" on the open phase needs no reopening.

**D9. A phase that ended the game can be reopened.** It is the latest revealed phase and there is nothing after it to remove. The game stops being over (over is "no open phase", spec 046 D11): the seat page, the host page and the home page show the reopened phase, the "Game over" line and the winner are gone, and the results of that phase are off the pages like any reopened phase. The confirmation page says so in words ("This phase ended the game. Reopening it takes back the winner: the game goes on from here until a reveal ends it again."; for a game the host ended by a draw (spec 050 D8): "The table agreed a draw after this phase. Reopening it withdraws the draw: the game goes on from here until a reveal ends it again, or the host declares a draw again.") and has no count sentence, since there is no next phase; the record's `discarded` names no phase. If the corrected results still name a winner, the reveal ends the game again exactly as spec 046 D11 says, with the results marked as changed; if not, the next phase opens. This is the one page of an over game that offers a write: the host page of an over game offers the reopen entry as its only control that writes game state (joining and the seat list stay as they are), and the two reopen routes answer in an over game where every other order, reveal, step-in and edit route is refused (spec 046 AC-7.5).

**D10. Writers that hold a removed phase.** (A draw takes the same lock and removes the open phase, so a writer that meets a phase the draw removed ends the same way, spec 050 D5.) The reopening runs in the transaction every writer of a phase uses (the lock the reveal and a save take on their own phase, and the lock a reissue and a position edit take on the open phase), so each writer either finished first (its saved orders are then discarded, and were counted if the host had already read the count) or finds the phase gone. One that finds the phase gone ends as a request for a revealed phase does, with nothing stored and no error page, and with the sentence "That phase was taken back." wherever a sentence is shown: a save or submit gets the existing 409 page, the host's reveal and a position edit get the host page with the banner, and a step-in confirmation gets its existing redirect with the banner. This covers `Seat#save_orders!`, `Phase#reveal!`, the step-in confirmation (which takes no lock today and must check the phase inside a transaction), `Game#reissue_seat!` and `Game#edit_position!` (which already re-read the open phase under the lock, and find N). A reopening that races the reveal of the phase after N is decided by the lock: either the reveal came first (then N is no longer the latest revealed phase and the reopening is refused with D3's banner) or the reopening did (then the reveal finds its phase gone). Inside that transaction the reopening's own checks (the phase to reopen, the chain, and the latest revealed phase) are read uncached, after the locked read of the open phase: the controller asked the same questions earlier in the request, and the query cache would answer them again from before the lock, so a reveal that committed in between could pass the latest-phase check (#168). The snapshot of the removed phase's records is read the same way.

**D11. The changed-marker.** `.changed-marker` is a small label in the body face on the `ice-pale` ground (no new colour: `text` on `ice-pale` is already a documented pair), a single class drawn by one partial that is its only writer. It is drawn where results show today, which is every view of a revealed phase's results (the seat page's section, the host page's reading section, both results pages), through the one results section, when the phase has been reopened at least once:
- *the section marker*, above the groups: "The host reopened this phase at 8:47 PM UTC and revealed it again at 8:52 PM UTC. 2 results changed. 1 order was taken out." ("1 result changed."; the second sentence only when an order was taken out; "Nothing changed." when neither);
- *a row marker*, the word "Changed" in a row's tags, for each row whose outcome differs from the results the reopening replaced.

A row is unchanged when the replaced results hold an equal outcome (the same order, result, dislodged flag and submitted flag; equal rows are matched one to one, so two equal rows in the new results need two in the old). Every other row of the new results is changed. An order is taken out when the replaced results hold an outcome for a power and a province (the order's `at`) for which the new results hold none (a build withdrawn: an adjustment phase has no implied row for a build not ordered; a retreat given up is not this case, because the gem gives that unit an implied disband, so its row is a changed one). The comparison reads the hash forms of the two results only (spec 025 FR-1) and uses the latest reopening's replaced results, so a phase reopened twice shows what the second reopening changed. A phase that was never reopened shows no marker, and an open phase shows no results. The marker is words: it carries no glyph (the glyph set is fixed at fourteen, spec 082) and colour is never the signal.

**D12. The history.** (Since 1.1.0 the History is the game's history page, which the host page links to, spec 050 D3, D4; the reopening's row there has a link "Results it replaced" to the results the record kept, spec 050 D9, and the "replaced reveal is read from the record by #50" below is built.) The host page's History (spec 026 D11) gains one kind of row, a reopening: the phase's title, "reopened", the time, "it had been revealed at" a time, and, when a phase was removed, its title followed by what it held that is not secret: one line for each step-in (the power's badge, "stepped in", the time), reissue ("seat reissued") and board change (its words, as the list shows them), so the step-ins and reissues the host made before taking the phase back stay in the history the architecture says keeps them. It shows no order and no count. The sentence "No phase has been revealed yet." shows only when the list has neither a reveal row nor a reopening row. A reveal row still stands for a phase's latest reveal and links to its results page; the replaced reveal is read from the record by #50. At one instant a reopening sorts after the reveal it undoes (kind order, spec 026 D11).

**D13. Files touched (the plan lists each with its reason).**
- New: a migration, `Reopening` (model) and the partials and controller below; `Game#reopen_latest!` (one transaction) and a reader for the open phase's latest reopening; `ReopeningsController` (confirmation and reopen); `step_in.rb` (`active?` also needs the step-in to be newer than the phase's latest reopening); `results_channel.rb` (D7); `order_screen.rb` (D7); the partials `reopenings/show` (the confirmation), `reopenings/_notice` and `results/_changed_marker`; the two routes.
- Changed: `game.rb` (the history entry, the broadcast), `phase.rb` (the association, the count of a phase's saved orders for the warning and the removal of them: the only new places that name `SavedOrder`, so spec 022 FR-9 and AC-7.8 and `spec/models/saved_order_boundary_spec.rb` are amended), `phase_results.rb` (the changed rows and the section sentence), `seat.rb` and the writers of D10, `results/_section`, `results/_row`, `results_controller.rb` and `host_results_controller.rb` (D7), `games/show`, `hosts/show` (the entry, the notice, the over-game exception), `seat_orders/show` (the notice), `step_ins/_history`, `components.css` (`.changed-marker`), the styleguide view and helper, `docs/design-system.md`, `spec/support/secrecy_routes.rb`, the scan specs, the specs this feature amends (022, 024, 025, 026, 027, 046) with `spec/docs/spec_amendments_spec.rb`, and `web/CHANGELOG.md` (its own lines under Unreleased).
- Never `adjudicator/`.

## User Stories and Acceptance Criteria

### Story 1: The host reopens the latest revealed phase

**As a** host **I want** to take back the last reveal **So that** the table can correct what went wrong.

- [ ] **AC-1.1** *(the first test, a request spec)* Given phase 1 revealed with England's move saved, phase 2 open with orders saved by two seats and one of them submitted When the host POSTs the reopening of phase 1 Then phase 1 is the game's open phase with no results and no revealed time, phase 2 does not exist and none of its orders or submissions do, phase 1's saved orders and submissions are exactly as before, and one `reopenings` row for phase 1 exists holding the replaced results (equal, in hash form, to what phase 1 had).
- [ ] **AC-1.2** Given phases 1 and 2 revealed and 3 open When the host reopens phase 2 Then phase 3 is removed and phase 2 is open; and When the host tries phase 1 Then the banner "Only the latest revealed phase can be reopened." answers (303 to the host page) and nothing changes.
- [ ] **AC-1.3** Given the open phase's number, a later number, an unknown one and one that is not a plain number (`01`, `1.5`, `abc`) When the host asks for the confirmation or the reopening Then the open number gets the banner "That phase isn't revealed, so there is nothing to reopen." (303) and writes nothing, and the others are the stranger response.
- [ ] **AC-1.3a** Given phase 2 is open and has been reopened (phase 1 is the latest revealed phase) When the host asks to reopen phase 1 Then the page says "Reveal Spring 1901 · Movement again before reopening an earlier phase." (303) and nothing changes, and the host page offers no reopen entry; and given phase 2 revealed again Then phase 2 can be reopened and phase 1 cannot (AC-1.2).
- [ ] **AC-1.4** Given a game with no revealed phase When the host opens the host page Then it has no reopen entry; and the routes for phase 1 answer as AC-1.3's open number.
- [ ] **AC-1.5** Given a reopened phase 1 in which a seat then changes an order When the host reveals phase 1 Then the new results are stored, they differ from the replaced ones where the order changed, phase 2 is open again with the position the gem names for the new results, and no other row of phase 2 exists from before.
- [ ] **AC-1.6** Given a reopening already made When the host POSTs it again (a second tap) Then the banner of AC-1.3 answers, no second row is written and nothing else changes.
- [ ] **AC-1.7** Given a retreat phase, an adjustment phase and a movement phase, each revealed with real results When each is reopened, corrected (a retreat to another province, a build changed, a move changed) and revealed again Then the new results show the correction and the phase that follows is the one the gem names for them.
- [ ] **AC-1.8** Given a failure partway through the reopening (the write of the record is made to raise) When the host confirms Then nothing is changed: phase N is still revealed with its results, phase N + 1 and everything in it exists, and the failure is not swallowed: the request fails as any unexpected error does, and nothing is stored.
- [ ] **AC-1.9** Given a reopening and the reveal of the phase after N, run one after the other in either order Then exactly one of them takes effect and the other is refused as D10 says; the game always has exactly one open phase.

### Story 2: The warning says what is lost, and what is kept is recorded

**As a** host **I want** to know what reopening discards **So that** I only do it when it is worth it.

- [ ] **AC-2.1** Given phase 2 holding 3 saved orders, 1 step-in and 2 position edits When the host opens the confirmation for phase 1 Then the `.confirm` page (danger variant) names phase 1, says the results come off every phone and everyone is told, says phase 2 will be removed and that "It holds 3 saved orders, 1 step-in and 2 board changes.", and offers "Reopen Spring 1901 · Movement" and "Back"; it writes nothing and sets no cookie.
- [ ] **AC-2.2** Given phase 2 holding nothing When the confirmation is drawn Then it says "Nothing has been saved in it, so nothing is lost."; and a count of one reads "1 saved order", "1 reissue", "1 board change".
- [ ] **AC-2.3** Given the confirmation page Then it shows no order, no province, no seat, no power and no submitted state, and the count is the total over all seats.
- [ ] **AC-2.4** Given the reopening of AC-2.1 Then `discarded` holds the removed phase's number and title, the step-in with its power and time, and the two position edits with their detail and time; it holds no order text, no province of an order, no count of orders and no token; and the step-in, reissue and position-edit rows of phase 2 are gone from their tables, so `Game#host_history` no longer lists them.
- [ ] **AC-2.5** Given a seat reissued in phase 2 When phase 1 is reopened Then the seat's new token still opens its seat and the old token still does not (the reissue is recorded, not undone).
- [ ] **AC-2.5a** Given the reopening's `position` Then it equals the starting position phase 1 had when it was reopened, including any board edit made in the phase before it was reopened, and is not changed by a later edit of the reopened phase.
- [ ] **AC-2.6** Given a step-in cookie that names a row removed with phase 2 When the host asks for a stepped-in page Then the cookie is ignored (the stranger response), as any cookie that names a missing row (spec 026 AC-5.3).
- [ ] **AC-2.7** Given the confirmation Then it says that "Edit the board" on the open phase is for fixing the board alone, and the reopen entry's text names the phase (no icon, no colour alone).

### Story 3: Only the host, and everyone is told

**As a** table **I want** the host alone to reopen, and every phone to know **So that** no one is surprised.

- [ ] **AC-3.1** Given a seat's phone, a stranger, a junk cookie and the host of another game When any of them opens or posts the reopen routes Then each gets the stranger response and nothing is written; and no seat page, order screen or picker contains a link to them.
- [ ] **AC-3.2** Given forgery protection on When the reopening is posted without a form token Then it is refused and nothing changes.
- [ ] **AC-3.3** Given the open phase has been reopened When any seat (including one with nothing to order) opens its seat page or its order screen, and the host opens the host page, Then each shows one `warning` banner with D6's sentence and the time of the latest reopening in the table's time zone; a stranger's page never does; with two reopenings of the phase it shows the later time; and after the phase is revealed again no page shows it.
- [ ] **AC-3.4** Given a seat on its seat page, a seat on its order screen for the removed phase and a seat on a picker step of it, and the host's own seat page When the host reopens in a third session Then within 5 seconds each is on its own seat page showing the notice, without a tap (the order screen and the picker via D7's redirect), and the page shows the reopened phase's header and no order count of the removed phase; the host's own session lands on the host page with the banner of D6 naming the phase now open and the phase removed.
- [ ] **AC-3.5** Given the test cable adapter When a phase is reopened Then exactly one message is sent on the game's results stream (the one content-free refresh of spec 025 AC-4.2, byte for byte) and one on the status stream, nothing carries an order, a count, a phase number or a title, and a refused, repeated or failed reopening sends nothing; and given the adapter raises Then the reopening is stored, the response is the usual redirect and one warning naming only the exception class is logged.
- [ ] **AC-3.6** Given a seat or the host that requests the results page of a reopened phase (open again) Then the seat is sent to its seat page and the host to the host page (303); a stranger gets the stranger response; and a phase that was never reopened and is open is still the stranger response for everyone (spec 025 AC-1.8, amended).
- [ ] **AC-3.7** Given a phone's order screen or picker for the removed phase (a stale page) When it reloads Then a seat that holds the seat is sent (303) to its seat page and anyone else gets the stranger response; a PUT for that number is the stranger response, saves nothing and creates nothing; and a page drawn for the removed phase that subscribes after the reopening is sent the one refresh by `ResultsChannel` (and one drawn for a phase that exists and is open is sent nothing).
- [ ] **AC-3.8** Given a save, a submit, a reveal and a step-in confirmation that are past their access check when the reopening commits (the phase is removed under them, simulated by removing it before the write runs) Then each ends as D10 says, with no error page and nothing stored.
- [ ] **AC-3.9** *(secrecy, route table and sweep)* Given `spec/support/secrecy_routes.rb` (since spec 050 its comment on `:count` also names the draw's confirmation, the second page that gives the count) Then the confirmation route is classified `shows: :count` (a new value: a total number of the open phase's saved orders, to the host only, D4), the POST `shows: :none`, and the `MOUNT /cable` reason says the refresh is sent when a phase is revealed or reopened; the route table spec fails on a route that is not classified; and the invariance sweep (spec 022 AC-7.2) also runs in a world with a reopened phase, where every readable page answers every viewer but England identically whatever England has ordered, except the confirmation page, which is not swept as an equal page but has its own example: its only difference between two worlds with different numbers of saved orders is the count sentence, for the host, and every other viewer gets the stranger response in both.
- [ ] **AC-3.10** Given the app code Then `broadcast_results_refresh` is named only in `game.rb` (its definition, the reopening and, since spec 050, the draw, once each) and `phase.rb` (the reveal, once), the scan of spec 025 AC-4.6 and spec 024 AC-2.7 is updated and passes, and the constant `Reopening` and the table `reopenings` are named only by one list: its model, `Game`, `Phase`, `PhaseResults`, `StepIn` (the activity rule), `Draw` (the draw's withdrawn rule counts a phase's reopenings), `ReopeningsController`, the results controllers of D7, the partials and helper that read it, and the migration and schema (a scan spec); `SavedOrder` is named only where spec 022 AC-7.8 allowed it plus the two `Phase` methods of D13.

### Story 4: Seats, the host and the editor correct the reopened phase

**As a** player or host **I want** my usual screens to work **So that** I correct the phase the way I entered it.

- [ ] **AC-4.1** Given a reopened phase When a seat opens its order screen Then its orders are as they were saved, they can be changed and submitted as in any open phase, a changed order withdraws its submission, and a seat that had submitted and changed nothing still reads Submitted.
- [ ] **AC-4.2** Given a reopened phase When the host steps into a seat and saves an order Then it is a recorded step-in of the open phase (spec 026) and the seat's owner sees the step-in notice and the reopening notice together.
- [ ] **AC-4.2a** Given the host stepped into France in phase 1 less than 30 minutes before the reveal, and the host's step-in cookie still set When phase 1 is reopened Then France's stepped-in pages are the stranger response and no bar is drawn, the host must confirm a new step-in, and France's seat still shows the notice "The host entered your orders at …" for the earlier step-in as well as the reopening notice.
- [ ] **AC-4.3** Given a reopened phase When the host edits the board Then the position editor works on it as on any open phase (spec 027), clears orders when units move, and is refused for the phase that is no longer open.
- [ ] **AC-4.4** Given a reopened phase Then no page of any viewer but a seat (or the host inside a recorded step-in) shows an order of it, and the results of the phase are on no page until it is revealed again; the sweep of AC-3.9 proves it.
- [ ] **AC-4.5** Given a reopened phase and the status list on every page that draws it Then each seat reads as it did, from its submission and the position (Submitted, Not submitted, Nothing to do).

### Story 5: The reopening is recorded

**As a** table **I want** the history to keep what was replaced **So that** it can say what changed and when.

- [ ] **AC-5.1** Given a reopening Then exactly one `reopenings` row exists for it, holding the phase, the replaced results, the position they were adjudicated from (AC-2.5a), the time they were revealed, the snapshot of D2 and the time of the reopening; updating or destroying it raises (append-only); a refused, repeated or failed reopening writes none.
- [ ] **AC-5.2** Given the same phase reopened a second time after being revealed again Then there are two rows, the second holding the results the second reveal made and its reveal time, and the first unchanged.
- [ ] **AC-5.3** Given a reopening When the host opens the host page (since spec 050, the game's history page, which the host page links to) Then its History has one reopening row with the phase's title, "reopened", a time in `<time datetime>`, "it had been revealed at" a time, and, when a phase was removed, its title with one line for each step-in, reissue and board change it held (power and time, or the board change's words); it has no order, no count and no result, and "No phase has been revealed yet." is not shown when it is the only row; the reveal row for the phase is absent while the phase is open and stands for the latest reveal once it is revealed again.
- [ ] **AC-5.4** Given a reopening, a reveal and a step-in at one frozen instant Then `Game#host_history` lists the reveal before the reopening of the same phase (kind order), and a later phase's rows never sort before an earlier phase's reopening.
- [ ] **AC-5.5** Given the record Then it holds no column that could hold an order or a count of orders, and the scan of AC-3.10 passes.

### Story 6: Results revealed again are marked

**As a** player **I want** to see what the correction changed **So that** I move the right pieces.

- [ ] **AC-6.1** Given a phase reopened, corrected so that one result changes, and revealed again When a seat opens its seat page and its results page, and the host opens the host page and the host results page Then each shows the section marker with D11's sentence ("… 1 result changed."), exactly one row carries the "Changed" marker, and the unchanged rows carry none.
- [ ] **AC-6.1a** Given an adjustment phase whose seat had a build saved, reopened, the build withdrawn and revealed again Then the section marker says "1 order was taken out." and not "Nothing changed."; and given a retreat given up Then its row is marked "Changed" and no order is reported taken out; and given two equal outcomes in the new results and one in the old Then exactly one is marked changed.
- [ ] **AC-6.2** Given a phase reopened and revealed again with every outcome the same Then the section marker says "Nothing changed." and no row is marked.
- [ ] **AC-6.3** Given a phase that was never reopened, and a phase that is open again Then no results view carries a marker, and a phase revealed again and reopened once more is compared with the results the second reopening replaced.
- [ ] **AC-6.4** Given rows of a retreat phase and an adjustment phase (a retreat, a disband, a build) Then a changed one carries the marker and an equal one does not, found by the same comparison.
- [ ] **AC-6.5** Given the code Then the comparison reads only the two results' hash forms (no gem class, no saved order), `results/_changed_marker` is the only writer of `changed-marker`, and the replaced results are shown nowhere but the replaced results page of spec 050 D9.
- [ ] **AC-6.6** Given the marker Then its text is words (no colour alone, no glyph), its colour pair is on the contrast spec's documented list, and the stylesheet total stays within spec 020's cap as it stands on `main` when this merges, with the sizes before and after in the plan.

### Story 7: A phase that ended the game

**As a** host **I want** to reopen the phase that ended the game **So that** a wrongly decided win can be corrected.

- [ ] **AC-7.1** Given an over game When the host opens the host page Then it shows "Game over" and the winner as before, and in its Host section the reopen entry, which links to the confirmation, as its only control that writes game state (joining and the seat list stay as they are); no reveal, step-in, edit or reissue control appears.
- [ ] **AC-7.2** Given an over game When the host opens the confirmation Then it says that the phase ended the game and reopening takes back the winner, and has no count sentence; the POST reopens the phase, removes nothing, writes a record whose snapshot names no phase, and the game is no longer over.
- [ ] **AC-7.3** Given the reopened game Then the seat page, the host page and the home page show the reopened phase's header with the notice, no "Game over" line and no winner, and the seat's order screen and the host's reveal page work.
- [ ] **AC-7.4** Given the reopened phase is corrected and revealed again When the corrected results still name a winner Then the game is over again with the winner and the results marked as changed; when they do not Then the next phase opens and the game goes on.
- [ ] **AC-7.5** Given an over game Then the two reopen routes answer for the latest phase as in a game that is not over, and every other route spec 046 AC-7.5 lists is as it was (an order, a picker, a save, the reveal, a step-in, the editor and a reissue are refused without a loop, a write changes nothing).
- [ ] **AC-7.6** Given a phone that was on the over game's page Then it is not redrawn by the reopening and shows the new page at its next tap or reload (D7), and the page it then loads has no loop.

### Story 8: The screens at a phone

- [ ] **AC-8.1** *(system spec)* Given a 360-pixel viewport When the host opens the confirmation, the host page with a link to the history page (spec 050 moved the History there) with a reopening in it, a seat page with the notice, and a results page with the section marker and a marked row Then none scrolls sideways, every link and button is at least 44 pixels high, and a long row wraps; the pull request shows screenshots published on the `pr-media` branch (none are committed).
- [ ] **AC-8.2** *(system spec)* Given the host reopens and reveals again with a seat watching Then the seat's phone, without a reload, goes from the results to the notice and back to the marked results (the flows the pull request shows).

### Story 9: The parts, the docs and the older specs

- [ ] **AC-9.1** Given `/styleguide` Then it shows `.changed-marker` as a section marker and as a row marker, drawn only through its partial, and the confirmation's count sentence.
- [ ] **AC-9.2** Given `docs/design-system.md` Then its catalog row for `.changed-marker` says "built (#47)" and names the partial.
- [ ] **AC-9.3** Given the specs this feature changes (022, 024, 025, 026, 027, 046) Then each has a changelog row naming spec 047 and the criteria changed, and `spec/docs/spec_amendments_spec.rb` checks them. They are: 022's lifecycle sentences (a revealed phase can be reopened, D1); 024's status and broadcast scans (D6); 025's AC-1.8 (the results page of a reopened phase), D2/D3 and AC-4.6; 026's "never deleted" sentences (D2) and its history kinds (D12); 027 D4 (the same); 046 D11 and AC-7.5 (D9); and also 022 D6/AC about "later number is the stranger response" for a seat's own order screen (D7) and FR-9 / AC-7.8 (the two `Phase` methods), 024 D10 and FR-7 (the channel's catch-up of a phone whose phase is gone), 026 D2 (a step-in is active only if newer than the phase's latest reopening) and the "never deleted" comments in `step_in.rb`, `reissue.rb` and `position_edit.rb`.
- [ ] **AC-9.4** Given `web/CHANGELOG.md` Then it has the feature's entry under Unreleased, in its own lines.

## Functional Requirements

### FR-1: One transaction

The reopening is one transaction under the phase lock (D1, D10): the removal of the next phase and its records, the cleared results, the record. Either all of it is stored or none. The broadcasts follow the commit.

### FR-2: The gem decides every rule

Nothing about adjudication, the next phase or the winner changes: the reveal that follows a reopening is the ordinary one, and the winner is read as spec 046 D11 reads it. The comparison of D11 is a comparison of stored hash forms, not a rule of the game.

### FR-3: Secrecy

No order of an open phase reaches anyone but its seat, or the host inside a recorded step-in (spec 022 FR-9). The one new fact is D4's count. The record, the history, the banner, the refresh and the status message carry no order and no count of orders. The confirmation page's total is read only by the host, only when the page is drawn, and is stored nowhere.

### FR-4: Words

Every sentence is the app's own. The page cites no rule text.

### FR-5: Phone layout

New pages meet the base stylesheet's rules (44-pixel targets, no sideways scroll, the sticky action area where there is one), at 320 and 390 pixels.

## Non-Functional Requirements

### Performance

One transaction over one game's rows, no query for each row beyond a delete of a handful of records. The comparison of D11 is linear in the rows of one phase.

### Security

Two new routes, both behind the host check. The POST needs the form token. The confirmation holds the count of D4 and nothing else secret. The record holds no token and no order.

### Reliability

A game with no reopening reads as it did. A phase revealed before this feature, with no `reopenings` row, shows no marker. A migration adds one table and changes no existing row.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A seat, stranger, junk cookie or another game's host asks for the routes | The stranger response, nothing written (AC-3.1) |
| The number is the open phase, an earlier revealed one, a later, unknown or malformed one | Banner "That phase isn't revealed…" (303), banner "Only the latest revealed phase…" (303), or the stranger response (AC-1.2, AC-1.3) |
| The open phase is itself reopened and the host asks to reopen the one before | The banner "Reveal … again before reopening an earlier phase." (303) (AC-1.3a) |
| The host taps twice | One reopening; the second is the banner of AC-1.3 |
| The write fails partway | Nothing changed; the request fails (AC-1.8) |
| A save, submit, reveal or step-in meets the removed phase | The 409 page, "That phase was taken back." banner, the existing redirect; nothing stored (D10) |
| A phone on the removed phase's order screen or picker reloads | A seat goes to its seat page, anyone else meets the stranger page (D7, AC-3.7) |
| A phone on the results page of the reopened phase reloads | A seat or host goes to its page; others are strangers (AC-3.6) |
| The cable fails | The reopening stands, one warning with the class (AC-3.5) |
| Reopening the phase that ended the game | Allowed; the game is no longer over (Story 7) |
| The game has no revealed phase | No entry; the routes answer as for an open phase (AC-1.4) |

## Known limits

- A phone on the "Game over" page, or on the results page of the reopened phase, is redrawn at its next tap or reload, not live (D7). The host announces a reopening aloud as well.
- A phone that slept through both the reopening and the next reveal, which recreates the removed number, cannot be told apart from a current one and keeps its old page until a tap or reload (D7).
- The count of D4 can be read again and again, on the reopening's confirmation and on the draw's (the two pages); a host who reloads it while players tap could infer how many orders have been saved, though not whose. It is the cost of decision #33's warning.
- A stale order screen that saves after the removed phase's number has been created again by the next reveal is checked against the new phase's position like any save; a legal order is saved in the new phase, as a seat's own.
- The replaced results and the removed phase's records are shown only as the marker, the history row and, since spec 050, the replaced results page; the records of a phase a draw removed are kept in the draw's record.
- A reissue made in the removed phase is not undone (D2).

## Open Questions

- None.

## Out of Scope (Future Considerations)

- The game history screen with the replaced results, final standings and ending a game (#50); absent players and civil disorder (#48); board drift (#49); accounts (#42 to #44).
- Reopening more than the latest phase, or undoing a reopening.
- A live redraw of the "Game over" page.

## Traceability

| Decision #33 point | Where |
|---|---|
| The host can reopen the most recently revealed phase; the next phase is removed, with a count warning | D1, D2, D4, Story 1, Story 2 |
| The phase's orders are editable again by their seats, and by host step-in | D8, Story 4 |
| Only the latest revealed phase | D3, AC-1.2, AC-1.3, AC-1.3a |
| Host only, behind a confirmation, announced on every phone as step-ins are; a seat cannot reopen | D3, D6, Story 3 |
| The reopening is recorded with the replaced results; results revealed again carry the changed-marker | D5, D11, D12, Story 5, Story 6 |
| Board-only fixes stay with the position editor on the open phase | D8, AC-2.7, AC-4.3 |
| The game-over phase (the brief) | D9, Story 7 |
