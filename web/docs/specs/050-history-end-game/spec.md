# Feature 050: The game history, and ending a game

**Status:** Draft
**Version:** 0.1.0
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #50
**Branch:** `web/50-history-end-game`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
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
- Another feature can add its own kind of event to the history by one line (board drift, #49).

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

P1 to P4 were answered by the maintainer on 1 December 2026, each as recommended, and are decided. P5 is still pending and is written into D9 at the recommended answer; its answer changes only D9, Story 6 and the replaced-results route.

- **P1. Who sees the history. Decided.** Recommended: every seat and the host see every phase after its reveal. The event rows (step-ins, reissues, board edits, reopenings, the draw) are visible to all, as who, what and when, never an order, and an event appears only once its phase is revealed. Alternatives: only the host sees the event rows; or only the host sees the history. (D1, D4)
- **P2. How a draw is agreed. Decided.** Recommended: the host declares it on the host page after the table agrees in person. Alternative: every surviving seat confirms on its phone. (D5)
- **P3. Who ends a game, and whether it is reversible. Decided.** Recommended: only the host ends a game by draw; a solo victory ends it by itself at the reveal. A draw is withdrawn only by reopening the latest revealed phase (spec 047), which also takes a solo victory back. Declaring a draw removes the phase that is open, with its saved orders, after a warning that gives the same count spec 047 D4 gives. Alternative: a draw is final. (D5, D6, D8)
- **P4. The supply-center table. Decided.** Recommended: `.sc-table` shows the final standings only, on the game-over page of every seat and the host (and on the history page). Alternative: also a count after every year. (D7)
- **P5. The replaced results. Pending.** Recommended: the history links each reopening to the results it replaced, visible to everyone who can see the history (they were revealed once). Alternative: leave them stored and unseen, as spec 047 does. (D9)

## Decisions

**D1. One history page, for the seats and the host.** `GET /games/:public_id/history` is the one page. It answers a seat (cookie or the host's own seat) and the host; anyone else gets the stranger response. A seat that is stepped into by the host is not a viewer of its own: the page is the cookie's, never a stepped-in one. It writes nothing and sets no cookie. It is `no-store`, as the results pages are. It lists the game's revealed phases as the timeline (D2), then what happened to them as the event log (D4), and, for a game that has ended, how it ended and the standings (D7). A game with no revealed phase shows "No phase has been revealed yet." and, for the host, its events of the open phase (D4).

**D2. The timeline.** `.timeline` is an ordered list of the game's revealed phases, newest first. Each item is one link row: the phase's title (the header form, "Spring 1901 · Movement"), "revealed" and the time of its latest reveal, and it goes to that phase's results page: the seat's own results page for a seat, the host's results page for the host (spec 025 D4, D8). Those pages show the orders and outcomes, including a marker on a phase that was reopened and revealed again (spec 047 D11). A phase that is open, or open again after a reopening, is not in the timeline. The latest revealed phase's results page keeps what it shows today. Under its row each phase lists its events (D4). Every results page gains a link back to the history.

**D3. The links in.** The seat page and the host page each carry a link "Game history" once a phase has been revealed, and the over game's "Game over" line carries it too. The host page's History section (spec 026 D6, D11) is removed: its list moves to the history page, which is the host's view of the same data (D4). The seat page's "Earlier results" list stays.

**D4. The events.** `.event-log` is the list under each phase's row, oldest first, of what was done to that phase: a step-in ("<power> stepped in", spec 026), a seat reissue ("<power> seat reissued"), a board change ("board changed: …", spec 027's words) and a reopening ("reopened", with when the results it replaced were revealed, spec 047). One row has a power badge or none, the words, and the time. It holds no order, no count and no token. An event belongs to the phase it was made in and is shown under that phase once that phase is revealed. The rest follow from that:
- *The open phase's events* are not on a seat's history. The host's history lists them in one block above the timeline, headed with the open phase's title, because the host page showed them before and they carry no order. A reopened phase, which is open, shows no row of its own until it is revealed again, and its reopening row then appears under it.
- *Reopenings.* A reopening row sits under the phase it reopened. What the removed phase held (its step-ins, reissues and board changes, kept in the record by spec 047 D2) is listed under that row **for the host only**, because the removed phase was never revealed. A seat sees "<title> was removed" and nothing more.
- *The draw* (D5) is the newest thing in a game, so it is the first row of the history, above the timeline, and not under a phase.
- *The merge point.* The page reads one list from `Game`, in the order spec 026 D11 gives, and every kind of event that joins it must answer: `kind` (a symbol with a place in the kind order), `created_at`, `phase`, `id` and `host_only?` (false unless the kind says so). A new kind is one entry in the kind order and one branch of the event-log row partial. Board drift (#49) records a flag in this shape: `kind` `:board_flag`, the power's id, an optional note of one line, and a `host_only?` that #49's spec decides.

**D5. Ending a game by a draw.** The host declares it; the table has agreed in person (P2). `GET /games/:public_id/host/draw` is a confirmation page (the `.confirm` page, danger variant, spec 022): it says the game ends, that the results of every phase stay, that no phase can be ordered after it, that everyone is told, and what the open phase holds that is lost. It writes nothing. `POST` the same path declares it. In one transaction, under the lock every writer of a phase takes: the open phase is removed with everything in it, its append-only records snapshotted into the draw's record first as spec 047 D2 does for a reopening, and one `draws` row is written for the last revealed phase. The game then has no open phase, so it is over (spec 046 D11), with no winner. After the commit every phone is sent the content-free results refresh a reveal sends (spec 025 D1). The confirmation's count sentence is spec 047 D4's, the same total over all seats, and is given on that page only. A draw is refused with a banner on the host page (303) when:
- the game is already over: "The game is already over.";
- no phase has been revealed: "Reveal a phase before declaring a draw.";
- the open phase is itself a reopened phase: "Reveal Spring 1901 · Movement again before declaring a draw." (the reopening's own record must keep its phase, spec 047 D3).

A seat, a stranger and the host of another game get the stranger response and nothing is written. No seat page, order screen or picker has a control for it.

**D6. The draw's record: a `draws` table.** One row per draw, append-only like the other records (update and destroy raise): the last revealed phase it follows (foreign key), the snapshot of what the removed phase held (the shape of spec 047 D5's `discarded`, naming the removed phase and listing its step-ins, reissues and board changes), and the time it was declared. It holds no order, no count of orders and no token. A game that has ever been reopened out of a draw may be declared a draw again later, so there can be more than one row, and the game's draw is the latest one that has not been withdrawn (D8).

**D7. How a game ended, and the final standings.** A game that has ended says how:
- *Solo victory*: "Game over: <Power> won with <n> supply centers." (spec 046 D11, unchanged).
- *Draw*: "Game over: the table agreed a draw." with the time declared on the history page.
- *Neither* (a game ended by an older build with no winner): "The game is over." (unchanged).

The text comes from one helper for every page that shows "Game over" (the seat page, the host page, the last results page, the history). `.sc-table`, the final standings (P4), is shown on the game-over page of every seat and the host, and on the history page of a game that has ended: one row for each of the seven powers, in the gem's order, with the power's badge, its supply centers and its units, read from the position the gem's next-phase step gives for the last revealed phase (the same read spec 046 D11 makes for the winner, so a center captured in the last fall is counted); a power with no center and no unit reads "Out". The table is ordered by centers, then the gem's order. It is drawn by one partial in three places: the seat page and the host page of a game that has ended (the game-over page of every seat and the host, below the "Game over" line) and the history page. It is the only standings: an open game has none, and no other page has one.

**D8. Reopening and a draw.** Spec 047 lets the host reopen the latest revealed phase of a game that has ended. For a drawn game it does so too: the confirmation says "The table agreed a draw after this phase. Reopening it withdraws the draw: the game goes on from here until a reveal ends it again, or the host declares a draw again." (and spec 047 D9's winner sentence stays for a solo victory), and the reopening writes its record as for any phase. The draw is withdrawn by that reopening and by nothing else: the history keeps its row, marked "withdrawn when the host reopened <title>", and the draw is never back after the phase is revealed again, even at the same instant. What the draw removed stays only in its record (D6): the removed phase does not return. A reopened solo victory reads the same way in the history: the reopening row follows the phase's reveal.

**D9. The replaced results (P5).** A reopening's row in the event log has a link "Results it replaced" to `GET /games/:public_id/phases/:number/replaced/:reopening` where the reopening is the record's number among that phase's reopenings, 1 for the first. It shows the results the record kept (spec 047 D5), drawn by the same results section with the position they were adjudicated from, labelled with the time they were revealed and the time they were replaced, and carrying no changed marker. It answers a seat and the host, and the host's reading view is the host's (spec 025 D8's banners are not drawn). A number that is not a plain number, a phase or reopening that does not exist, or a request from anyone else is the stranger response. They are results that were public once, so nothing about an open phase is shown.

**D10. Who and when, in every case.** Every route here answers a seat or the host and nobody else. No page, row or link shows an order of a phase that is not revealed. A viewer who loses access (a seat reissued while on the page) gets the stranger response at the next request, as every other page does.

**D11. Files touched (the plan lists each with its reason).**
- New: a migration and `Draw` (model); `HistoriesController`, `DrawsController`, `ReplacedResultsController`; the views `histories/show`, `histories/_entry`, `draws/show`, `results/replaced`; a helper for the game-over words and the standings; the routes.
- Changed: `game.rb` (the history list for a viewer, the draw, the standings, the kind order), `phase_results.rb` (a reopening's record as the source of a set of results), `games/show`, `hosts/show`, `step_ins/_history` (removed), `reopenings/show` (the drawn-game sentence), `game_over_helper.rb`, `shared/_game_over`, `results/show`, `host_results/show`, `components.css`, the styleguide view and helper, `docs/design-system.md`, `spec/support/secrecy_routes.rb`, the scan specs, the specs this feature amends (025, 026, 027, 046, 047) with `spec/docs/spec_amendments_spec.rb`, and `web/CHANGELOG.md`.
- Never `adjudicator/`.

## User Stories and Acceptance Criteria

### Story 1: Browse the game's history

**As a** player or host **I want** to open a list of every past phase **So that** I can look back at any turn.

- [ ] **AC-1.1** *(the first test, a request spec)* Given a game with phases 1 and 2 revealed and 3 open When a seat opens `/games/:id/history` Then the timeline lists "Fall 1901 · Movement" then "Spring 1901 · Movement" (newest first), each with "revealed" and a time and a link to that phase's results page, and phase 3 is not in it.
- [ ] **AC-1.2** Given the host's cookie When the host opens the history Then each link goes to the host's results page, and for a seat to the seat's own.
- [ ] **AC-1.3** Given a game with no revealed phase When the history is opened Then it says "No phase has been revealed yet." and has no timeline.
- [ ] **AC-1.4** Given a stranger, a junk cookie, another game's host and a stepped-in request (a `:power` in the path is not a route of this page) When each asks for the history Then each gets the stranger response and nothing is written, no cookie is set, and the response is `no-store`.
- [ ] **AC-1.5** Given a phase reopened and open again Then it is not in the timeline until it is revealed again, and then it is, once.
- [ ] **AC-1.6** Given the seat page and the host page of a game with a revealed phase Then each has a link "Game history" to the history, none has it while no phase is revealed, and an over game's "Game over" line has it.
- [ ] **AC-1.7** Given the host page Then it has no History section of its own (the list moved to the history page), and no spec 026 or 027 information is lost: every kind of row the old list showed is on the history page for the host (Story 2).
- [ ] **AC-1.8** Given a results page, a replaced-results page and the history Then each of the first two links back to the history.

### Story 2: What happened to each phase

**As a** table **I want** the history to say what the host changed **So that** nobody argues about what was done.

- [ ] **AC-2.1** Given a step-in, a reissue and a board change made in phase 1, and phase 1 revealed When a seat opens the history Then under phase 1 the event log lists, oldest first, "<power> stepped in", "<power> seat reissued" and "board changed: …" each with a time, and no order, province of an order, count or token.
- [ ] **AC-2.2** Given those events made in the open phase 2 When a seat opens the history Then none of them is on the page; and When the host opens it Then they are, in one block headed with the open phase's title above the timeline, and they carry no order.
- [ ] **AC-2.3** Given events at one frozen instant Then the log lists them in spec 026 D11's kind order, and a later phase's rows never sort before an earlier phase's.
- [ ] **AC-2.4** Given phase 1 reopened and revealed again, with a phase 2 removed that held a step-in, a reissue and a board change When a seat opens the history Then under phase 1 a reopening row says "reopened" with the time and "it had been revealed at" a time, and "<title of phase 2> was removed" with nothing it held; and When the host opens it Then the host also reads one line for each of what phase 2 held (power and time, or the board change's words).
- [ ] **AC-2.5** Given a reopening of a game that had ended Then its row has no removed phase line.
- [ ] **AC-2.6** *(the merge point)* Given a test entry with the shape of D4 (`kind`, `created_at`, `phase`, `id`, `host_only?`) added to the list through the kind order Then it appears in the log in order, a `host_only?` entry never appears for a seat, and no other file needs to change.
- [ ] **AC-2.7** Given a phase revealed more than once Then its events are listed once, under the phase, and a reopening row for each reopening, oldest first.

### Story 3: Ending by a solo victory, and the standings

**As a** table **I want** the end of the game written down **So that** we know who won and where everyone finished.

- [ ] **AC-3.1** Given a game whose last reveal named a winner Then the history, the seat page, the host page and the last results page say "Game over: <Power> won with <n> supply centers." exactly as before (spec 046 AC-7.2), and the history, the seat page and the host page have the standings.
- [ ] **AC-3.2** Given a game that has ended Then the seat page, the host page and the history each show `.sc-table`: seven rows in descending centers and then the gem's order, each with the power's badge, its centers and its units, a power with neither shown as "Out", with centers counted as the winner's are (after the fall's change of ownership).
- [ ] **AC-3.3** Given a game that has not ended Then no page has the standings, and given one that was reopened out of its ending Then none does.
- [ ] **AC-3.4** Given a game that ended by a solo victory When the host reopens the last phase Then the history keeps the phase's reveal and shows the reopening, the standings are gone, and the game is not over (spec 047 D9).
- [ ] **AC-3.5** Given a game ended by an older build whose last results name no winner Then every page reads "The game is over." and the history, the seat page and the host page have the standings.

### Story 4: The host declares a draw

**As a** host **I want** to end the game when the table agrees a draw **So that** the app stops asking for orders.

- [ ] **AC-4.1** *(a request spec)* Given phase 1 revealed, phase 2 open with orders saved by two seats and a step-in When the host POSTs the draw Then the game is over (no open phase), phase 2 and its orders, submissions and step-in rows are gone, one `draws` row exists for phase 1 naming phase 2 and the step-in in its snapshot with no order, and the game's `victory` is nil.
- [ ] **AC-4.2** Given the same game When the host opens the confirmation Then the `.confirm` page (danger variant) says the game ends, every phone is told and the results stay, gives "It holds 2 saved orders, 1 step-in and 0 board changes." (spec 047 D4's words and counts), offers "Declare a draw" and "Back", and writes nothing and sets no cookie; and with nothing saved it says "Nothing has been saved in it, so nothing is lost."
- [ ] **AC-4.3** Given the confirmation Then it shows no order, province, seat or submitted state.
- [ ] **AC-4.4** Given an over game, a game with no revealed phase, and an open phase that is a reopened one When the host asks for the confirmation or the draw Then the banners of D5 answer (303 to the host page) and nothing changes.
- [ ] **AC-4.5** Given a seat, a stranger, a junk cookie and another game's host When any asks for the routes Then each gets the stranger response and nothing is written; and no seat page, order screen or picker has a link to them.
- [ ] **AC-4.6** Given forgery protection on When the draw is posted without a form token Then it is refused and nothing changes.
- [ ] **AC-4.7** Given a failure partway (the write of the record raises) Then nothing is changed and the failure is not swallowed.
- [ ] **AC-4.8** Given a draw and the reveal of the open phase run one after the other in either order Then exactly one takes effect and the other is refused as spec 047 D10 refuses a writer that meets a removed phase, with nothing stored and no error page.
- [ ] **AC-4.9** Given a drawn game Then the seat page, the host page, the last results page and the history say "Game over: the table agreed a draw.", offer no order, reveal, status, step-in, edit or reissue control, every route spec 046 AC-7.5 lists answers as for a game that has ended, and the host page offers the reopen entry as its only control that writes game state.
- [ ] **AC-4.10** Given a seat on its seat page, a seat on its order screen for the removed phase and the host's own seat page When the host declares the draw in a third session Then within 5 seconds each is on a page that says the game is over, without a tap.
- [ ] **AC-4.11** Given the test cable adapter When a draw is declared Then exactly one message is sent on the game's results stream (the content-free refresh, byte for byte), nothing carries an order, a count, a number or a title, a refused or failed draw sends nothing, and given the adapter raises Then the draw is stored and one warning naming only the exception class is logged.
- [ ] **AC-4.12** Given the history of a drawn game Then the draw is the first row of the page, above the standings and the timeline: "The table agreed a draw" and the time, and the removed phase is named for the host only.

### Story 5: A drawn game is reopened

- [ ] **AC-5.1** Given a drawn game When the host opens the reopening's confirmation Then it says "The table agreed a draw after this phase. Reopening it withdraws the draw: the game goes on from here until a reveal ends it again, or the host declares a draw again.", has no count sentence, and the winner sentence is not shown.
- [ ] **AC-5.2** Given the reopening is made Then the game is not over, the phase is open with its orders as saved, the removed phase does not return, the history row of the draw reads "withdrawn when the host reopened <title>", and the game's draw is nil.
- [ ] **AC-5.3** Given a reopened game revealed again Then the withdrawn draw does not return, even when the reveal's time equals the draw's; and the host can declare a second draw, giving a second `draws` row.
- [ ] **AC-5.4** Given a record Then it is append-only: update and destroy raise; a refused, repeated or failed draw writes none.

### Story 6: The results a reopening replaced (P5)

- [ ] **AC-6.1** Given phase 1 reopened, corrected and revealed again When a seat or the host follows "Results it replaced" from the reopening row Then the page shows the results the reopening kept (equal, in hash form, to what phase 1 had when it was reopened) with the position they were adjudicated from, the time they were revealed and the time they were replaced, no changed marker, and for the host the reading view without the dislodged-unit banners.
- [ ] **AC-6.2** Given a phase reopened twice Then the first reopening's link shows the first replaced results and the second's the second's.
- [ ] **AC-6.3** Given a number that is not plain (`01`, `1.5`, `abc`), a phase without that reopening, an unknown phase, a stranger and another game's host Then each is the stranger response.
- [ ] **AC-6.4** Given a phase that is open again after a reopening (not yet revealed again) Then the replaced results are on no page, because the reopening row is not shown until the phase is revealed again (D4), and the route for it is the stranger response for everyone.

### Story 7: Secrecy and the boundary

- [ ] **AC-7.1** *(secrecy, route table and sweep)* Given `spec/support/secrecy_routes.rb` Then the history route, the confirmation and the POST of the draw, and the replaced-results route are each classified (`shows: :none` for the history, the draw and the confirmation save for the count's `:count`, `:none` for the replaced route with `revealed: :all`); the route table spec fails on a route that is not; and the invariance sweep also runs in a world with events and a reopened phase and a draw, where every readable page answers every viewer but England identically whatever England has ordered in an open phase.
- [ ] **AC-7.2** Given an open phase with saved orders by every seat Then no page of this feature, for any viewer, contains an order, a province of an order, an order count (except the draw confirmation's, D5, to the host), a power's submitted state, or any text drawn from a saved order.
- [ ] **AC-7.3** Given the code Then `Draw` is named only by its model, `Game`, `Phase`'s teardown if needed, `DrawsController`, the history and results views and helpers that read it, the migration and schema (a scan spec), no view or helper names a gem class, and `broadcast_results_refresh` is named only in `game.rb` (its definition, the reopening and the draw) and `phase.rb` (the reveal); the scans of specs 024 AC-2.7 and 025 AC-4.6 are updated and pass.
- [ ] **AC-7.4** Given `PhaseResults` and the standings Then they read only hash forms (spec 025 FR-1) and `RulesEngine` is the only file that names the gem.

### Story 8: The screens at a phone

- [ ] **AC-8.1** *(system spec)* Given a 360-pixel viewport When a seat opens the history of a game with many phases and events, the host opens it with the removed-phase lines, the draw confirmation, and the history of a drawn game with the standings Then nothing scrolls sideways, every link and button is at least 44 pixels high, a long row wraps and the standings fit; the pull request shows screenshots and a short GIF on the `pr-media` branch (none are committed).
- [ ] **AC-8.2** *(system spec)* Given the host declares a draw with a seat watching Then the seat's phone, without a reload, goes from its page to the game-over page, and the flow is captured for the pull request.

### Story 9: The parts, the docs and the older specs

- [ ] **AC-9.1** Given `/styleguide` Then it shows `.timeline`, `.event-log` (with a nested host-only list) and `.sc-table`, each drawn only through the partial that owns it.
- [ ] **AC-9.2** Given `docs/design-system.md` Then its catalog rows for `.timeline`, `.event-log` and `.sc-table` say "built (#50)".
- [ ] **AC-9.3** Given the specs this feature changes (025, 026, 027, 046, 047) Then each has a changelog row naming spec 050 and the criteria changed, and `spec/docs/spec_amendments_spec.rb` checks them: 025 (a results page links back to the history); 026 D6 and D11 and 027 D4 (the host page's History moved to the history page, the open phase's events stay host-only); 046 D11 ("what is #50's" is built; the draw's sentence); 047 D9 and D12 (a drawn game's reopening sentence, the reopening row's removed-phase lines are host-only).
- [ ] **AC-9.4** Given `web/CHANGELOG.md` Then it has the feature's entry under Unreleased in its own lines.
- [ ] **AC-9.5** Given the stylesheet Then its total weight is within spec 020's cap as it stands on `main` when this merges, the byte count before and after is in the plan, and the cap is not raised without the maintainer's word.

## Functional Requirements

### FR-1: One transaction for a draw

The draw is one transaction under the phase lock: the removal of the open phase with its records (snapshotted first) and the draw's record. All of it is stored or none. The broadcast follows the commit.

### FR-2: The gem decides every rule

Nothing about adjudication, the next phase or the winner changes. A draw is a table's agreement, not a rule: the gem neither reports nor ends it. The standings read the gem's next-phase position, as the winner does.

### FR-3: Secrecy

An event or a result shows only after its phase is revealed. The history carries no order, no count of orders and no token. The only count is spec 047 D4's, on the draw's confirmation, for the host.

### FR-4: Words

Every sentence is the app's own, and cites no rule text.

### FR-5: Phone layout

New pages meet the base stylesheet's rules (44-pixel targets, no sideways scroll), at 320 and 390 pixels. A long list of phases stays one column.

## Non-Functional Requirements

### Performance

The history reads one game's rows with a fixed number of queries, not one per phase or per event; a game of 60 phases and 200 events draws in the same few queries.

### Security

Three new routes behind the seat or host check, one POST behind the host check and the form token. No new order data leaves the app.

### Reliability

A game with no draw reads as it did. A migration adds one table and changes no row. Every game from before this feature has its history built from the rows it already has.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A stranger, junk cookie, another game's host, or a seat asks for a host route | The stranger response, nothing written (AC-1.4, AC-4.5) |
| The host asks for the draw of a game that is over, has no revealed phase, or whose open phase is reopened | A banner on the host page (303), nothing changed (AC-4.4) |
| The host taps "Declare a draw" twice | One draw; the second is the banner "The game is already over." |
| A reveal or a save meets a phase the draw removed | Refused as spec 047 D10 refuses, nothing stored (AC-4.8) |
| The draw's write fails partway | Nothing changed, the request fails (AC-4.7) |
| The cable fails | The draw stands, one warning with the class (AC-4.11) |
| A bad number in the replaced-results route | The stranger response (AC-6.3) |
| A game ended by an older build, no winner | "The game is over." (AC-3.5) |

## Known limits

- A phone on the game-over page, or on a results page, is redrawn at its next tap or reload, as spec 047 says; a phone on a live page is redrawn by the refresh.
- The draw confirmation's count can be read again and again (spec 047's limit): it is the cost of warning the host.
- The history of a game whose phases were removed by a reopening has no row for the removed phases, only the host's lines under the reopening.
- A draw does not record who agreed it. The host says the table did.

## Open Questions

- P1 to P5 above, with the maintainer. Nothing else is open.

## Out of Scope (Future Considerations)

- A per-year supply-center count (P4's alternative), a leaderboard across games, an export of the history.
- Ending a game by any other route (a year limit, an elimination, resignation, a phone vote).
- Board drift and absent players (#49, #48): they add kinds to the event log through D4's merge point.

## Traceability

| Issue #50 or decision | Where |
|---|---|
| Every past phase with its orders and outcomes | D2, Story 1 |
| Host step-ins and edits | D4, Story 2 |
| Reissues and reopenings, with the replaced results (decision #33) | D4, D9, Story 2, Story 6 |
| Ending a game by a solo victory | D7, Story 3 |
| Ending a game by an agreed draw | D5, D6, Story 4 |
| Reopening the phase that ended a game (spec 047 D9) | D8, Story 5 |
| `.timeline`, `.event-log`, `.sc-table` | D2, D4, D7, Story 9 |
| Order secrecy and the boundary | D10, FR-3, Story 7 |
