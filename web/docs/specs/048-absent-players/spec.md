# Feature 048: Handle absent players

**Status:** Approved
**Version:** 0.4.3
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #48 (decision #34, recorded in `docs/architecture.md`)
**Branch:** `web/48-absent-players`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 0.4.3 | 2026-12-01 | Amended by spec 044 (claiming a guest seat, #44). **D7, D9:** a reissue that hands a seat over also ends an account's claim on it (said on the reissue confirmation, not in the host page's note); a claim never moves `held_since`, so it never ends a step-in (AC-4.15). No other change | 
| 0.4.2 | 2026-12-01 | Amended by spec 043 (host accounts, #43). Where this spec says "the host cookie" or "the host link", the host is now the signed-in account that hosts the game (spec 043 D9). No behaviour changes. |
| 0.4.1 | 2026-12-01 | Patch after the implementation review: a step-in into an unheld seat ends when the seat becomes held, so the host cannot read the orders of a player they handed the seat to (D7, AC-4.15). No other change |
| 0.4.0 | 2026-12-01 | Approved at Gate A by the coordinator under the maintainer's delegation, with one change, taken: an unheld seat is **reissuable** (it gets a token and a QR like any seat, and becomes held), so a power the host stepped into can be handed to a latecomer or a returning player later; it is the same reissue path decision #34 names for a stand-in (D7, D9). Consequences: a seat carries `held_since`, the time it first had a token, null while unheld, and "held at the reveal" is read from it and not from `created_at` (D1, D2, FR-2); `reissue_seat!` raises nothing for an unheld seat and sends the status snapshot when it makes a seat held (D3, FR-4); the confirmation copy while joining is open says so (Words); AC-4.9 is replaced and AC-4.14, AC-3.11 and AC-5.3 are added. Open questions 1 and 3 are answered: step-in is allowed while joining is open, and the table-wide "Entered by the host." plus the history row is the announcement |
| 0.3.0 | 2026-12-01 | Changed after the second Fable review (verdict: changes required, 1 blocking, 13 non-blocking, all taken).<br>• **B1:** the unheld confirmation form carries a marker, so a confirmation made under the unheld words cannot become a step-in into a seat a joiner took first (D7, FR-3, AC-4.4, AC-4.5, AC-4.10).<br>• **Non-blocking:** the over-game Seats row, the step-in list's intro and the confirmation's leave sentence are in Words; the invariants of D2 are a source scan (AC-4.13); several unheld seats in one game, the error `reissue_seat!` raises, the part-ordered and rowless host-entered cases, which `{n}` the builds sentence uses, the movement-phase Given of AC-1.5, an enumerated AC-4.11, the board-edit limit and the CHANGELOG entry (AC-6.8) are added |
| 0.2.0 | 2026-12-01 | Changed after the first Fable review (verdict: changes required, 4 blocking, 9 non-blocking, all taken).<br>• **B1:** "sent nothing" now also needs no `submissions` row, so a player who pressed Submit with no orders is never called absent (D1, D2, AC-3.6, AC-3.7).<br>• **B2:** the status list and the reveal screen use one rule, and a power with no units is "Absent" there when unheld; only the results note needs a unit (D1, D3, AC-1.3).<br>• **B3:** "Entered by the host" has its own decision, D8, with wording, place, derivation, and the part-ordered and nothing-entered cases.<br>• **B4:** the two invariants the derivation rests on are stated (D2) and the reissue refusal is in the model as well as the controller (D7, AC-4.9).<br>• **Non-blocking:** joining need not be closed to step into a power nobody holds (D7; the unique index already makes a later join of it "taken"), a copy table gives every sentence exactly (Words), the amended specs are listed in full (AC-6.6), the results reader is its own object beside `PhaseResults` (D6), the race and #47 ACs are restated as testable, and the missing ACs are added |
| 0.1.0 | 2026-12-01 | First draft, for review and Gate A |

## Problem Statement

A table does not always have seven players. A player may not have joined, may have left, or may simply not have sent orders when the host is ready to reveal. The app already reveals such a phase: the gem gives every power's unordered units a hold, disbands a dislodged unit with no order, makes no build nobody ordered, and chooses the disbands a power owes and did not order (`adjudicator/docs/interface.md`, "Adjudication", "Retreats", "Adjustments"; `adjudicator/docs/ruleset.md` 4.E.3 and 4.D.8). But the app says almost nothing about it. A power nobody holds reads "Not submitted" like a player who is only slow, the reveal screen says "no one has joined" in muted text, the results show a hold or a disband with a small note and say nothing at all about a build that was not made, and the host cannot enter orders for a power nobody holds, because step-in (spec 026) needs a seat.

The maintainer decided on 30 November 2026 (#34): civil disorder by the rules' defaults is the base, in every phase type, and the app says so plainly on the reveal screen and in the results; the host's step-in extends to powers nobody holds, and after the reveal the table is shown that the host entered such orders; a stand-in player needs no new code; there is no civil-disorder switch per power. This Issue builds that, and the "absent" seat state (`.seat-status__absent`, with the `absent` glyph from #82).

## Goals

- Say exactly what "absent" means and show it in three places: the status list, the reveal screen and the results (D1 to D6).
- The reveal screen and the results say what the defaults do, in a movement, a retreat and an adjustment phase (D5, D6).
- The host can step into a power nobody holds. It is recorded as step-ins are today, and the table is told after the reveal that the host entered its orders (D7, D8).
- The host page says in a short note how a stand-in player takes a seat and gives it back (D9).
- `.seat-status__absent` is built, on `/styleguide`, and in the design-system catalog (D10).

## Non-Goals

- Any rule of our own for civil disorder: the gem decides what happens. The app words it and never computes it (D11).
- A switch per power or per game to turn civil disorder off or change it (D11).
- New code for a stand-in player (D9).
- Reopening a revealed phase (#47), board drift (#49), game history (#50), accounts (#42 to #44).
- Handing a power that has no seat at all to a player after joining closed: it has no seat to reissue until the host steps into it (Known limits).
- A new rule for eliminated powers (Known limits).

## Users and Context

- **The host** runs the table on a phone. They see who is waiting before they reveal, and sometimes decide a power nobody holds should still be ordered.
- **A player** at the table reads the results and wants to know why a power's units did what they did, and whether a person chose it.
- **Context.** Everything here is told to people sitting at the same table. "Absent" says nothing secret; it says whether someone holds a power and whether it sent orders. Orders stay secret until the reveal, as in specs 022 and 024.

## Decisions

**D1. The words.**
- A power is **held** when a phone holds its seat. It is **unheld** when no seat exists for it or its seat is an *unheld seat*: one with no `held_since` and no token (D7). A seat is *held at a time* when its `held_since` is at or before that time. Whether joining is open does not change this.
- A power is **waited for** in a phase when spec 046's `Duties` does not call it idle: every movement-phase power, and a retreat or adjustment power with something to order. This is the existing rule of the status list and the reveal screen (spec 024, spec 046 D7) and is not changed.
- A power is **expected** in a phase when it is waited for and, in a movement phase, has at least one unit. Only the results note (D6) needs "expected", so that a power with no units is never told it was in civil disorder.
- A power was **absent in the result** when it was expected, had no `submissions` row for the phase, and its stored result has no outcome whose `submitted` flag is true. Two kinds: **nobody held it** (unheld at the reveal) and **sent nothing** (held at the reveal).
- A player who pressed Submit with no orders (a deliberate all-hold, an accepted disband, a waived build) has a submission, so is not absent. A held seat that saved some orders and did not press Submit has submitted outcomes, because the reveal carries out every seat's saved orders (spec 022 FR-7), so it is not absent either.

**D2. How the app tells the two kinds apart, and what it reads.** The kind is read when a page is drawn, from stored facts: no seat, an unheld seat, or a seat whose `held_since` is after the phase's `revealed_at` means *nobody held it* (a player who joined or was handed the seat later did not hold it at the reveal); a seat held at the reveal means *sent nothing*. The submission is read from the `submissions` table, which survives a reveal, and the outcomes from the stored result. Nothing new is stored about absence. Three invariants make this true and are tested (AC-4.13): no seat is ever deleted; `held_since` is set once, at the moment the seat first has a token, and never changed or cleared; and only `Game.start!`, `Game#take_seat!` and `Game#reissue_seat!` write a token or `held_since`, the unheld seat being made with neither.

**D3. The status list** (spec 024). One rule orders a row's state: "Nothing to do" when the power is idle (spec 046 D7); else "Submitted" when it has a submission; else **"Absent"** when it is unheld; else "Not submitted". "Absent" has the `absent` glyph directly before the word and the class `.seat-status__absent` on the state. So a power nobody holds is "Absent" in every phase it is waited for, including a movement power with no units (it is waited for today). A held seat that has not submitted stays "Not submitted" until the reveal: the app does not call a person absent while they can still send. A join, and a reissue that makes an unheld seat held, each make an unheld power held, so each is one more reason to send the status snapshot (spec 024 D3).

**D4. What "absent" carries.** The word and glyph carry the whole meaning; colour is never the only signal (decision 45). The state is a function of whether anyone holds the power and whether it has submitted, and of nothing in any order.

**D5. The reveal screen** (spec 022, spec 046 AC-4.6). For each waited-for power that has not submitted, the list says which kind it is: an unheld power reads **"Absent: nobody holds it"** (with " (the host stepped in)" when a step-in into it was recorded for this phase), a held one reads **"Not submitted"**. Under the list, one plain sentence says that a power that sends nothing is in civil disorder and follows the rules' defaults, then the existing line for the phase type (`unordered_closing`, unchanged), which says in a movement phase that unordered units hold, in a retreat phase that dislodged units are disbanded, and in an adjustment phase that builds not ordered are not made and disbands not ordered are made for the power. When nothing is pending, the screen says what it said before and adds nothing.

**D6. The results**, in every place a phase's results are drawn (seat results, host results, the seat page's and host page's latest results). A new reader beside `PhaseResults` (which stays hash-only, spec 025 FR-1 and spec 046 D12) reads `Duties` over the stored starting position, the seats and the submissions, and tells the results partials, for each power, its note. For each power **absent in the result** the group opens with one plain note in muted text: who (*Nobody held {Power}.* or *{Power} sent no orders.*), then what the defaults did in that phase type (see Words). A power with no rows (an absent power owed builds has none) still gets its group, so the note is not lost. Rows keep the spec 025 and 046 notes. The counts are read from the stored starting position, not from any current state.

**D7. Step-in for a power nobody holds** (spec 026). The host's list of seats to step into also lists powers nobody holds, whether joining is open or closed, except the host's own. The route, the confirmation page, the 30-minute record, the cookie and the leave button are those of spec 026. The confirmation page for an unheld power carries a hidden field, `unheld=1`, that says which words the host read. The first confirmed step-in into an unheld power makes the **unheld seat** (below) in the same transaction as the step-in record; nothing writes at the confirmation page (a GET). Because the unique index on a game's seats makes a power with a seat "taken", a power the host has stepped into can no longer be joined by the join link, and the host can hand it to a player later with Reissue; the confirmation page says so when it will be the first step-in and joining is open. At confirmation the seat is looked up inside the transaction, and then:
- a held seat with the marker (a joiner took it first) writes nothing and redirects to that seat's confirmation page with the banner "Someone took that seat. Confirm again.";
- an unheld seat or no seat, with the marker, steps in (a second step-in finds the same seat);
- a request without the marker for an unheld seat or no seat writes nothing and redirects to the unheld confirmation page (a stale or forged form never writes under the wrong words);
- a held seat without the marker is spec 026 exactly.

An unheld seat can be reissued like any seat: the Reissue page, `Game#reissue_seat!` and the QR page work for it, and the reissue gives it a token and sets `held_since`, so the seat is held from then on. As for any seat, a reissue deletes the seat's saved orders and submission for the open phase (here, the orders the host entered) and is recorded. A step-in recorded before a seat became held is no longer active once it is held (its row stays as the record): the host cannot read a player's orders through a step-in made while nobody held the seat, and the owner's notice ("The host entered your orders") lists only step-ins made at or after the seat became held. The Reissue confirmation for an unheld seat says that nobody holds the seat and that the orders the host entered for this phase are deleted.

**D8. "Entered by the host" after the reveal.** A power that was *unheld at the reveal* and has a `submissions` row or an outcome with `submitted` true was ordered by the host, because nobody else could. Its group in the results opens with **"Entered by the host."** and carries no absent note (it is not absent by D1). That holds whether the power was ordered in part (orders saved and not submitted, whose outcomes are submitted) or in full, and when the host submitted with no orders at all, in which case the group may have no rows (a power owed builds that the host chose not to make) and is still drawn. A group with no rows sorts where the power's order in `reading_groups` puts it: after the groups that hold a dislodged unit, in the gem's order. A power the host stepped into and entered nothing for, and did not submit, is absent: *Nobody held {Power}.* A power that is held shows neither note for a step-in; spec 026's owner notice is unchanged.

**D9. Stand-in player: no new code.** The host reissues the seat to the stand-in; when the player returns, the host reissues it back (spec 022 D9, spec 026 D10). It is also how a seat the host stepped into is handed to a player (D7). The host page, under the list of seats, has a short note that says so and says what a reissue does (it deletes the seat's saved orders for the open phase). A reissue also ends an account's claim on the seat (spec 044 D7); the host page's note does not say so, and the reissue confirmation does.

**D10. The component.** `.seat-status__absent` is added to the catalog in `docs/design-system.md`, built in `components.css` with the fewest bytes the cap allows (it may be markup only, if no rule is needed), and shown in `/styleguide`'s status list sample. The `absent` glyph is drawn by `shared/_seat_status` and by `/styleguide` and by no other file; spec 082 AC-4.3 and AC-5.5 are amended. The reveal screen and the results use words alone.

**D11. The rules.** Civil disorder is the gem's: the app asks `RulesEngine` to adjudicate every phase from the stored orders, including an adjustment phase nobody ordered in, and reads counts through `RulesEngine.adjustment_counts` (and what `Duties` already reads). No gem change is needed: the gem does every default listed in #34. There is no setting for it, and no route or form field that turns civil disorder off or changes it.

**D12. Secrecy.** No new route and no new order data. The status list, the reveal screen and the results show only whether a power is held, waited for, submitted, and what the stored result says; the specs 022 and 024 secrecy sweeps stay green with the new words.

**D13. Reopening a phase (#47).** A result is read when the page is drawn, so a reopened and revealed-again phase shows notes from its new stored result and its submissions. This spec adds nothing that #47 has to keep in step.

**The unheld seat.** `seats.token_digest` may be null. A seat with a null digest is unheld: it holds the orders the host enters and has no token, so no cookie or link can sign into it (`seat_for` skips it, and a null never matches). It counts as a seat for the saved-order, submission and step-in tables and for the unique index; it is *not held* for every listing (the host page's Seats list says "Nobody holds this seat", the reissue pages, the resume list). The `Status` of a seat's row gains an `absent` flag.

## Words

Exact text of every new sentence, so a spec can assert it. `{Power}` is the power's name; "the engine" is the rules engine.

| Where | Text |
|---|---|
| Status list state | `Absent` |
| Reveal list, unheld | `Absent: nobody holds it` / `Absent: nobody holds it (the host stepped in)` |
| Reveal list, held | `Not submitted` |
| Reveal sentence | `A power that sends nothing is in civil disorder: the rules' defaults apply to it.` then the line `unordered_closing` returns |
| Results, who | `Nobody held {Power}.` / `{Power} sent no orders.` / `Entered by the host.` |
| Results, movement | `Civil disorder: its units held.` |
| Results, retreat | `Civil disorder: its dislodged units were disbanded.` |
| Results, builds due | `Civil disorder: it was owed {n} builds, and none were made.` (`1 build`); `{n}` is `Duties#builds_due`, what the power is entitled to, not the count capped by free home centers |
| Results, disbands due | `Civil disorder: it owed {n} disbands, and the engine chose which units to remove.` (`1 disband`) |
| Host page, Seats list | `Open` for a power with no seat while joining is open; `Nobody holds this seat` for any other unheld power, as a Reissue link when the seat exists (an unheld seat) and as plain text when it has none |
| Host page, stand-in note | `A player who can't come can be replaced by a stand-in: reissue their seat to the stand-in, and reissue it again to the player when they return. A reissue deletes the seat's saved orders for this phase.` |
| Step-in list row | `Step in` with the muted text `nobody holds it` |
| Step-in list intro, when it has an unheld row | `Enter orders for a player who can't, or for a power nobody holds. It is recorded. A player is told; the table is told after the reveal when nobody holds the power.` |
| Step-in confirmation, unheld | `Nobody holds {Power}. You will be able to see and change its orders for {phase}. This is recorded in the game, and the table is told after the reveal that you entered them.` plus the leave sentence of spec 026 unchanged (`It ends when you tap Leave, when you reveal the phase, or after 30 minutes.`) and, only when no seat exists yet and joining is open, `Nobody can take this seat by the join link once you step in. You can hand it to a player later with Reissue.` |
| Reissue confirmation, unheld seat | `Nobody holds this seat. The orders you entered for this phase are deleted with the reissue. Show the new QR code to the player who takes it.` (the held seat's text is unchanged) |
| Banner after a lost race (a flash) | `Someone took that seat. Confirm again.` |
| Step-in bar, unheld | `Acting as {Power}, which nobody holds. What you save here is entered by the host.` |

## User Stories

### Story 1: The status list says a power is absent (the first test)

As a player or the host, I want a power nobody holds to read "Absent", so I stop waiting for it.

- [ ] **AC-1.1** Given a game where France is unheld in a movement phase When any seat's page or the host page is drawn Then France's row says "Absent" with the `absent` glyph directly before the word and the class `seat-status__absent`, and a held seat that has not submitted still says "Not submitted"
- [ ] **AC-1.2** Given an unheld power in a retreat or adjustment phase that has nothing to order When the status list is drawn Then its row says "Nothing to do" with no glyph, not "Absent"
- [ ] **AC-1.3** Given an unheld power in a movement phase that has no units When the status list is drawn Then its row says "Absent", as every waited-for unheld power does (D3)
- [ ] **AC-1.4** Given an unheld seat whose orders the host entered and submitted (D7) When the status list is drawn Then its row says "Submitted"
- [ ] **AC-1.5** Given a subscribed page in a movement phase When a player takes an unheld power's seat Then one status snapshot is sent and the row now says "Not submitted"; and Given the cable call fails Then the join still succeeds (spec 024 D7)
- [ ] **AC-1.6** Given the status stream's payload and the catch-up When their rows are decoded Then every state is one of "Absent", "Submitted", "Not submitted" and "Nothing to do", the state span has at most a glyph child and the glyph is `absent` only on an "Absent" row, and no order, count or digit is in any row

### Story 2: The reveal screen says what the defaults will do (every phase type)

- [ ] **AC-2.1** Given a movement phase with an unheld power and a held seat that has not submitted When the host opens the reveal screen Then the first is listed as `Absent: nobody holds it`, the second as `Not submitted`, and the screen shows the reveal sentence and `Their unordered units will hold.`
- [ ] **AC-2.2** Given a retreat phase with the same two (each with a dislodged unit that can retreat) When the reveal screen is drawn Then it shows the reveal sentence and `Their dislodged units will be disbanded.`
- [ ] **AC-2.3** Given an adjustment phase with the same two (each owed builds or disbands) When the reveal screen is drawn Then it shows the reveal sentence and `Builds they haven't ordered are not made, and disbands they haven't ordered are made for them.`
- [ ] **AC-2.4** Given every waited-for power has submitted, or no power has anything to order When the reveal screen is drawn Then it says `Every power has submitted.` or `No power has anything to order in this phase.` and has no reveal sentence
- [ ] **AC-2.5** Given an unheld power the host stepped into When the reveal screen is drawn and it has not submitted Then its row ends `(the host stepped in)`; and without a step-in it does not
- [ ] **AC-2.6** Given a reveal screen's stranger and over-game requests When they are made Then the answers are unchanged

### Story 3: The results say what civil disorder did (every phase type)

- [ ] **AC-3.1** Given a revealed movement phase in which an unheld power's units held by default When its results are drawn on the seat, host and latest-results surfaces Then that power's group opens with `Nobody held {Power}.` and `Civil disorder: its units held.`
- [ ] **AC-3.2** Given a revealed movement phase in which a held seat had no submission and no order When its results are drawn Then the group says `{Power} sent no orders.` and the same civil-disorder sentence
- [ ] **AC-3.3** Given a revealed retreat phase with an absent power's dislodged unit When its results are drawn Then the group says `Civil disorder: its dislodged units were disbanded.` and its row keeps "Removed (no order given)"
- [ ] **AC-3.4** Given a revealed adjustment phase in which an absent power was owed 2 builds When its results are drawn Then it has a group with no rows and the note `Civil disorder: it was owed 2 builds, and none were made.`, and a power owed 1 build reads `1 build`
- [ ] **AC-3.5** Given a revealed adjustment phase in which an absent power owed 2 disbands When its results are drawn Then its group says `Civil disorder: it owed 2 disbands, and the engine chose which units to remove.` and its rows are the engine's disbands, each with its existing note
- [ ] **AC-3.6** Given a held seat that pressed Submit with no orders (all holds, accepted disbands, or no build) When the results are drawn Then it has no absent note
- [ ] **AC-3.7** Given a held seat that saved orders and did not submit, and a power that was not expected (no units in a movement phase; nothing to order in a retreat or adjustment phase) When the results are drawn Then neither has an absent note
- [ ] **AC-3.8** Given a power that was unheld at the reveal and was taken by a player afterwards (a join, or a reissue of an unheld seat) When the old results are drawn Then the note still says `Nobody held {Power}.`
- [ ] **AC-3.9** Given a phase whose stored adjudication is replaced in the test (as #47 will) When its results are drawn Then the notes follow the new stored result
- [ ] **AC-3.10** Given a revealed phase in which no power was absent When its results are drawn Then no note is drawn and the markup is as spec 025 and 046 left it
- [ ] **AC-3.11** Given a phase in which the host entered orders for an unheld power, and the seat was reissued to a player afterwards When that phase's results are drawn Then the group still opens with `Entered by the host.`

### Story 4: The host steps into a power nobody holds

- [ ] **AC-4.1** Given France is unheld, joining open or closed When the host opens the host page Then the step-in list has France with `nobody holds it`, and the host's own seat is not in it
- [ ] **AC-4.2** Given France is unheld When the host opens France's confirmation page Then it writes nothing, shows the unheld text, shows the joining sentence only while joining is open, and has the same Confirm and Cancel as a held seat's
- [ ] **AC-4.3** Given the host confirms with the marker When the request completes Then one seat with no token and one step-in row exist for France, a second power of the same game can also have an unheld seat (the unique index allows several nulls), the host is on France's orders page, and the bar reads `Acting as France, which nobody holds. What you save here is entered by the host.`
- [ ] **AC-4.4** Given a second confirmation with the marker for the same power in the same phase When it is made Then the existing unheld seat is used and there is one seat and two step-in rows; and Given the insert of the seat raises a uniqueness error because another request made it first Then the existing seat is found and the rule of D7 applies to it
- [ ] **AC-4.5** Given a joiner took France's seat after the host's confirmation page was drawn When the host confirms with the marker Then no step-in row is written and the host is redirected to France's step-in confirmation page with `Someone took that seat. Confirm again.`; and Given a confirmation without the marker for a power with no seat or an unheld seat Then nothing is written and the host is redirected to the unheld confirmation page
- [ ] **AC-4.6** Given France has an unheld seat and joining is open When the join page and a join request for France are made Then France is not offered, and the request is the "taken" refusal
- [ ] **AC-4.7** Given the host saves and submits orders inside the step-in When they leave Then France's status is "Submitted" and the host page's history has a "stepped in" row for France; and Given the host submits with no orders Then France's results later say `Entered by the host.`
- [ ] **AC-4.8** Given France has an unheld seat and the host stepped in, saved a legal order, and did not submit, and the phase is revealed When results are drawn Then France's group opens with `Entered by the host.` and has no absent note (D8); and Given the host saved nothing and did not submit Then it opens with `Nobody held France.`; and Given France was owed builds and the host submitted with none Then France's group is drawn with no rows, with `Entered by the host.`
- [ ] **AC-4.9** Given an unheld seat with orders the host entered When the host reissues it Then it has a token and `held_since`, its saved orders and submission for the open phase are gone, a reissue row is written, the QR page shows the new code, the status snapshot is sent, and the power's row reads "Not submitted"; and Given the Reissue confirmation page for it Then it has the unheld copy
- [ ] **AC-4.10** Given a held seat When the host steps in Then everything is as in spec 026, including the owner's notice and the confirmation page's words
- [ ] **AC-4.11** Given an unheld seat When the seat link is requested with a blank token and with no token, a seat cookie is forged, another seat's token is presented, and a step-in cookie is sent without the host cookie Then none makes the seat the visitor's own
- [ ] **AC-4.12** Given the host's own power, a power that does not exist, a revealed phase or an over game When a step-in is requested Then the answer is as spec 026 and 046 give it today (the stranger response, the "already revealed" redirect, the game-over answer), and nothing is written
- [ ] **AC-4.13** Given the app's sources When they are scanned (in the style of `seat_write_scan_spec.rb`) Then `token_digest` and `held_since` are written only by `Game.start!`, `Game#take_seat!` and `Game#reissue_seat!` (and the migration's backfill), no code clears them, and no code deletes a seat
- [ ] **AC-4.14** Given a seat that was reissued from unheld to held When it is reissued again Then it behaves as any held seat: the status snapshot is sent only if a submission was removed
- [ ] **AC-4.15** Given the host stepped into an unheld seat and then reissued it to a player When the host opens the step-in's orders page, or any page, within the 30 minutes Then no step-in bar is drawn, the orders page is the stranger response, and the player's seat page has no "The host entered your orders" notice for that earlier step-in

### Story 5: The stand-in note, and no switch

- [ ] **AC-5.1** Given the host page in an open phase When it is drawn Then, under the Seats list, the stand-in note's exact text is shown; it is not drawn in an over game
- [ ] **AC-5.2** Given an unheld power When the Seats list is drawn Then the row says `Open` (no seat, joining open) or `Nobody holds this seat` (any other unheld power), with a Reissue link for an unheld seat and none for a power with no seat, in an open phase; and in an over game it says `Nobody holds this seat` or `Open` with no link (a held seat says "Seated" as before)
- [ ] **AC-5.3** Given the host page when joining is closed and a power has no seat When the page is drawn Then the row says `Nobody holds this seat` as plain text, and it is not in the Reissue list; and the step-in list offers it

### Story 6: The component, the boundary and the documents

- [ ] **AC-6.1** Given `/styleguide` When it is drawn Then the status list sample has an "Absent" row with the glyph and `.seat-status__absent`, and the stylesheet total and the style guide's weight limit in `stylesheet_rules_spec.rb` hold
- [ ] **AC-6.2** Given `docs/design-system.md` When it is read Then the catalog row for `.seat-status__absent` says built by #48 and the glyph table says where `absent` is drawn
- [ ] **AC-6.3** Given the views, partials and helpers When their sources are scanned Then `glyph` is called with `absent` only by `shared/_seat_status` and the style guide
- [ ] **AC-6.4** Given the rules-engine boundary spec and the results boundary spec When they run Then they pass: nothing outside `RulesEngine` names the gem, and `PhaseResults` still reads hash forms only
- [ ] **AC-6.5** Given the route classification and the order-secrecy sweeps When they run Then they pass with no new route and only wording changes in the `why` of the pages this Issue changes
- [ ] **AC-6.6** Given the specs this Issue amends When they are read Then each has a changelog row naming this Issue and what it changed, and `spec_amendments_spec.rb` checks them: 021 (the seat's token is nullable), 022 (the "no one has joined" wording, AC-1.2 and AC-4.13), 024 (the status list's states), 025 (the results' notes), 026 (a step-in into a power nobody holds; AC-1.5), 046 (AC-5.1, Known limits) and 082 (AC-4.3 and AC-5.5: `absent` is now drawn)
- [ ] **AC-6.7** Given a 360-pixel viewport in a real browser When the status list with an "Absent" row, the reveal screen with both kinds, the results with notes and a host-entered group, and the host page's step-in list and note are drawn Then none scrolls sideways and each tap target is at least 44 pixels

- [ ] **AC-6.8** Given `web/CHANGELOG.md` When it is read Then its "Unreleased" section has this Issue's entry, in its own lines

## Functional Requirements

### FR-1: Reading absence
`Seat` has a held test (a token is present). One object answers, for a phase and a power, whether it is waited for, expected, held at the reveal, submitted, and absent in the result, from `Duties`, the seats, the submissions and the stored result (D1, D2). Pages and the status list use it and no view repeats the rule.

### FR-2: The unheld seat
A migration lets `seats.token_digest` be null, adds `seats.held_since` (a time, null while unheld) and backfills it with `created_at` for every existing seat, which is when each was joined. Places that must treat an unheld seat as not held: `Phase#seat_statuses` and `#pending` (the `seated` test), the host page's Seats list and step-in list, the reissue controller and `Game#reissue_seat!` (which now accepts an unheld seat, sets `held_since` when it first gives it a token, and sends the snapshot when it made a held seat),  `Game#seat_for`, the resume list, and the join page's "taken" list (which still lists it as taken, D7). Places that are unchanged and tested: `Seat#save_orders!`'s Stale check, `Phase#reveal!`'s order join, `Game#host_seat`, `Game#edit_position!`.

### FR-3: Step-in
The step-in controller finds a seat or, for an unheld power, makes it at confirmation (D7). The bar, the confirmation text and its marker, the list row and intro, and the owner's notice (none for an unheld seat) are written for both cases (Words).

### FR-4: The broadcast
`Game#take_seat!` sends the status snapshot after its transaction, and `Game#reissue_seat!` sends it when it removed a submission or made an unheld seat held (D3), rescuing as the other broadcasts do. `status_broadcast_scan_spec.rb` is updated for the new call site.

### FR-5: Words
Every sentence is in the app's own words with no rulebook text; rule numbers are cited only in this spec and the amended ones.

## Non-Functional Requirements

### Security
- Everything the new words show is already known at the table. Nothing about an order, a count of orders or another power's state is added to a page that did not show it, and the secrecy sweeps prove it.
- An unheld seat has no token, so it cannot be signed into (AC-4.11). A step-in into it is recorded exactly as a held seat's.

### Reliability
- The seat and its step-in record are one transaction; a failure leaves neither. A status broadcast that fails never fails a join.

### Accessibility and layout
- The state is the word, with the glyph decorative (spec 082). Notes are body text in the page's order. Targets and widths hold at 360 pixels (AC-6.7).

### Performance
- A results page makes the same handful of engine calls `Duties` makes (the adjustment counts, the legal orders and builds), once per page, and one query each for the seats and submissions.

## Error Scenarios

| Scenario | Behavior |
|---|---|
| Step in to the host's own power, or a power that does not exist | The stranger response, as today |
| A joiner takes the seat before the host confirms | No write; redirect to the held seat's confirmation with the sentence in AC-4.5 |
| Step in after the phase was revealed | The existing "already revealed" redirect |
| Step in to an over game | The existing game-over answer |
| Reissue of an unheld seat | As any reissue: it works (D7) |
| Join a power that has an unheld seat | The existing "taken" refusal |
| Results of a phase with no absent power | No note, no change from spec 025 and 046 |

## Known limits

- A power with no units in a movement phase (an eliminated one) is waited for, as before: the status list and the reveal screen list it ("Absent" if unheld, "Not submitted" if held); the results never note it (D1).
- A held seat that sent nothing is "Absent" in the results only. The status list never calls a person absent while they can still send (D3).
- Before the reveal nobody is told that the host is ordering a power nobody holds; the table sees its row turn "Submitted" and is told at the reveal (D8).
- A step-in into an unheld seat while joining is open makes the power unjoinable by the join link (D7); the confirmation says so, and Reissue hands it to a player.
- A power with no seat at all cannot be reissued, so after joining is closed it is handed to a player only after the host has stepped into it once (D7). A later Issue may make that one step.
- A board edit that moves units clears every seat's orders and submissions (spec 027 D3), so a player who had submitted all holds reads as "sent no orders" if they do not submit again before the reveal. The position notice (spec 027) tells them the edit happened.

## Open Questions

- None. The three questions of 0.3.0 were answered at Gate A (see the 0.4.0 row); the stylesheet assumes #161's 34 KB cap and is rechecked when main moves.

## Out of Scope (Future Considerations)

- Reopening a phase (#47), board drift (#49), history and standings (#50), accounts (#42 to #44).
- Handing a power with no seat to a player after joining closed, without a step-in first.
- A table-level or per-power civil-disorder rule other than the gem's defaults.

## Traceability

| Decision #34 point | Where |
|---|---|
| Civil disorder by default, said on the reveal screen and in the results, in every phase type | D5, D6, Stories 2 and 3 |
| Host step-in for a power nobody holds, recorded and announced; shown as entered by the host after the reveal | D7, D8, Story 4 |
| Stand-in player: no new code, a host help note | D9, Story 5 |
| No civil-disorder switch | D11 |
| Issue: `.seat-status__absent`, the `absent` glyph, `/styleguide` | D3, D10, Story 6 |
