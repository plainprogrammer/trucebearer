# Feature 336: Result rows say "by convoy" for a move that went by sea

**Type:** architectural
**Status:** Approved
**Pending:** the `no_route` wording ("The wording decision", option 1 drafted) awaits the maintainer.
**Version:** 1.0.0
**Created:** 2026-12-24
**Last Updated:** 2026-12-24
**Branch:** `web/336-convoy-results`

---

## Problem Statement

After the reveal, a result row for an army that crossed the sea reads "Move to Norway (NWY), needs a convoy" beside the tag "Succeeded" or "Bounced", as if the convoy were still missing. Results are text only, so these words are all a player has to tell what happened. The seat's order list already tells a carried order from an uncarried one (`docs/behavior/orders.md`, "Order pickers"); the result rows do not.

## Goals

- A result row for a move that went by convoy, whichever power's fleets carried it, does not read as if the convoy were missing.
- A result row for a move across the sea that failed (convoy disrupted, no convoy ordered, bounced) still reads correctly.
- The rule needs nothing but the row's own stored outcome.
- The behavior documents say the same.

## Non-Goals

- The words of the seat's order list, the order picker and the reveal pages.
- A move to a province the army can walk to, even when its own power's fleets took it by sea: its line says nothing about a convoy, whether it succeeded, bounced or found no route, so it says nothing wrong.
- A move via convoy, which already reads "by convoy" whatever became of it.
- Saying why a move found no route. The outcome tags of the fleet rows say what became of each convoy order.
- A new row in the style guide's results sample.
- A fleet's coast in order words (Issue #340, another worker).
- Any change to the rules engine, to stored results or to the outcome tags.

## Users and Context

**Primary users:** the players and the host reading a revealed phase on their phones.
**Usage context:** the results section of the seat page, the host page, the two results pages and the replaced results.
**User mental model:** the order line says what the unit tried to do; the tag says what became of it.

## Terms

- **Sea move:** a plain move order of an army to a province it cannot walk to, on a row that shows the unit (a row whose unit is not on the board, or is another power's, draws no convoy remark).

The stored outcome of a sea move is one of `succeeded`, `bounced`, `no_route` or `void` (`adjudicator/docs/interface.md`, "Outcomes"). The first two mean a convoy carried it; `no_route` means it had no working convoy; `void` means the order was never legal.

## User Stories

### Story 1: A move that went by sea

**As a** player reading results
**I want** the row of an army that crossed the sea to say it went by convoy
**So that** I don't think a convoy was missing

**Acceptance criteria:**

- [ ] **AC-1.1** Given a revealed phase in which England's army moved London to Norway, carried by England's own fleet, and succeeded When a seat or the host reads the results Then the row's order reads "Move to Norway (NWY) by convoy" and its tag "Succeeded"
- [ ] **AC-1.2** Given the same move carried by France's fleet alone When a seat or the host reads the results Then the row reads the same
- [ ] **AC-1.3** Given a carried move that bounced When results are read Then the order reads "Move to Norway (NWY) by convoy" and the tag "Bounced"
- [ ] **AC-1.4** Given a carried move that bounced and whose army was dislodged When results are read Then the order reads "Move to Norway (NWY) by convoy" and the tags "Dislodged" and "Bounced"

### Story 2: A sea move that found no route

**As a** player whose army stayed behind
**I want** its row to read as the order it was, beside what became of it
**So that** nothing on the row contradicts what happened at the table

**Acceptance criteria:**

- [ ] **AC-2.1** Given a sea move with a fleet at sea but none ordered to convoy it (`no_route`) When results are read Then the order reads "Move to Norway (NWY) by convoy" and the tag "No route"
- [ ] **AC-2.2** Given a sea move whose convoying fleet was dislodged (`no_route`) When results are read Then the army's row reads "Move to Norway (NWY) by convoy" with "No route", and the fleet's row keeps its tags "Dislodged" and "Convoy disrupted"
- [ ] **AC-2.3** Given a sea move whose convoying fleet was set aside by the paradox rule (`no_route`) When results are read Then the army's row reads "… by convoy" with "No route"
- [ ] **AC-2.4** Given a stored result holding a `void` sea move (no chain of fleets at sea; a seat cannot save one) When results are read Then the row reads as today, "…, needs a convoy" and "Not a legal order", and the implied hold's row and note are unchanged

### Story 3: Everything else is as it was

**As a** player
**I want** every other order line unchanged
**So that** only the misleading words move

**Acceptance criteria:**

- [ ] **AC-3.1** Given a walkable army move, a fleet's move, a move via convoy, or a row whose unit is not the order's power's own When results are read Then its order line is as today
- [ ] **AC-3.2** Given a seat's saved sea move before the reveal When the seat reads its order list or picker Then they read "convoy ordered" or "needs a convoy" as today
- [ ] **AC-3.3** Given a reopened phase, revealed again, whose sea move was carried When the current and the replaced results are read Then each row's words come from its own stored outcome

### Story 4: The documents say the same

**Acceptance criteria:**

- [ ] **AC-4.1** Given the shipped feature When `docs/behavior/results-and-history.md` ("A row") is read Then it states which result rows of a sea move say "by convoy" and which "needs a convoy", and no longer says that a row says "needs a convoy" whoever ordered the fleets
- [ ] **AC-4.2** Given the shipped feature When `docs/behavior/orders.md` is read Then its sentence keeping "By convoy" for the move via convoy is about the picker, and nothing in it contradicts the result rows

## Functional Requirements

### FR-1: The convoy remark on a result row

| The sea move's stored outcome | The order line ends | Tag (unchanged) |
|---|---|---|
| `succeeded` | " by convoy" | Succeeded |
| `bounced` | " by convoy" | Bounced |
| `no_route` | " by convoy" | No route |
| `void` | ", needs a convoy" | Not a legal order |

**Must:**
- Use the same words, "by convoy", as a move via convoy already does. The two never collide: a move via convoy is legal only to a province the army can also walk to, and a sea move is to one it cannot.
- Decide from the row's own stored outcome, so that results made by any engine release, and replaced results, read consistently.
- Read the same on every page that draws results: the seat page, the host page, both results pages and the replaced results.

**Must not:**
- Look at the fleets' orders, at which power they belong to, or at any saved order.
- Change any stored result, tag, note or the changed marker.

## Design and Contracts

### Data Model

No change. The stored outcome already holds `result`.

### Interface Contracts

- The order-words helper takes one more optional argument, the row's result (the stored symbol as text). A result row passes it; the order list passes none and keeps its own remark. It is additive, so Issue #340's argument to the same call merges beside it.

## Non-Functional Requirements

### Performance

- No query and no adjudication is added.

### Security

- Secrecy is unchanged (`docs/behavior/secrecy.md`, "Order secrecy"): results exist only for a revealed phase, and the words depend only on the row being drawn.

### Reliability

- A result symbol other than `succeeded`, `bounced` and `no_route` keeps today's words, so a new symbol never claims a convoy it may not have. The tag table already fails loudly on an unknown symbol.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A sea move's outcome is `void` | ", needs a convoy" |
| A row whose unit is not on the board or is another power's | No convoy remark |

## The wording decision

Carried rows read " by convoy" (the alternative, ", convoy ordered", says what was ordered and not what happened). The open choice is what a sea move with `no_route` says beside its "No route" tag:

- **1 (recommended, drafted above): "… by convoy".** The order line says how the move was to go and the tag what became of it. It is how a failed move via convoy already reads, and it is true whether the convoy was disrupted or never ordered. Cost: the army's row alone does not say that nobody ordered a convoy.
- **2: "…, needs a convoy"** (today's words). Explains what the move lacked, but beside a disrupted convoy it reads as if none had been ordered.
- **3: no remark** ("Move to Norway (NWY)"). Claims nothing, explains nothing.
- **4: name the cause** ("convoy disrupted", "no convoy ordered"), read from the fleets' rows of the same result. The most helpful, and the most logic: a half-ordered chain is a third case, and the rule stops being about one row.

## Open Questions

- None that blocks the plan. The `no_route` wording (1 to 4 above) is pending the maintainer's answer; option 1 is drafted. Another choice changes only the `no_route` row of FR-1, AC-2.1 to AC-2.3 and the documents.

## Out of Scope (Future Considerations)

- "by convoy" on a walkable move that went by sea because its own power ordered the fleet, whether it was carried or found no route.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-24 | Initial spec |
