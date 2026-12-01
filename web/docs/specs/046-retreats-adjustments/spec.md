# Feature 046: Play retreat and adjustment phases

**Status:** Approved
**Version:** 1.3.1
**Created:** 2026-11-30
**Last Updated:** 2026-12-01
**Issue:** #46 (closes #135 and #144)
**Branch:** `web/46-retreats-adjustments`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.3.1 | 2026-12-01 | Amended by spec 043 (host accounts, #43). **AC-7.6:** "the host cookie" reads as the signed-in account that hosts the game (spec 043 D9). No behaviour changes. |
| 1.3.0 | 2026-12-01 | Amended by spec 050 (the game history and ending a game, #50).<br>• **D11 and Non-Goals:** "what is #50's" is built, except playing on after a win: the final standings (`.sc-table`), the timeline and the host's draw exist. A game ended by a draw has no open phase, so it is over with no winner, and the seat page, the host page and the last results page say "Game over: the table agreed a draw." (the one helper that writes the sentence reads the draw).<br>• **AC-7.5:** every route it lists answers as for a game that ended by a win, in a game ended by a draw too; a reissue and a position edit that find no open phase end as the criterion says. The Known limit "no way to be closed by the host" is read as: a game can be ended by a draw, and cannot be played on after a win. Everything else stands |
| 1.2.0 | 2026-12-01 | Amended by spec 048 (absent players, #48).<br>• **AC-5.1:** the powers the reveal page names as having something to order and not submitted read "Not submitted" when someone holds them and "Absent: nobody holds it" when nobody does; one sentence about civil disorder is added before the closing line, and the closing line of D15 is unchanged.<br>• **Known limits:** the first limit's movement-phase seat with no unit reads "Not submitted" when someone holds it and "Absent" when nobody does, in the status list as on the reveal page; "Nothing to do" still wins in a retreat or adjustment phase. |
| 1.1.0 | 2026-12-01 | Amended by spec 047 (reopening a revealed phase, #47).<br>• **D11 and AC-7.5:** a phase that ended the game can be reopened; the host page of an over game offers the reopen entry as its only control that writes game state, and the two reopen routes answer in an over game. "Over" is still "no open phase", so a reopened game is no longer over.<br>• **D3 and D8:** the reveal that follows a reopening is the ordinary one. Everything else stands |
| 1.0.3 | 2026-11-30 | Patch after the implementation review (no behavior change beyond the fixes it asked for): the Error Scenarios row for an order of another phase type says what the seat's own refusal does first (D13); the Performance line says a page makes a handful of engine calls and a `Seat` save builds its duties once, not that every call is made once; the build shortfall sentence compares with what the power can build (D9) |
| 1.0.2 | 2026-11-30 | Patch after the build, recording four things the build ruled on, none changing the scope: (1) the two count sentences read "You have only 1 build due." / "You have only 2 disbands due." (the count and its noun together) and not "build(s)" (D13); (2) a stepped-in request in an over game is the 404 stranger page, because a step-in is active only while its phase is open, and a seat's own orders PUT is the 409 page whose link goes to the results (AC-7.5); (3) an over game whose last phase names no winner reads "The game is over." with no power (D11); (4) the map's name for St Petersburg is "St Petersburg", which the build rows and the build picker use (D9). Also: the stylesheet cap of 32 KB is unchanged, and `.adjust-count` is written by its partial only |
| 1.0.1 | 2026-11-30 | Patch while planning (found by the Opus plan review): D17 names the new files the plan adds (`build_choices.rb`, `adjust_count_helper.rb`, `game_over_helper.rb`, and the partials `seat_orders/_adjust_count`, `seat_orders/_build_row`, `order_pickers/_build_draft`, `shared/_game_over`, `phases/_skipped_note`), the build step lives in `build_choices.rb` and not `order_choices.rb`, and the results channel and the reissue pages are among the callers of the open-phase split. The changelog entry that `web/AGENTS.md` now asks for is in D17. No change of scope or behavior |
| 1.0.0 | 2026-11-30 | Approved at Gate A by the coordinator under the maintainer's delegation, with four points confirmed: no `retreat_options` or `capture_centers` wrapper, D16's two editor changes, the `open_phase` / `current_phase` split (the plan names every caller and covers each with a spec), and the amended older specs. No change to the text |
| 0.4.0 | 2026-11-30 | Round 2 of the Fable review approved, with five non-blocking fixes taken: D8 shows the banner without comparing positions (AC-1.9); D1 and Open Questions point at D16's two editor changes; AC-5.5 covers the host's and the seats' words after an owner edit (N3); the status channel's catch-up is in D17 and reads `open_phase` (N4); AC-3.8 names the two coast sentences. Sent to Gate A |
| 0.3.0 | 2026-11-30 | After the first Fable review (4 blocking, 9 non-blocking, all taken): D17 lists the controllers and concerns; a position edit in a retreat or adjustment phase tells the status list, and an owner edit in an adjustment phase clears orders (D16, amends spec 027 D3); the refusal for a retreat is phase-aware at the seat and `no_such_unit` leaves AC-2.7 (D13); a bounced retreat says it was disbanded (D2, D12); the winner's center count is read from the step's position (D11); an over game has `open_phase` for writers and `current_phase` for pages, with more routes in AC-7.5 (D11); the skip banner is read from the gem again (D8); a disband can be undone (D10); Submit with nothing to order is refused (D7); AC-1.1, AC-4.5, AC-6.1 and AC-7.4 rewritten; amendments named (AC-8.2, AC-8.3) |
| 0.2.0 | 2026-11-30 | The maintainer answered the five product questions (D7 to D11), each as recommended; the pending marks and the open questions are cleared. The implied-disband note becomes "Removed (no order given)" in both phases (D12, AC-6.4); D14 and two acceptance criteria are tidied |
| 0.1.0 | 2026-11-30 | First draft. Five product questions (D7 to D11) written at the recommended answer and marked pending |

## Problem Statement

The app can play a movement phase, but after the reveal it builds the next phase by itself with the playtest's own rule: dislodged units leave the board, standoffs are cleared, ownership is kept and the host fixes the rest by hand. Retreats, builds and disbands, and the fall ownership change, are all hand edits, and the game never says when a power has won. Gem 0.3.0 (pinned by #45) now adjudicates retreat and adjustment phases and works out the phase sequence, so a table can play a whole year at the board with the app only if the app plays those phases too.

## Goals

- A retreat phase and an adjustment phase can each be played in the app from order entry, through the reveal, to the results and the phase that follows, with no hand edit of the board.
- The phase that follows every reveal comes from the gem's next-phase step, so the sequence is spring movement, retreat (only when a unit was dislodged), fall movement, retreat, adjustment (only when someone has something to do), then spring of the next year.
- A player enters retreat orders, builds and disbands on a phone with the same pickers and unit rows as movement orders. A player with nothing to enter is told so in words.
- The host's reveal, step-in and results work for both new phase types.
- A solo victory is detected, shown to the table, and no phase is offered past it.
- Every item left for #46 in #135 and #144 is handled (D2), so both Issues close with this pull request.
- `.adjust-count` is built and `/styleguide` shows it, with the unit row and the picker as they are used in these phases.

## Non-Goals

- **Host corrections after a reveal** (#47), **absent players and civil disorder as a table rule** (#48), **board drift** (#49), **game history, final standings and ending a game** (#50), **accounts** (#42 to #44). Decisions #33, #34 and #35 stay open and are not decided here.
- Playing on after a solo victory, a draw, a year limit or an elimination screen. The gem decides none of them (interface.md, "What is left out") and #50 owns the end of a game. (Since 1.3.0 #50 builds the host's draw and the standings; playing on after a win is still not built.)
- A new rule of the game. Every rule here is the gem's; the app shows it and says in its own words what it will do.
- Any change to movement-phase order entry beyond what the three phases share (the order screen, the picker and the results row read a phase's duties, not only its units).
- A new route, a new table, a new column, a new dependency or a new color token.
- Any edit to `adjudicator/`.

## Users and Context

**Primary users:** players at a physical board, each on a phone with one seat; and the host, who reveals each phase.
**Secondary users:** the agent who builds #47, #48 and #50 on this sequence.
**Usage context:** after a movement phase is revealed the table looks at the results, then each player with something to do enters it on their phone, the host reveals, and the table repeats until the next movement phase opens. Retreat and adjustment phases are short; most seats have nothing or one or two things to enter.
**User mental model:** "Retreat" is where a dislodged army or fleet goes (or is disbanded). "Build" and "Disband" are the winter changes: a power with more supply centers than units builds, a power with fewer disbands. The table speaks of "adjustments" and of "civil disorder" when the engine removes units for a power that did not.

## Decisions

**D1. The scope line.** This feature plays three phase types with one sequence. The retreat and adjustment screens are the movement screens extended, not new routes: the order screen, the picker and the orders endpoint already carry a phase number and a province, and the province is the key of a saved order in all three phases (D5). The playtest's rule `RulesEngine.next_movement_position` goes: the reveal asks the gem's next-phase step for what follows (D3). The playtest's hand edit of ownership after a fall goes with it, because the gem changes ownership at the end of a fall. The position editor (#27) stays available on every open phase, with the two changes of D16.

**D2. The Interface change Issues, item by item.** "Handled" names where. Both Issues close with the pull request.

*#135 (retreat phases), the "Left for #46" list and the items spec 045 D2 handed here.*

| Item | Answer |
|---|---|
| Offer `TA.legal_orders` / `retreat_options` for each unit in `position.dislodged_units`, and skip units whose only order is a disband | **Handled** (Story 2, D4, D5). The picker is built from `RulesEngine.legal_orders` for the dislodged unit; a unit whose only legal order is the disband gets no row and a line saying it will be disbanded. `RulesEngine` gets no wrapper for `retreat_options`: `legal_orders` is the same set (interface.md says it agrees with the check exactly) with the disband first, and one source is fewer moving parts. |
| Reveal a retreat phase from the game flow | **Handled** (Story 1, AC-1.2). |
| The next position after a retreat phase (`TA.next_phase`; `next_movement_position` left alone by #45) | **Handled** (D3, Story 1). `next_movement_position` is removed and its spec rewritten. |
| Row text for retreat results (the order line is empty; a retreat row reads "Order for …") | **Handled** (Story 6, D12). |
| Changed 3: `:bounced` is also a failed retreat (the unit is disbanded); what a failed retreat row says beyond that word | **Handled** (D12, AC-6.7): the row says the unit was disbanded. |
| Rewrite `Seat::REASONS` `coast_required`, `coast_not_allowed`, `no_such_unit` | **Handled** (D13, AC-2.7, AC-3.8, AC-2.6). |
| `:disbanded` has a word; `:bounced` already had one; the three new reasons have sentences; `:wrong_phase` is phase-neutral | **Done in #45**; a spec here proves each on a real retreat result (AC-6.1). |

*#144 (adjustment phases), the "Left for #46" list and the items spec 045 D2 handed here.*

| Item | Answer |
|---|---|
| `TA.legal_builds`, `TA.adjustment_counts` and `TA.capture_centers`; the per-power build picker (unordered builds are not made); offering a unit's `Disband` when its power has disbands due | **Handled.** `legal_builds` and `adjustment_counts` get `RulesEngine` wrappers (D4); the build screen and picker are Story 3. `capture_centers` is called by the gem inside `TA.next_phase` at the end of a fall, so the app makes no call of its own and needs no wrapper (D3). A unit's `Disband` comes from `RulesEngine.legal_orders` as for a retreat. |
| `TA.next_phase`, the phase sequence and the solo victory: check `winner` before `position.phase`; adjudicate an adjustment phase even when no orders were submitted | **Handled** (D3, D11, Story 1, Story 7, AC-1.4, AC-1.5). |
| Results text for adjustment rows: a `Build`'s `unit_type` and `coast`; an implied civil-disorder `Disband` reads "No valid order, so it held" | **Handled** (Story 6, D12). |
| Rewrite the same three `Seat::REASONS` | **Handled** (D13). |
| Skip an adjustment phase when no power has anything to do (`skipped`) | **Handled** (D8, AC-1.6). |
| After the reveal the position stays in phase `:adjustment` and the next is spring of the next year | **Handled** (AC-1.4). |
| Two orders for one province | **Not applicable** (spec 045 D2): one saved order per seat, phase and province (D5). |
| Words for `:ignored` and `:disbanded`; sentences for the five new reasons | **Done in #45** (proved on real results, AC-6.1). |

**D3. The sequence.** `Phase#reveal!` does, in its one transaction: adjudicate the stored orders of the phase through `RulesEngine.adjudicate` (an empty list for an adjustment phase nobody entered, which is what applies civil disorder; interface.md "Adjudicating an adjustment phase"), pass the adjudication's position to a new `RulesEngine.next_phase`, then (1) when the result names a winner, store the adjudication and open no phase (D11), else (2) store the adjudication and open the next phase with the position the step returned. The winner is read before the phase of the position. `RulesEngine.next_phase` returns the gem's result and callers read `position`, `winner` and `skipped` from it and name no class. Nothing in the app counts supply centers, changes ownership or builds a next position. The retreat phase that follows a movement phase is opened with the position the step returns unchanged (a retreat position with its dislodged units). A fall movement phase that dislodged nobody goes straight on without a retreat phase, as the gem decides. The reveal broadcasts as it does today; nothing about it carries an order.

**D4. What a seat has to do ("duties").** A new model, `Duties`, answers from one phase's position and one power, and nothing else (it reads no order and no submission): `kind` (movement, retreat or adjustment), the units the seat can order, the number of builds and disbands due, and why there is nothing to order. It is built only through `RulesEngine`. `RulesEngine.adjustment_counts` and `legal_builds` are wrapped; `AdjustmentCount` has no hash form, so `Duties` keeps only the numbers it derives and stores nothing. A seat has **something to order** when: movement, it has a unit (as today); retreat, a dislodged unit of its power has at least one retreat among its legal orders; adjustment, it has disbands due, or builds due and at least one legal build. Everything else is **nothing to order**, with the reason in D7's sentences.

**D5. One saved order per seat, phase and province, in all three phases.** The province key is the province the order's `at` names: the dislodged unit's province for a retreat or its disband; the home center for a build; the unit's province for a disband in an adjustment phase. A power never has builds and disbands due together, so no two orders of a power in one phase share a key. No table, column or index changes. `Seat#save_orders!` finds the order's unit by phase kind: movement and adjustment disbands in `position.units`, retreats in `position.dislodged_units`, and a build needs no unit (the gem's check refuses a build on an occupied province and every other illegal build).

**D6. The app never stores an order the gem would not carry out.** Past the per-order check, a seat cannot save more builds than its builds due, or more disbands than its disbands due: the gem would mark the extra order "not carried out", and which one is arbitrary (orders are adjudicated in the province order the app reads them). The refusal is a sentence in `Seat::REASONS` form (D13). A retreat has no count. Fewer is allowed (D9, D10).

**D7. A seat with nothing to order.** Its seat page says so in words and has no Submit button and no link to order; the reason is one of: "None of your units was dislodged." / "Your army in VIE has nowhere to retreat, so it will be disbanded." (one such line for each unit) / "You have no builds or disbands due." / "You are owed 1 build, but you have no free home center to build in." Its row in the status list reads "Nothing to do", a third state beside Submitted and Not submitted, in words alone (no glyph: spec 082 fixes the glyph set at the Tabler release, and a new glyph needs a root pull request). The state is read from the position alone, never from an order or a submission. The host's reveal page does not list such a seat as "not submitted". A Submit sent for such a seat anyway is refused with "You have nothing to order in this phase." and creates no submission, so its status stays "Nothing to do". The host still taps Reveal: there is no auto-reveal, so the table always sees the results. The maintainer chose this over counting the seat as "Submitted" and over making the player tap Submit with no orders.

**D8. Skipped phases.** The gem reports one skip, `skipped: :adjustment`. The app shows it as one info banner on the new spring phase's pages (seat page, host page, order screen): "No adjustment phase this year: nobody has builds or disbands due." It is read, not stored: the page asks the gem's next-phase step again about the previous revealed phase's stored result position, as D11 does for the winner, and shows the banner when the open phase is a movement phase and the step's `skipped` is the adjustment phase. It does not compare positions, so a host's edit of the open phase (date, unit or owner) does not hide it. It needs no column, and a replay shows the same. A skipped retreat phase is silent: the gem does not report it, and the movement results already show nobody was dislodged. The maintainer chose this over showing neither and over an empty skipped phase in the history (that belongs to #50).

**D9. Builds, fewer than allowed.** The seat's order screen for an adjustment phase with builds due shows `.adjust-count` ("Build 2", and how many are chosen), then the free home centers the gem lists (`legal_builds`), each a `.unit-row` that opens the picker for that province. The picker offers the legal builds for that province (an army, a fleet, and a fleet's coast where a coast is needed) and "No build here" once a build is saved. Submit is allowed with fewer builds than due, and the screen says in words: "You will build 1 of 2. A build you don't order is not made." (the number is what the power can build, which is fewer than the builds due when it has too few free home centers, and a power that has chosen every build it can make sees no such line) (the rule is #37's and DATC 4.D.7). The maintainer chose this over requiring every build before Submit (which contradicts the gem) and over no warning line.

**D10. Disbands and the default.** The order screen for a power with disbands due shows `.adjust-count` ("Disband 2", how many are chosen) above its units, each a `.unit-row` that opens a picker step for that unit with the choices "Disband" and, once one is saved, "No disband (keeps it)", and says before the list, in the app's own words: "Disbands you don't choose are made for you: the unit farthest from your supply centers goes first, then fleets before armies (DATC 6.J)." Submit is allowed with fewer. In a retreat phase the picker offers "Retreat" (when there is an option), "Disband", and "No order (disbands)" once an order is saved; the screen says "A unit with no order is disbanded." The results show an implied disband in words of its own (D12). Absent players and the table's civil-disorder rule are #48; this is a present player who sent too few. The maintainer chose this over requiring the full count and over warning only on the results.

**D11. Solo victory.** #46 detects it and stops: when the next-phase step names a winner, the adjudication is stored and no next phase is created. **A game with no open phase is over**: every reveal opens the next phase in the same transaction except this one, so "over" needs no column and is read as `!phases.exists?(revealed_at: nil)`. The winner is read by calling the next-phase step on the last revealed phase's stored result position, which is a pure function and gives the same answer on every request. Two readers of a game's phase are kept apart: `Game#open_phase` is the open phase or nil, and is what every writer uses (the reveal, a save, a reissue, a position edit, a step-in, which refuse on nil); `Game#current_phase` is the open phase, or the last revealed one when the game is over, and is what the pages that only draw a phase header use, so none meets nil. Every page that offers the open phase's order, reveal, step-in or edit says "Game over" instead and links to the results, with no redirect loop (AC-7.5). The seat page, the host page and the last results page show "Game over: <Power> won with <n> supply centers" (n is the winner's centers in the position the step returned, because the change of ownership at the end of the fall happens inside the step and the stored result still shows the old owners; the threshold is the map's, through `RulesEngine`). **What is #50's** (since 1.3.0): the final standings (`.sc-table`), the timeline and the host's draw are built (spec 050); ending a game by vote or house rule and playing on after a win (other than by reopening the phase) are not built. A game ended by the host's draw is over in the same sense, with no winner, and the seat page, the host page and the last results page say "Game over: the table agreed a draw." A game that is over still appears in the home page's list of resumable games. The maintainer chose deriving the winner over a nullable `games.winner` column, and over leaving an open phase after a win (which would offer a next phase past it, as the Issue forbids).

**D12. Results rows.** `PhaseResults` reads the phase's own starting position and the stored result (hash forms) and no gem class; it also reads the starting position's phase to choose its words. A row of a retreat phase (a retreat or a disband) finds its unit among the starting position's `dislodged_units` (so it is the dislodged unit and not the attacker standing in the same province), and a disband of an adjustment phase finds its unit among the starting position's `units`; the row draws that unit's icon and "Army in VIE". A build row has no unit: its heading is "Build in <province>", its order line "Build an army" or "Build a fleet, south coast", and it draws the ordered type's icon. The order line exists for every order class: "Retreat to GAL" (with a coast word for a fleet), "Disband", "Build an army", and the six movement lines as they are. The muted note for an order the player did not give is, in a movement phase, "No valid order, so it held" (as today), and for an implied disband, in a retreat or an adjustment phase, "Removed (no order given)". A retreat whose result is bounced carries the muted note "Bounced, so it was disbanded". The one tag per row stays; the tags are the existing words ("Succeeded", "Bounced", "Disbanded", "Not a legal order", "Not carried out"). The banner for a unit dislodged in the latest movement phase, which said "Settle it by hand", now reads "<Power>'s army in X was dislodged. It retreats or disbands in the next phase." (spec 025 AC-7.3 is amended).

**D13. Sentences, one place each (`Seat::REASONS`).** The sentences that assumed a move and a unit are rewritten so each is true for a move, a retreat and a build, using the noun phrase the refusal already passes (`%{unit}`), which is "the army in LON" for a move, "the dislodged army in VIE" for a retreat and "a fleet in STP" for a build: `coast_required` "%{Unit} must name a coast.", `coast_not_allowed` "%{Unit} can't name a coast." and `no_such_unit` "There is no such unit to order." The seat's own refusal comes before the gem's check (spec 022 FR-2, `own_unit_at`), so a player meets it first, and it is phase-aware: in a retreat phase a province with no dislodged unit of the seat's is refused with "No unit of yours is waiting to retreat from VIE.", in the other phases with "You have no unit in VIE." as today. In an adjustment phase a key must be a province, a blank clears whatever is saved at that key (a build province has no unit), and a Disband needs the seat's own unit there while a Build needs none. Two new sentences: `too_many_builds` and `too_many_disbands`, "You have only 1 build due." and "You have only 2 disbands due." (the count and its noun are filled in together) (D6). The exact words are fixed by the plan and the specs.

**D14. `.adjust-count`.** A small block of text, not a control: the word "Build" or "Disband", the number due, and "n chosen". It is body text in the existing text tokens (the design system keeps the mono face for phase headers, join codes, province abbreviations, outcome tags and the initial tag, so the number is not mono), and it adds no color. A partial is its only writer. A count of zero draws nothing. The page reloads on each pick, so it is not a live region.

**D15. Phase titles and copy.** `Phase#title` already reads the type ("Spring 1901 · Retreat", "Fall 1901 · Adjustment"). The reveal confirmation's last line, "Their unordered units will hold.", is chosen by phase type: movement as today; retreat "Their dislodged units will be disbanded."; adjustment "Builds they haven't ordered are not made, and disbands they haven't ordered are made for them." The order screen's lead ("Tap a unit to give it an order. A unit with no order holds.") and the seat page's "N of M units ordered" are chosen by phase type from `Duties`.

**D16. Position editor and host step-in.** The step-in routes reach the same controllers, so a stepped-in host sees the retreat and adjustment screens of the seat they entered, with the bar and the notices as today. The editor edits units, owners and the date of the open phase; it does not edit dislodged units or standoffs. Two changes follow from duties being read from the position (amends spec 027 D3): in a retreat or an adjustment phase every edit tells the status list after it commits (a seat can change between "Nothing to do" and "Not submitted"), and an owner edit in an adjustment phase clears every seat's orders, as a unit edit does, because it changes the builds and disbands due and a saved order could then exceed them (D6).

**D17. Files touched.** The plan lists every file with its reason; the set is:
- Models: `rules_engine.rb` (wrappers `next_phase`, `legal_builds`, `adjustment_counts`, `victory_centers`; `next_movement_position` removed), `phase.rb` (the reveal; the statuses), `game.rb` (`open_phase`, `current_phase`, `over?`, the winner, the broadcast, `edit_position!`, `reissue_seat!`), `duties.rb` (new), `seat.rb` (D5, D6, D7, D13), `order_choices.rb` (retreat and disband steps), `build_choices.rb` (new: the step of a build), `phase_results.rb` (D12), `position_edit.rb` (D16: the clearing rule and the words that follow it).
- Controllers and concerns: `order_pickers_controller.rb` (the picker finds its subject through `Duties`: a dislodged unit, a unit or a build province, not only `position.units`), `seat_orders_controller.rb`, `games_controller.rb`, `hosts_controller.rb`, `reveals_controller.rb`, `step_ins_controller.rb`, `seat_links_controller.rb`, `reissues_controller.rb`, `app/channels/seat_status_channel.rb` (its catch-up message is built from `open_phase` and nothing is sent when there is none), `position_editing.rb`, `order_screen.rb`, `game_access.rb`, `resumable_games.rb` (an over game stays listed).
- Views and helpers: the order screen, unit row, picker, results rows and section, host, game, reveal, step-in and `seat_orders/revealed` views and the new partials `seat_orders/_adjust_count`, `seat_orders/_build_row`, `order_pickers/_build_draft`, `shared/_game_over` and `phases/_skipped_note`; `results/_live` (not drawn in an over game); `shared/_seat_status`; `order_label_helper.rb`, `outcome_helper.rb`, new `adjust_count_helper.rb` and `game_over_helper.rb`; `components.css` (`.adjust-count`); the styleguide view and helper.
- Docs and specs: `docs/design-system.md` (the status rows, the catalog), `spec/support/secrecy_routes.rb` (the `why` texts of `GET /`, `MOUNT /cable` and the order routes), the specs this feature amends (022 D3 and FR-8, 023, 024, 025, 027 D3, 028, 082) with `spec/docs/spec_amendments_spec.rb`, and the specs of each story, and `web/CHANGELOG.md` (an Unreleased entry, as `web/AGENTS.md` "Releases" asks).
Never `adjudicator/`.

## User Stories and Acceptance Criteria

### Story 1: The phase sequence comes from the gem

**As a** host **I want** the next phase to open by itself after each reveal **So that** nobody edits the board by hand.

- [ ] **AC-1.1** Given an open spring movement phase in which an order dislodges a unit When the host reveals it Then the next open phase is a retreat phase of the same season and year, with the dislodged unit in its position.
- [ ] **AC-1.1a** Given an open spring movement phase in which no unit is dislodged When the host reveals it Then the next open phase is the fall movement phase of the same year, with no retreat phase between.
- [ ] **AC-1.2** Given an open retreat phase with a legal retreat saved for each dislodged unit When the host reveals it Then the result is stored, each retreating unit stands at its destination in the next phase's position, and the next open phase is the fall movement phase (after a spring) or the adjustment or spring phase the gem names (after a fall).
- [ ] **AC-1.3** Given a fall in which a power now stands on a supply center it did not own When the retreat phase of that fall (or the fall movement phase, if nobody was dislodged) is revealed Then the next phase's position has that center under the power's name, with no host edit.
- [ ] **AC-1.4** Given an open adjustment phase When the host reveals it Then the next open phase is the spring movement phase of the next year, with the built units on the board and the disbanded units gone.
- [ ] **AC-1.5** Given an open adjustment phase in which no seat entered any order and one power has more units than centers When the host reveals it Then the phase is adjudicated with no orders, the power's civil-disorder disband appears in the results as an implied disband, and the unit is gone from the next position.
- [ ] **AC-1.6** Given a fall whose end leaves every power with as many units as centers (or with builds due and no free home center) When the last fall phase is revealed Then no adjustment phase is opened, the next open phase is the spring movement phase of the next year, and its pages carry the banner of D8.
- [ ] **AC-1.7** Given a reveal that fails inside the gem (the engine raises) When the host confirms Then nothing is stored, no phase is opened, and the host sees the existing failure page (spec 022 AC-4.10), whichever phase type it was.
- [ ] **AC-1.8** Given two simultaneous reveals of one retreat or adjustment phase When both run Then exactly one next phase is created (spec 022 D8 holds for all three phase types).
- [ ] **AC-1.9** Given a spring movement phase opened after a fall whose adjustment phase was skipped When the host edits the open phase's date, a unit or an owner Then its pages still carry the banner of D8, and a spring phase opened after an adjustment phase carries none.

### Story 2: A player enters retreats

**As a** player whose unit was dislodged **I want** to choose where it retreats, or to disband it **So that** my orders are in before the host reveals.

- [ ] **AC-2.1** Given an open retreat phase and a seat with two dislodged units, one with options and one with none When the seat opens its order screen Then the unit with options is a unit row that opens the picker, and the unit with none is not a link and a line says it will be disbanded.
- [ ] **AC-2.2** Given the picker for a dislodged unit When the seat opens its first step Then the choices are "Retreat" (when the unit has an option), "Disband", and "No order (disbands)" only when an order is saved, and "Retreat" leads to the destinations the engine lists for that unit and no others.
- [ ] **AC-2.3** Given a dislodged fleet whose destination has two coasts When the seat picks the destination Then a "Which coast?" step follows, as for a move.
- [ ] **AC-2.4** Given a picked retreat or disband When the pick is made Then the order is saved for the unit's province, the seat returns to its order screen, and the unit row shows "Retreat to …" or "Disband".
- [ ] **AC-2.5** Given a retreat to the province the attacker came from, to an occupied province, or to one left empty by a standoff When it reaches the orders endpoint (not through the picker) Then it is refused with the sentence for its reason and nothing is saved.
- [ ] **AC-2.6** Given a seat with an order for another power's dislodged unit, or for a unit that was not dislodged When it reaches the orders endpoint Then it is refused ("No unit of yours is waiting to retreat from …") and nothing is saved.
- [ ] **AC-2.7** Given `coast_required` and `coast_not_allowed` and a retreat order of a fleet or an army When each is refused Then the sentence the player reads names the dislodged unit and is true for a retreat; and a unit spec of `Seat::REASONS` shows the three rewritten sentences read correctly for a move, a retreat and a build.
- [ ] **AC-2.8** Given an open retreat phase When a seat that has submitted edits an order Then its submission is withdrawn, as in a movement phase (spec 022 FR-2).

### Story 3: A player enters builds and disbands

**As a** player owed builds or owing disbands **I want** to choose them in a list **So that** the adjustments I want are made.

- [ ] **AC-3.1** Given an adjustment phase and a seat with 2 builds due and three free home centers When it opens its order screen Then `.adjust-count` reads "Build 2" and "0 chosen", and the three home centers are rows that open the picker for their province.
- [ ] **AC-3.2** Given the picker for a home center the seat can build in When it opens Then the choices are exactly the builds `legal_builds` gives for that province (an army, a fleet, and each coast of a split-coast province), plus "No build here" once a build is saved.
- [ ] **AC-3.3** Given a build picked When the seat returns to its order screen Then the row shows the build in words ("Build a fleet, south coast"), the count reads "1 chosen", and the order is saved for that province.
- [ ] **AC-3.4** Given a seat with 2 builds due that has chosen one When it taps Submit Then it is submitted, and the screen said "You will build 1 of 2. A build you don't order is not made." before the tap (D9).
- [ ] **AC-3.5** Given a seat with 1 build due and one build saved When a second build reaches the orders endpoint Then it is refused with the `too_many_builds` sentence and nothing of that request is saved.
- [ ] **AC-3.6** Given a seat with 2 disbands due When it opens its order screen Then `.adjust-count` reads "Disband 2", every unit of the power is a unit row, and the sentence of D10 is above the list; a unit row opens a step with "Disband", and "No disband (keeps it)" once one is saved; a disband picked is saved for the unit's province and the count reads "1 chosen", and "No disband" clears it and the count reads "0 chosen".
- [ ] **AC-3.7** Given a seat with 2 disbands due and 3 disbands sent When the third reaches the orders endpoint Then it is refused with `too_many_disbands`.
- [ ] **AC-3.8** Given a build for a province that is not the power's home center, is not owned, is occupied, or names the wrong coast or fleet When it reaches the orders endpoint Then it is refused with the sentence for the gem's reason (`not_home_center`, `center_not_owned`, `occupied`, `fleet_not_allowed`, `coast_required`, `coast_not_allowed`), and the two coast sentences (`coast_required`, `coast_not_allowed`) are true for a build.
- [ ] **AC-3.9** Given a power with a build due and a legal build saved When the phase is revealed with the real engine Then the unit appears in the next phase's position.

### Story 4: A seat with nothing to order

**As a** player with nothing to enter **I want** to be told so **So that** I don't wonder whether I'm missing something.

- [ ] **AC-4.1** Given a retreat phase and a seat with no dislodged unit When it opens its seat page and its order screen Then the page says "None of your units was dislodged.", shows no Submit button and no link to the picker.
- [ ] **AC-4.2** Given an adjustment phase and a seat whose power has builds and disbands both at 0 When it opens its pages Then they say "You have no builds or disbands due." with no Submit button.
- [ ] **AC-4.3** Given an adjustment phase and a seat owed one build with no free home center When it opens its pages Then they say it has no free home center to build in.
- [ ] **AC-4.4** Given the status list on every page that draws it When a seat has nothing to order Then its row reads "Nothing to do"; a seat that has something to order reads "Submitted" or "Not submitted" as before; a vacant power with something to order reads "Not submitted".
- [ ] **AC-4.5** Given two games with the same position, seats and submissions and different saved orders When the status stream's message and a subscriber's catch-up message are read Then they are identical (spec 024 Story 3 holds with the third state), and "Nothing to do" is read from the position alone.
- [ ] **AC-4.6** Given a phase in which no seat has anything to order When the host opens the reveal page Then it says that no power has anything to order and offers the reveal, and revealing moves the game on.
- [ ] **AC-4.7** Given a seat with nothing to order When a Submit reaches the orders endpoint Then it answers the refusal "You have nothing to order in this phase.", creates no submission, and its status stays "Nothing to do".

### Story 5: The host plays both phases

**As a** host **I want** my usual controls to work **So that** I run these phases as I run a movement phase.

- [ ] **AC-5.1** Given a retreat or adjustment phase When the host opens the reveal page Then the powers it names as "not submitted" are those with something to order who have not submitted, and its closing line is the one of D15 for the phase type.
- [ ] **AC-5.2** Given a retreat or adjustment phase When the host steps into a seat Then the stepped-in order screen, the picker and the saves are those of the seat (retreats, builds, disbands, nothing-to-order), with the bar and the notices of spec 026.
- [ ] **AC-5.3** Given a retreat or adjustment phase When the host opens "Edit the board" and changes a unit Then every seat's orders are cleared, each seat's duties are read again from the new position (a changed home-center occupant changes the builds listed), and the status list is told after the commit even when no submission was withdrawn.
- [ ] **AC-5.4** Given a reveal When it succeeds Then the host's banner names the phase revealed and the phase it opened, or says the game is over (Story 7).
- [ ] **AC-5.5** Given an adjustment phase with a seat that saved two builds When the host edits a supply-center owner so that the seat has one build due Then every seat's orders are cleared (D16), no seat is left holding more orders than due, the host's banner says orders were cleared, and each seat sees the "host changed the board" notice; an owner edit in a movement phase still keeps orders and says so (spec 027).

### Story 6: Results say what happened

**As a** player **I want** retreat and adjustment results in words **So that** I know what each order did.

- [ ] **AC-6.1** Given real results of a retreat phase (a succeeded retreat, a bounced retreat, a disbanded disband, an implied disband) and of an adjustment phase (a succeeded build, an ignored build, a disbanded disband, an implied disband; the ignored build is made by writing the saved orders directly, since the app itself never stores one, D6) When a seat's results page and the host's results page are drawn Then each row shows its unit or build in words, its order line, and the tag of its result, and nothing raises.
- [ ] **AC-6.2** Given a retreat row When it is drawn Then the heading is the dislodged unit ("Army in VIE", with its icon), not the unit that took its province, and the order line reads "Retreat to GAL" (a fleet's coast in words) or "Disband".
- [ ] **AC-6.3** Given a build row When it is drawn Then the heading is "Build in <province>", the order line names the type and coast, and it carries the ordered type's icon.
- [ ] **AC-6.4** Given an implied disband When it is drawn Then the note is "Removed (no order given)" in a retreat phase and in an adjustment phase, and an implied hold in a movement phase still reads "No valid order, so it held".
- [ ] **AC-6.5** Given the latest revealed movement phase with a dislodged unit When the host's page is drawn Then the banner says it retreats or disbands in the next phase, and no banner says "Settle it by hand".
- [ ] **AC-6.6** Given the secrecy sweep (spec 022 FR-9) When it runs against a retreat-phase game and an adjustment-phase game Then no page shows an order of the open phase to anyone but its seat (or the host in a step-in), and the sweeps for the results pages show the revealed phase's orders as before.
- [ ] **AC-6.7** Given a retreat whose result is bounced When its row is drawn Then it shows the tag "Bounced" and the note "Bounced, so it was disbanded".

### Story 7: The game stops at a solo victory

**As a** table **I want** to see who won **So that** the app doesn't offer another phase.

- [ ] **AC-7.1** Given a fall in which one power ends with at least the map's victory threshold of supply centers When the phase that ends the fall is revealed Then the adjudication is stored, no phase is opened, and `Game#over?` is true.
- [ ] **AC-7.2** Given an over game When the seat page, the host page and the last results page are drawn Then each shows "Game over: <Power> won with <n> supply centers" (n counted after the fall's change of ownership, so a win made by a center captured that fall shows the new count), and the seat and host pages offer no order, reveal, status or edit control.
- [ ] **AC-7.3** Given the same last revealed phase When the winner is read again, any number of times Then the answer is the same (a pure function of the stored result).
- [ ] **AC-7.4** Given a spring or an adjustment phase in which a power holds 18 centers (made so by the host's owner edit) When it is revealed Then the next phase opens and no "Game over" shows (the check is made once a year, at the end of the fall).
- [ ] **AC-7.5** Given an over game When any of these is requested: the seat's order screen, a picker, a save, the reveal page and its POST, the step-in confirmation and its POST, the position editor's pages and a seat reissue, a position edit and the seat link of a seat that is not the host's Then each answers without a redirect loop and without an error: a GET goes to the results or the host page with the "Game over" banner (a stepped-in request is the 404 stranger page, since a step-in is active only while its phase is open; a seat's own orders PUT is the 409 page, whose link goes to the results and never to itself), and a write is refused and changes nothing. The same holds for a game ended by a draw (spec 050 AC-4.10): a reissue and a position edit that find no open phase end as above. The status stream sends no message after the winning reveal that draws a revealed phase's statuses.
- [ ] **AC-7.6** Given an over game When the home page is drawn for a browser that holds a seat or the host cookie Then the game's card appears with the last phase's header.
- [ ] **AC-7.7** Given a game with 17 supply centers for the leading power at the end of a fall When the fall is revealed Then the next phase opens as usual (the threshold is the map's, not a guess).

### Story 8: The parts and the older specs

**As a** builder of later screens **I want** the new parts and the amended specs in one place **So that** later Issues build on them.

- [ ] **AC-8.1** Given `/styleguide` When it is drawn Then it shows `.adjust-count` as "Build 2" and as "Disband 1", the unit row for a retreat, a build and a disband, and the picker for a retreat step, with each part drawn only through its partial or helper.
- [ ] **AC-8.2** Given `docs/design-system.md` When read Then the 1.0 catalog row for `.adjust-count` says "built (#46)", the unit row and picker rows say they are used by retreats, builds and disbands, and the seat-status row and the glyph table say the third state "Nothing to do" has a word and no glyph.
- [ ] **AC-8.3** Given the specs this feature changes (022 D3 and FR-8, 023, 024, 025, 027 D3, 028, 082) When read Then each has a changelog row naming spec 046 and the acceptance criteria changed, and `spec/docs/spec_amendments_spec.rb` checks the rows.
- [ ] **AC-8.4** Given `RulesEngine` When the boundary spec runs Then no file but `rules_engine.rb` names the gem or its constants, and `RulesEngine.next_movement_position` no longer exists.

## Functional Requirements

### FR-1: Every phase type is played through the same screens

The order screen, picker, orders endpoint, reveal, step-in, status list and results read a phase's duties, not only its units. **Must:** keep every existing movement behavior (spec 022 to 028) as it is. **Must not:** add a route, a table, a column or a dependency.

### FR-2: The gem decides every rule

Legal retreats, builds and disbands, counts, the default disband and the next phase come from `RulesEngine`. **Must not:** compute a retreat option, a count, an ownership change, a victory or a next position in the app.

### FR-3: Secrecy is unchanged

No order of an open phase reaches anyone but its seat, or the host inside a recorded step-in. **Must:** state in `secrecy_routes.rb` what each existing route now shows (retreat and build orders are orders). **Must not:** send an order, a count of orders or a "chosen" count over the cable. The status stream carries the three states and nothing else, and the third is read from the position alone.

### FR-4: Words and rules text

Every sentence is the app's own. **Must:** cite rules by number (DATC 4.D.7, 6.J) and never quote. **Must not:** paste text from the rulebook or the DATC.

### FR-5: Phone layout

New screens meet the rules of the base stylesheet: tap targets of 44 pixels, no sideways scroll, the sticky action area, at 320 and 390 pixels wide.

## Non-Functional Requirements

### Performance

- A page that reads duties makes a handful of engine calls (the counts once for the seven powers, `legal_orders` for a dislodged unit, `legal_builds` for a power owed builds), and a save builds its seat's duties once. None is made for each unit of a page beyond what one `Duties` needs. The reveal stays one transaction.

### Security

- No new route, so no new access check; the existing checks (seat cookie, host cookie, step-in cookie, the phase lock) cover every write. The refusal sentences carry only a province already known to be a province and counts from the position.

### Reliability

- A stored result from before this feature (a movement-phase result) draws as it did. A game made before it has only movement phases and is not changed.
- A game in progress when this ships continues: its open phase is a movement phase, and the reveal opens whatever the gem names.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A phone sends a retreat, build or disband to a phase of another type | Refused, nothing saved: by the seat's own refusal first when the province has no unit that suits the phase ("You have no unit in …", or "No unit of yours is waiting to retreat from …" in a retreat phase), else by the gem's `wrong_phase` sentence (D13) |
| A save for a phase that was revealed meanwhile | The existing 409 page, nothing saved (spec 022) |
| The engine raises while revealing any phase type | The existing failure page; nothing stored, no phase opened |
| A stale order screen picks a build after the host edited the board | The check refuses it with the gem's reason; the page shows the sentence |
| A request for an over game's order, reveal, step-in or edit | A page or redirect to the results with "Game over", never a loop; a write is refused |
| A game whose last phase was revealed by an older build and has no next phase | Treated as over; no winner is shown when the step names none |

## Known limits

- The status "Nothing to do" is read for retreat and adjustment phases only; a movement-phase seat with no unit still reads "Not submitted" as today.
- A host who edits the board in a retreat phase cannot edit dislodged units or standoffs (#47 owns corrections).
- An over game has no way to play on. (Since 1.3.0 the host can end a game by a draw, #50; playing on after a win is still not built.)

## Open Questions

- None. The five product questions are answered (D7 to D11). Gate A confirms D2's "no `retreat_options` wrapper" and D16's two changes to the editor.

## Out of Scope (Future Considerations)

- Host corrections after a reveal (#47), absent players and civil disorder as a table rule (#48), board drift (#49), history, standings, ending a game (#50), accounts (#42 to #44).
- A rendered map, a timeline of phases, and any chat.

## Traceability

| Issue item | Where |
|---|---|
| #46: picker entry for retreats, builds and disbands | Story 2, Story 3 |
| #46: host step-in for these phases | Story 5 (AC-5.2) |
| #46: results | Story 6 |
| #46: the phase sequence from the gem, replacing the hand edits | Story 1, D3 |
| #46: `.adjust-count`, reuse of `.picker`, `.unit-row`, `unit_icon`, and `/styleguide` | D14, Story 8 |
| #135, #144 "Left for #46" lists | D2 |
| The solo victory is detected and shown | Story 7, D11 |
