# Feature 333: Reword four order and result notes that read as a player's mistake

**Type:** architectural
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-24
**Last Updated:** 2026-12-24
**Branch:** `web/333-reword-notes`

---

## Problem Statement

Results are text only, so the words are all a player has to tell "I made a mistake" from "the rules did this". A playtest of `web-v0.3.3` found four notes that read as the player's mistake: a unit with nowhere to retreat says no order was given, a hold by default says the order was not valid, a move whose convoy the player has ordered still says it needs one, and the disband note ends in a section number. No order or result changes; only what is said about it.

## Goals

- Each of the four notes says what actually happened, in the voice of the existing notes and short enough for a 360-pixel row.
- A player can tell a unit they left alone from a unit whose order was void, and both from a unit the rules removed.

## Non-Goals

- No change to adjudication, to the gem, or to what is stored.
- No change to the outcome tags ("Not a legal order", "Disbanded" and the rest), to the absence notes, or to the seat page's "has nowhere to retreat" sentence.
- No change to the picker's "needs a convoy" mark on a destination (Open Question 3).
- No remark for a move to a province the army could walk to that the seat's own convoy order sends by sea. It is a different surprise from note 3.

## Users and Context

**Primary users:** players reading their order list and the results on a phone.
**Secondary users:** the host, who reads results aloud and sees a stepped-in seat's order list.
**Usage context:** between orders and the reveal, and just after the reveal, at the table.
**User mental model:** "A unit with no order holds" (the order screen) and "Nowhere to retreat, so it will be disbanded" (the seat page) are already the app's words.

## The words (maintainer's choice at Gate A)

The rest of this spec is approved. The words below and Open Questions 2 and 3 are **pending the maintainer**; until then the proposed text and the recommendations are what the plan uses.

### Note 1: a unit removed in a retreat or an adjustment phase (`OutcomeHelper#result_note`)

| Case | Current | Proposed | Alternative |
|---|---|---|---|
| Dislodged unit with no legal retreat | Removed (no order given) | Removed (nowhere to retreat) | Nowhere to retreat, so it was disbanded |
| Unit whose retreat order was void, and which had somewhere to go | Removed (no order given) | Removed (not a legal order) | Removed (order not legal) |
| Unit its player could have ordered and didn't, and every adjustment-phase removal | Removed (no order given) | Removed (no order given) (kept) | — |

### Note 2: a unit that held by default in a movement phase (`OutcomeHelper#result_note`)

| Case | Current | Proposed | Alternative |
|---|---|---|---|
| No order given | No valid order, so it held | No order, so it held | Held by default (no order) |
| No order given, dislodged | No valid order | No order given | No order |
| Order was void | No valid order, so it held | Not a legal order, so it held | No valid order, so it held (kept) |
| Order was void, dislodged | No valid order | Not a legal order | No valid order (kept) |

The proposed void words are the tag's own ("Not a legal order"), which the void order's own row in the same group already shows. The void cases are rare: every unit edit clears every saved order, and a save is checked, so a saved order is void at the reveal only if the engine's rules changed while the phase was open.

### Note 3: an army's convoyed move in the seat's own order list (`OrderLabelHelper#move_words`)

| Case | Current | Proposed | Alternative |
|---|---|---|---|
| The seat's own saved convoy orders complete a route | Move to Tunis (TUN), needs a convoy | Move to Tunis (TUN), convoy ordered | Move to Tunis (TUN), your fleets convoy it |
| They don't (none, incomplete, or another power's fleet is needed) | Move to Tunis (TUN), needs a convoy | Move to Tunis (TUN), needs a convoy (kept) | — |

"By convoy" stays reserved for the move via convoy (`docs/behavior/orders.md`, "Order pickers").

### Note 4: the disband screen (`OrderLabelHelper#disband_default_words`)

- **Current:** Disbands you don't choose are made for you: the unit farthest from your supply centers goes first, then fleets before armies (DATC 6.J).
- **Proposed:** Disbands you don't choose are made for you: the unit farthest from your supply centers goes first. If two are equally far, a fleet goes before an army.
- **Alternative:** If you don't choose, your unit farthest from your supply centers goes first. At the same distance, a fleet goes before an army.

The section number stays in a code comment only. A last tie, between two units of one type, is broken by province name; the note leaves it out and `docs/behavior/orders.md` records it.

## User Stories

### Story 1: Why a unit was removed

**As a** player reading a retreat phase's results
**I want** to see whether my unit had anywhere to go
**So that** I don't think I forgot an order I was never asked for

**Acceptance criteria:**

- [ ] **AC-1.1** Given a revealed retreat phase in which a dislodged unit had no legal retreat in the phase's starting position When anyone who may see the results reads its row Then the note reads "Removed (nowhere to retreat)", whether its power submitted anything or was absent
- [ ] **AC-1.2** Given a dislodged unit that had at least one legal retreat and whose power gave no order for it When its row is read Then the note reads "Removed (no order given)"
- [ ] **AC-1.3** Given an adjustment phase in which a unit is removed by civil disorder When its row is read Then the note reads "Removed (no order given)"
- [ ] **AC-1.4** Given a retreat-phase result in which a dislodged unit had a legal retreat and its power's order for it was void When the implied disband's row is read Then the note reads "Removed (not a legal order)"
- [ ] **AC-1.5** Given a retreat that bounced, or a disband the player chose When its row is read Then the bounced note is "Bounced, so it was disbanded" and the chosen disband has no note
- [ ] **AC-1.6** Given the results a reopening replaced When their rows are read Then "nowhere to retreat" is decided from the position those results were adjudicated from, not the phase's position now
- [ ] **AC-1.7** Given a void order from another power for the province of a dislodged unit that had a legal retreat, and none from the unit's owner When the implied disband's row is read Then the owner's note reads "Removed (no order given)"

### Story 2: Holding by default

**As a** player reading a movement phase's results
**I want** a unit I left alone to read as holding, and a void order to read as void
**So that** a deliberate hold doesn't look like an error

**Acceptance criteria:**

- [ ] **AC-2.1** Given a unit whose power gave it no order When the implied hold's row is read Then the note reads "No order, so it held", or "No order given" when the unit was dislodged
- [ ] **AC-2.2** Given a unit whose power gave it an order that was void When the implied hold's row is read Then the note reads "Not a legal order, so it held", or "Not a legal order" when dislodged, and the void order's own row is unchanged
- [ ] **AC-2.3** Given a void order from another power for this unit's province, and no order from the unit's owner When the owner's implied hold is read Then its note says no order was given
- [ ] **AC-2.4** Given an order that was carried out, failed or held as ordered When its row is read Then it has no note

### Story 3: A convoy the player has ordered

**As a** player checking their order list
**I want** my army's move to show that my own fleets carry it
**So that** I don't think something is still missing

**Acceptance criteria:**

- [ ] **AC-3.1** Given a seat with a saved army move to a province it cannot walk to and saved convoy orders of its own fleets that together make a route for that move When it reads its order list Then the army's row reads "Move to <province>, convoy ordered"
- [ ] **AC-3.2** Given the same move with no own convoy order, with own convoy orders that cover only part of the route, or with a convoy order for another army or another destination When the order list is read Then the row reads "..., needs a convoy"
- [ ] **AC-3.3** Given another power has saved a convoy order that would carry the move When the seat reads its order list before the reveal Then the row still reads "needs a convoy", and the page is the same as when the other power has saved nothing
- [ ] **AC-3.7** Given a saved army move that is no longer legal, and own convoy orders for it When the order list is read Then the row does not read "convoy ordered"
- [ ] **AC-3.4** Given a seat that clears or replaces the fleet's convoy order When it reads the order list again Then the army's row reads "needs a convoy"
- [ ] **AC-3.5** Given a host stepped into a seat When reading that seat's order list Then the words are those the seat itself would read
- [ ] **AC-3.6** Given a revealed phase When results, history or replaced results are read Then a convoy-only move still reads "needs a convoy", as now [pending Gate A, Open Question 2]

### Story 4: The disband default in plain words

**As a** player who owes a disband
**I want** to read what happens if I don't choose
**So that** I can decide without knowing the rulebook's numbering

**Acceptance criteria:**

- [ ] **AC-4.1** Given a seat with disbands due When the order screen is read Then it says "Disbands you don't choose are made for you: the unit farthest from your supply centers goes first. If two are equally far, a fleet goes before an army." and no section number or "DATC"

### Story 5: It fits a phone

**As a** player on a narrow phone
**I want** the new words to fit their rows
**So that** I can read them without scrolling sideways

**Acceptance criteria:**

- [ ] **AC-5.1** Given a viewport 360 pixels wide When the order list, the disband screen, the results and the host's reading view (larger type) show the new words Then no page scrolls sideways and every note is inside its row

## Functional Requirements

### FR-1: Result notes

**Must:**
- Decide "nowhere to retreat" from the starting position of the results being drawn, with the seat page's own code for "has nowhere to retreat" (`Duties#disband_only_units`), so the two never disagree.
- Decide "not a legal order" from the results being drawn: a void, submitted outcome of the same power for the same province as the implied outcome, in a movement or a retreat phase only. An adjustment-phase removal always reads "no order given".
- When a unit had nowhere to retreat, say so even if it also had a void order.
- Leave notes out of the "Changed" comparison after a reopening: it compares outcomes, so a replaced row and a new one with equal outcomes can carry different notes.

**Must not:**
- Read a saved order, a submission or any other private data to word a result.

### FR-2: The convoy wording

**Must:**
- Adjudicate the phase's position with the seat's own saved orders and no others (every other unit holds), through the engine's existing adjudication call. The convoy is ordered only when the army's own move outcome is "bounced" or "succeeded": "no route" means the fleets don't make one, and "void" means the move itself won't be carried out.

**Must not:**
- Read another power's saved orders, or show anything that depends on them, before the reveal (`docs/behavior/secrecy.md`, "Order secrecy").
- Restate the map's adjacency or the convoy rule in the app.

### FR-3: The documents say the same

**Must:**
- State the new rules once, as present-tense facts, in `docs/behavior/results-and-history.md` ("Results": who draws from what, "Notes under a row", the changed marker comparing outcomes only), `docs/behavior/orders.md` ("What a seat has to do", "Order pickers"), `docs/gem-boundary.md` ("The rules engine": what adjudication and legal orders are now also used for, and which reader stays hash-only) and `docs/design-system.md`'s result-row line if it needs it.
- Correct the sentence in `docs/behavior/orders.md` ("Entering orders") that says a host's position edit can make a saved order illegal: an edit that moves units clears every saved order (`docs/behavior/board.md`).
- The style guide's samples show the new words.

## Design and Contracts

### Data Model

- No table, column or stored value changes.
- A results row gains a flag, false by default, for "its power's order for it was void", read from the stored outcomes by the results reader, which stays hash-only.
- "Nowhere to retreat" is worked out by a reader beside the results reader (as absence is), from the position the results came from. Unlike the absence notes it also serves replaced results, from the replaced position.

### Interface Contracts

- The only page changes are words. No route, parameter or header changes.
- Both notes come from data every viewer of the results may already see: the revealed outcomes and the phase's starting position, which is public.
- The convoy wording is a function of the phase's position and the acting seat's own saved orders for the phase, the same inputs the order list already has.

## Non-Functional Requirements

### Performance

- At most one extra rules-engine adjudication of the seat's own orders per order-list render, and only in a movement phase with a move that needs a convoy. Legal retreats are computed only for retreat-phase results.

### Security

- Order secrecy is unchanged and is tested: AC-3.3, and the existing invariance sweep stays green.

### Reliability

- A stored result from any gem release still draws: an outcome with no matching void outcome simply reads "no order".
- "Nowhere to retreat" asks today's engine about a stored position, as the absence notes do. An engine release that changed the retreat rules could change that note on an old phase; the outcomes themselves never change.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A saved convoy order is no longer legal (an engine upgrade) | The route is not there, so the move reads "needs a convoy" |
| The host edits units so that a dislodged unit has no retreat left | Saved orders are cleared; after the reveal the row reads "Removed (nowhere to retreat)" |

## Open Questions

1. [Pending the maintainer: approve the proposed words for notes 1 to 4, or pick the alternatives.]
2. [Pending the maintainer: result rows also write "needs a convoy" after the reveal ("Move to Tunis (TUN), needs a convoy" beside "Succeeded"). Recommended: leave them as they are, because the Issue names the seat's own order list and the outcome tag says what happened. Option: drop the remark on result rows.]
3. [Pending the maintainer: the picker still marks a destination "needs a convoy" after the fleet's convoy is ordered. Recommended: leave it, because the mark describes the destination before the move is chosen.]

## Out of Scope (Future Considerations)

- Wording for a convoy that another power orders, after the reveal.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-24 | Initial approved spec; words and Open Questions 2 and 3 pending the maintainer |
