# Feature 048: Handle absent players

**Status:** Draft
**Version:** 0.1.0
**Created:** 2026-12-01
**Last Updated:** 2026-12-01
**Issue:** #48 (decision #34, recorded in `docs/architecture.md`)
**Branch:** `web/48-absent-players`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 0.1.0 | 2026-12-01 | First draft, for review and Gate A |

## Problem Statement

A table does not always have seven players. A player may not have joined, may have left, or may simply not have sent orders when the host is ready to reveal. The app already reveals such a phase: the gem gives every power's unordered units a hold, disbands a dislodged unit with no order, makes no build nobody ordered, and chooses the disbands a power owes and did not order (`adjudicator/docs/interface.md`, "Adjudication", "Retreats", "Adjustments"; `adjudicator/docs/ruleset.md` 4.E.3 and 4.D.8). But the app says almost nothing about it. A power nobody holds reads "Not submitted" like a player who is only slow, the reveal screen says "no one has joined" in muted text, the results show a hold or a disband with a small note and say nothing at all about a build that was not made, and the host cannot enter orders for a power nobody holds, because step-in (spec 026) needs a seat.

The maintainer decided on 30 November 2026 (#34): civil disorder by the rules' defaults is the base, in every phase type, and the app says so plainly on the reveal screen and in the results; the host's step-in extends to powers nobody holds, and after the reveal the table is shown that the host entered such orders; a stand-in player needs no new code; there is no civil-disorder switch per power. This Issue builds that, and the "absent" seat state (`.seat-status__absent`, with the `absent` glyph from #82).

## Goals

- Say exactly what "absent" means and show it in three places: the status list, the reveal screen and the results (D1 to D6).
- The reveal screen and the results say what the defaults do, in a movement, a retreat and an adjustment phase (D5, D6).
- The host can step into a power nobody holds, once joining is closed. It is recorded and announced as step-ins are today, and the table is told after the reveal that the host entered those orders (D7, D8).
- The host page says in a short note how a stand-in player takes a seat and gives it back (D9).
- `.seat-status__absent` is built, on `/styleguide`, and in the design-system catalog (D10).

## Non-Goals

- Any rule of our own for civil disorder: the gem decides what happens. The app words it and never computes it (D11).
- A switch per power or per game to turn civil disorder off or change it (D11).
- New code for a stand-in player (D9).
- Reopening a revealed phase (#47), board drift (#49), game history (#50), accounts (#42 to #44).
- Handing a power nobody holds to a new player through a reissue. A reissue is for a held seat (D7).
- A new rule for eliminated powers (Known limits).

## Users and Context

- **The host** runs the table on a phone. They see who is waiting before they reveal, and sometimes decide a power nobody holds should still be ordered.
- **A player** at the table reads the results and wants to know why a power's units did what they did, and whether a person chose it.
- **Context.** Everything here is told to people sitting at the same table. "Absent" says nothing secret; it says whether someone holds a power and whether it sent orders. Orders stay secret until the reveal, as in specs 022 and 024.

## Decisions

**D1. The words.**
- A power is **held** when a phone holds its seat. It is **unheld** when no seat exists for it, or its seat is an *unheld seat* (D8). Whether joining is open does not change this.
- A power is **expected** in a phase when it has something to order: in a retreat or adjustment phase, when `Duties` says so (spec 046 D4); in a movement phase, when it has at least one unit. A power that is not expected can neither be absent nor wait for anyone.
- Two kinds of absence: **nobody holds it** (unheld), and **sent nothing** (held, but nothing it sent was an order by the reveal). A held seat that has saved some orders and not pressed Submit is not absent in the status list (it may still submit), and is not absent in the results either, because the reveal adjudicates every seat's saved orders, submitted or not (spec 022 FR-7).

**D2. How the app tells the two kinds apart.** Unheld is read from seats: no seat, a seat with no token, or a seat made after the phase was revealed (a player who joined later did not hold it at the reveal). Sent nothing is read from the phase's stored result: an expected power with no outcome whose `submitted` flag is true. Both are read each time a page is drawn, from stored facts; nothing new is stored about absence, so a result that is stored again (#47) is read again.

**D3. The status list** (spec 024). The state of an expected unheld power that is not submitted is **"Absent"**, with the `absent` glyph before the word and the class `.seat-status__absent` on the state. The order of states for one row is: "Nothing to do" (not expected in a retreat or adjustment phase), "Submitted" (the host entered and submitted orders for it, D7), "Absent" (unheld), "Not submitted". A held seat that has not submitted stays "Not submitted" until the reveal: the app does not call a person absent while they can still send. A join, which makes an unheld power held, is one more reason to send the status snapshot (spec 024 D3).

**D4. What "absent" carries.** The word and glyph carry the whole meaning; colour is never the only signal (decision 45). The state is a function of whether anyone holds the power and whether it has submitted, and of nothing in any order.

**D5. The reveal screen** (spec 022, spec 046 AC-4.6). For each power that has something to order and has not submitted, the list says which kind it is: **"Absent: nobody holds it"** for an unheld power, **"Not submitted"** for a held one. Under the list, one plain sentence says that a power that sends nothing is in civil disorder and follows the rules' defaults, then the existing line for the phase type (`unordered_closing`, unchanged): units hold in a movement phase; dislodged units are disbanded in a retreat phase; builds not ordered are not made and disbands not ordered are made for the power in an adjustment phase. "Made for the power" is "chosen by the engine" in the new sentence's own words and is not repeated. When nothing is pending, nothing is added.

**D6. The results**, in every place a phase's results are drawn (seat results, host results, the seat page's and host page's latest results). For each power that was **absent in the result** (expected, no submitted outcome, D1, D2), the power's group opens with one plain note in muted text, saying which kind and what the defaults did in that phase type:
- *Nobody held {Power}.* or *{Power} sent no orders.*, then
- movement: *Civil disorder: its units held.*
- retreat: *Civil disorder: its dislodged units were disbanded.*
- adjustment, builds due: *Civil disorder: it was owed {n} builds, and none were made.* (the singular is "1 build")
- adjustment, disbands due: *Civil disorder: it owed {n} disbands, and the engine chose which units to remove.*

A power with no rows (an absent power owed builds has none) still gets its group, so the note is not lost. Rows keep the spec 025 and 046 notes ("No valid order, so it held", "Removed (no order given)"). The counts are read from the stored starting position, not recomputed from any current state.

**D7. Step-in for a power nobody holds** (spec 026). The host's list of seats to step into also lists powers nobody holds, **once joining is closed**. While joining is open, a power nobody holds is not offered and the list says to close joining first: otherwise a player could take the seat in the middle of the host's step-in. The route, the confirmation page, the 30-minute record, the cookie and the leave button are those of spec 026, with the seat found in the way D8 says. The host's own power is never in the list. A reissue stays a held-seat action: the Reissue page and the reissue itself answer the stranger response for an unheld seat. The confirmation page and the bar tell the host that nobody holds the power and that the table is told after the reveal that the host entered its orders; they do not say that anyone is told now.

**D8. The unheld seat.** An unheld power's orders are saved against a seat like any other, so the first confirmed step-in into it makes a seat for it in the same transaction as the step-in record, with no token. A seat with no token never matches a token. Two requests that race for the first step-in make one seat; the second finds it. Nothing writes at the confirmation page (a GET), only at the confirmation (a POST).

**D9. Stand-in player: no new code.** The host reissues the seat to the stand-in; when the player returns, the host reissues it back (spec 022 D9, spec 026 D10). The host page, under the list of seats, has a short note in the app's own words that says so and says what a reissue does (it deletes the seat's saved orders for the open phase).

**D10. The component.** `.seat-status__absent` is added to the catalog in `docs/design-system.md`, built in `components.css` with the fewest bytes the cap allows, and shown in `/styleguide` in the status list sample. The `absent` glyph is drawn by `shared/_seat_status` and by `/styleguide` and by no other file; spec 082 AC-4.3 and AC-5.5 are amended to say so. The results notes and the reveal screen use words alone.

**D11. The rules.** Civil disorder is the gem's: the app asks `RulesEngine` to adjudicate every phase from the stored orders, including an adjustment phase nobody ordered in (spec 046), and reads counts through `RulesEngine.adjustment_counts`. No gem change is needed: the gem already does every default listed in #34. There is no setting for it.

**D12. Secrecy.** No new route and no new order data on any page. The status list, the reveal screen and the results show only whether a power is held, whether it is expected, and whether it submitted; the spec 024 payload spec and the spec 022 secrecy sweeps stay green with "Absent" added to the words they allow.

**D13. Reopening a phase (#47).** A result is read when the page is drawn (D2, D6), so a reopened and revealed-again phase shows notes computed from its new stored result. This spec adds nothing that #47 has to keep in step.

## User Stories

### Story 1: The status list says a power is absent (the first test)

As a player or the host, I want a power nobody holds to read "Absent", so I stop waiting for it.

- [ ] **AC-1.1** Given a game where France is unheld in a movement phase When any seat's page or the host page is drawn Then France's row says "Absent" with the `absent` glyph directly before the word and the class `seat-status__absent`, and a held seat that has not submitted still says "Not submitted"
- [ ] **AC-1.2** Given an unheld power in a retreat or adjustment phase that has nothing to order When the status list is drawn Then its row says "Nothing to do" with no glyph, not "Absent"
- [ ] **AC-1.3** Given an unheld power in a movement phase that has no units When the status list is drawn Then its row says "Not submitted", as before (Known limits)
- [ ] **AC-1.4** Given an unheld seat whose orders the host entered and submitted (D7) When the status list is drawn Then its row says "Submitted"
- [ ] **AC-1.5** Given a subscribed page When a player takes an unheld power's seat Then one status snapshot is sent and the row now says "Not submitted"
- [ ] **AC-1.6** Given the status stream's payload and the catch-up When their rows are decoded Then the states allowed are "Absent", "Submitted", "Not submitted" and "Nothing to do", the glyph is the only child of the state span, and no order, count or digit is in any row

### Story 2: The reveal screen says what the defaults will do (every phase type)

- [ ] **AC-2.1** Given a movement phase with an unheld power and a held seat that has not submitted When the host opens the reveal screen Then the first is listed as "Absent: nobody holds it", the second as "Not submitted", and the screen says that a power that sends nothing is in civil disorder and that its unordered units will hold
- [ ] **AC-2.2** Given a retreat phase with the same two When the reveal screen is drawn Then it says the same sentence and that their dislodged units will be disbanded
- [ ] **AC-2.3** Given an adjustment phase with the same two (each owed builds or disbands) When the reveal screen is drawn Then it says the same sentence and that builds not ordered are not made and disbands not ordered are made for them
- [ ] **AC-2.4** Given every expected power has submitted, or no power has anything to order When the reveal screen is drawn Then it says what it said before this Issue and adds no civil-disorder sentence
- [ ] **AC-2.5** Given the reveal screen's stranger and over-game answers When they are requested Then they are unchanged

### Story 3: The results say what civil disorder did (every phase type)

- [ ] **AC-3.1** Given a revealed movement phase in which an unheld power's units held by default When its results are drawn on the seat, host and latest-results surfaces Then that power's group opens with "Nobody held {Power}." and "Civil disorder: its units held."
- [ ] **AC-3.2** Given a revealed movement phase in which a held seat sent no orders When its results are drawn Then the group says "{Power} sent no orders." and the same civil-disorder sentence
- [ ] **AC-3.3** Given a revealed retreat phase with an absent power's dislodged unit When its results are drawn Then the group says the unit was disbanded by civil disorder, and its row keeps "Removed (no order given)"
- [ ] **AC-3.4** Given a revealed adjustment phase in which an absent power was owed 2 builds When its results are drawn Then it has a group with no rows and the note "it was owed 2 builds, and none were made", and a power owed 1 build reads "1 build"
- [ ] **AC-3.5** Given a revealed adjustment phase in which an absent power owed 2 disbands When its results are drawn Then its group says the engine chose which units to remove, and its rows are the engine's disbands, each with its existing note
- [ ] **AC-3.6** Given a held seat that submitted at least one order, or that saved orders the reveal carried out When the results are drawn Then it has no absent note, and a power that was not expected has none
- [ ] **AC-3.7** Given a power that was unheld at the reveal and was taken by a player afterwards When the old results are drawn Then the note still says nobody held it
- [ ] **AC-3.8** Given a phase whose stored result is replaced (#47) When its results are drawn Then the notes follow the new result (D13)

### Story 4: The host steps into a power nobody holds

- [ ] **AC-4.1** Given joining is closed and France is unheld When the host opens the host page Then the list "Step into a seat" has France with "nobody holds it", and the host's own seat is not in it
- [ ] **AC-4.2** Given joining is open and France is unheld When the host page is drawn Then France is not offered, and the list says to close joining first; and a direct request for France's step-in confirmation or record is refused with that sentence and writes nothing
- [ ] **AC-4.3** Given joining is closed When the host opens France's confirmation page Then it writes nothing, says nobody holds France and that the table is told after the reveal, and has the same Confirm and Cancel as a held seat's
- [ ] **AC-4.4** Given the host confirms When the request completes Then one seat with no token and one step-in row exist for France and the host is on France's orders page, with the bar "Acting as France" in the unheld words
- [ ] **AC-4.5** Given two confirmations that race Then there is one seat and two step-in rows
- [ ] **AC-4.6** Given the host saves and submits orders inside the step-in When they leave Then France's status is "Submitted" and the host page's history has a "stepped in" row for France
- [ ] **AC-4.7** Given the phase is revealed When results are drawn Then France's group says "Entered by the host." (France was unheld at the reveal and has a submitted outcome), and it has no absent note
- [ ] **AC-4.8** Given an unheld seat When a Reissue page or a reissue is requested for it Then the answer is the stranger response and nothing changes
- [ ] **AC-4.9** Given a held seat When the host steps in Then everything is as in spec 026, including the owner's notice
- [ ] **AC-4.10** Given no token Then no cookie, link or request can make an unheld seat the visitor's own seat

### Story 5: The stand-in note, and no switch

- [ ] **AC-5.1** Given the host page When it is drawn Then, under the list of seats, a note says the host can reissue a seat to a stand-in player and reissue it back when the player returns, and that a reissue deletes the seat's saved orders for the open phase; it is not drawn in an over game
- [ ] **AC-5.2** Given the app's routes, settings and forms When they are scanned Then none turns civil disorder off or sets it per power

### Story 6: The component, the boundary and the documents

- [ ] **AC-6.1** Given `/styleguide` When it is drawn Then the status list sample has an "Absent" row with the glyph and `.seat-status__absent`, and the style guide's weight limit and the stylesheet limit in `stylesheet_rules_spec.rb` hold
- [ ] **AC-6.2** Given `docs/design-system.md` When it is read Then the catalog row for `.seat-status__absent` says built by #48 and the glyph table says where `absent` is drawn
- [ ] **AC-6.3** Given the views, partials and helpers When their sources are scanned Then `glyph` is called with `absent` only by `shared/_seat_status` and the style guide
- [ ] **AC-6.4** Given the rules-engine boundary spec When it runs Then it passes: nothing outside `RulesEngine` names the gem
- [ ] **AC-6.5** Given the route classification and the order-secrecy sweeps When they run Then they pass with no new route and only wording changes in the `why` of the pages this Issue changes
- [ ] **AC-6.6** Given specs 024, 025, 026 and 082 When they are read Then each has a changelog row saying what this Issue changed, and `spec_amendments_spec.rb` checks the rows
- [ ] **AC-6.7** Given a 360-pixel viewport in a real browser When the status list with an "Absent" row, the reveal screen with both kinds, the results with notes and a host-entered group, and the host page's step-in list and note are drawn Then none scrolls sideways and each tap target is at least 44 pixels

## Functional Requirements

### FR-1: Reading absence
`Seat` has a held test (a token is present). A single object answers, for a phase and a power, whether it is expected, held, and absent in the result, from `Duties`, the seats and the stored result (D1, D2). Pages and the status list use it and no view repeats the rule.

### FR-2: The unheld seat
A migration lets `seats.token_digest` be null. A seat with a null digest is unheld. Every place that lists seats as held (the host page's Seats list and step-in list, the reissue pages, `seat_for`, the resume list, joining) treats it as not held. `Game#close_joining!` and joining are otherwise unchanged.

### FR-3: Step-in
The step-in controller finds a seat or, for an unheld power with joining closed, makes it at confirmation (D7, D8). The bar, the confirmation text and the owner's notice (none, for an unheld seat) are written for both cases.

### FR-4: Words
The reveal sentence, the results notes, the stand-in note and the confirmation text are written in the app's own words, with no rulebook text; rule numbers are cited only here.

## Non-Functional Requirements

### Security
- Everything the new words show is already known at the table. Nothing about an order, a count of orders or another power's state is added to a page that did not show it, and the secrecy sweeps prove it.
- An unheld seat has no token, so it cannot be signed into (AC-4.10). A step-in into it is recorded exactly as a held seat's.

### Reliability
- The seat and its step-in record are one transaction; a failure leaves neither. A status broadcast that fails never fails a join (spec 024 D7).

### Accessibility and layout
- The state is the word, with the glyph decorative (spec 082). Notes are body text in the page's order. Targets and widths hold at 360 pixels (AC-6.7).

### Performance
- A results page reads the stored position's adjustment counts once.

## Error Scenarios

| Scenario | Behavior |
|---|---|
| Step in to an unheld power while joining is open | 303 to the host page with "Close joining before entering orders for a power nobody holds." No write |
| Step in to the host's own power, or a power that does not exist | The stranger response, as today |
| Step in after the phase was revealed | The existing "already revealed" redirect |
| Step in to an over game | The existing game-over answer |
| Reissue of an unheld seat | The stranger response |
| Results of a phase with no absent power | No note, no change from spec 025 and 046 |

## Known limits

- A power with no units in a movement phase (an eliminated one) still reads "Not submitted" and is listed on the reveal screen, as before; it is never "Absent" (D1).
- A held seat that sent nothing is "Absent" in the results only. The status list never calls a person absent while they can still send (D3).

## Open Questions

1. **Joining must be closed to step into a power nobody holds (D7).** The alternative is to let the host step in at any time and let a joiner take over the seat, which needs a rule for orders already saved. Recommended: closed only. Ask at Gate A.
2. **Stylesheet cap.** The base is 14 bytes under 32 KB; #161 is raising the cap to 34 KB. `.seat-status__absent` and any rule for the notes need under 200 bytes; the plan assumes #161's cap and is rechecked when main moves.

## Out of Scope (Future Considerations)

- Reopening a phase (#47), board drift (#49), history and standings (#50), accounts (#42 to #44).
- Giving a power nobody holds to a new player through a reissue.
- A table-level or per-power civil-disorder rule other than the gem's defaults.

## Traceability

| Decision #34 point | Where |
|---|---|
| Civil disorder by default, said on the reveal screen and in the results, in every phase type | D5, D6, Stories 2 and 3 |
| Host step-in for a power nobody holds, recorded and announced; shown as entered by the host after the reveal | D7, D8, Story 4 |
| Stand-in player: no new code, a host help note | D9, Story 5 |
| No civil-disorder switch | D11, AC-5.2 |
| Issue: `.seat-status__absent`, the `absent` glyph, `/styleguide` | D3, D10, Story 6 |
