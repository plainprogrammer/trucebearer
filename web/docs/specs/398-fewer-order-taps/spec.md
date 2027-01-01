# Feature 398: Fewer screens and taps for each order

**Type:** architectural
**Status:** Approved
**Version:** 1.1.0
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Branch:** `web/398-fewer-order-taps`

---

## Problem Statement

Playtests found that giving an order takes too many taps (Issue #398). Three places stood out: every move goes through "What should it do?" and then "Move where?"; an army with fleets at sea lists the places it can walk to among the many it can only reach by convoy; and "How does it get there?" is asked where "by convoy" could only repeat the plain move or fail.

The maintainer ruled (Issue #398): a unit's first screen lists the places it can go; "by convoy" is offered only when other powers' fleets could carry the army by themselves; support and convoy keep their steps; the app does not jump to the next unit; one pull request.

## Goals

- Fewer taps for a move and a retreat.

  | Case (taps from the order screen to a saved order) | Today | After |
  |---|---|---|
  | Hold | 2 | 2 |
  | Move by land | 3 | 2 |
  | Army move to a place only a convoy can reach | 3 | 2 |
  | Army move that may go by land or by convoy | 4 | 2 |
  | Fleet move to a province with two coasts | 4 | 2 |
  | Support to hold, support to move | 4 | 4 |
  | Convoy, one fleet (fleet's order and army's move) | 7 | 6 |
  | Convoy, two fleets | 11 | 10 |
  | Retreat | 3 | 2 |
  | Build, disband | 2 | 2 |
  | A turn for five units: two moves, a hold, a support, a two-coast move, Submit | 17 | 13 |

- Places only a convoy can reach are listed apart, after the places the unit can reach by itself.
- No question about a convoy where "by convoy" could only repeat the plain move or fail.

## Non-Goals

- No change to the support steps, the convoy steps, the build screen or the disband screen.
- No jump to the next unit after a pick: a pick returns to the order screen.
- No order given by tapping a map (Issue #187).
- No change to the adjudicator gem, to what the server accepts, to how orders are stored, or to the words of an order on the order screen and in the results.
- No change under `guide/`. The pull request lists what the guide needs.
- No JavaScript.

## Users and Context

**Primary users:** players at the table, entering secret orders on their phones during a timed turn.
**Secondary users:** a host stepped into a seat, who uses the same screens.
**Usage context:** one hand, a narrow screen, several units to order in a few minutes.
**User mental model:** "tap my unit, tap where it goes". Holding, supporting and convoying are the exceptions.

## User Stories

In the criteria, the player is England unless another power is named, and "the first screen" is the page at a unit's own picker address with no choice made yet.

### Story 1: Order a move in two taps

**As a** player
**I want** a unit's first screen to list where it can go
**So that** an ordinary move is the unit and then the place

**Acceptance criteria:**

- [ ] **AC-1.1** Given an open movement phase and a unit with support and convoy orders available When the player opens its first screen Then the page is headed "What should it do?" and shows, in this order, the unit, the buttons "Hold", "Support" and "Convoy", and the places it can move to under the heading "Move to"
- [ ] **AC-1.2** Given a unit with no legal support order, or no legal convoy order When the player opens its first screen Then that button is absent, and the buttons that remain share the row
- [ ] **AC-1.3** Given the order screen When the player taps a unit and then a place Then the move is saved and the order screen shows it (2 taps)
- [ ] **AC-1.4** Given the first screen When the player taps "Hold" Then the hold is saved (2 taps from the order screen); When the player taps "Support" or "Convoy" Then the next page is the one it is today, and its "Back" returns to the first screen
- [ ] **AC-1.5** Given a unit with a saved order When the player opens its first screen Then "No order (holds)" is offered below the buttons, and tapping it clears the saved order; Given no saved order Then it is absent
- [ ] **AC-1.6** Given a fleet that can reach both coasts of one province When the player opens its first screen Then the list has one row for each coast, such as "Spain (SPA), north coast" and "Spain (SPA), south coast", and tapping one saves the move to that coast; there is no "Which coast?" page
- [ ] **AC-1.7** Given a fleet that can reach only one coast of a province When the player opens its first screen Then that row names the coast in the same words
- [ ] **AC-1.8** Given a retreat phase and a dislodged unit with a way out When the player opens its first screen Then the page is headed "What should it do?" and shows "Disband" (and "No order (disbands)" once an order is saved) above the places to retreat to under the heading "Retreat to", one row for each coast, and tapping a place saves the retreat (2 taps)
- [ ] **AC-1.9** Given a power with five units on a 360 pixel wide screen When the player enters two moves, a hold, a support and a two-coast move and submits Then the walk takes at most 13 taps and at most 45 seconds

### Story 2: Find the places a unit can reach by itself

**As a** player with fleets at sea
**I want** places only a convoy can reach kept apart
**So that** the places my army can walk to are not buried

**Acceptance criteria:**

- [ ] **AC-2.1** Given an army that can walk to some places and reach others only by convoy When the player opens its first screen Then the places it can walk to are under "Move to", the others follow under the heading "Needs a convoy", and no row carries a "needs a convoy" note of its own
- [ ] **AC-2.2** Given England's army in London with English fleets in the North Sea and the Mid-Atlantic Ocean, a French fleet in the English Channel and no saved order, on a 390 by 844 phone When the player opens the army's first screen Then every row under "Move to" sits above the bar at the foot of the screen without scrolling
- [ ] **AC-2.3** Given a unit with no place only a convoy can reach When the player opens its first screen Then there is no "Needs a convoy" heading
- [ ] **AC-2.4** Given a saved move to a place only a convoy can reach When the player reads the order screen Then the order's words are the same as today (", needs a convoy" or ", convoy ordered")

### Story 3: Be asked about a convoy only when it matters

**As a** player
**I want** "by convoy" offered only when other powers' fleets could carry my army
**So that** I am not asked a question with one real answer

**Acceptance criteria:**

- [ ] **AC-3.1** Given England's army in London and only English fleets at sea, one in the North Sea When the player opens the army's first screen Then Yorkshire has one row, the plain move, and no row says "by convoy"
- [ ] **AC-3.2** Given England's army in London and a French fleet in the North Sea When the player opens the army's first screen Then next to "Yorkshire (YOR)" there is a row "Yorkshire (YOR) by convoy" with the note "another power's fleet", and each row saves its own order
- [ ] **AC-3.3** Given England's army in Yorkshire, an English fleet in the North Sea and a French fleet in the English Channel, so that Wales can be reached by sea only with both fleets When the player opens the army's first screen Then Wales has one row and no "by convoy" row
- [ ] **AC-3.4** Given a move where "by convoy" is not offered When an order "by convoy" for it is sent to the orders endpoint and the rules engine says it is legal Then it is saved, as today
- [ ] **AC-3.5** Given a saved "by convoy" order that the screens do not offer When the player reads the order screen Then it is shown as "Move to … by convoy"; When the player picks any place for that unit Then the new order replaces it
- [ ] **AC-3.6** Given England's army has a "by convoy" row because of a French fleet When France saves, changes or clears any order, or submits Then the army's first screen has the same body, compared as the secrecy sweep compares bodies (form tokens set aside), both for England's seat and for a host stepped into it
- [ ] **AC-3.7** Given positions and other units' orders generated from a fixed seed, including head-to-head swaps, supports into the army's province and sea routes that need fleets of both England and another power When each move for which the rules engine lists "by convoy" and the screens do not offer it is adjudicated twice, once with the plain move and once with "by convoy" Then either the two results are the same (every other order's result and dislodged flag, the army's result and dislodged flag, the paradox flag and the next position), or the army "by convoy" has no route and does not move; and the generated cases include both outcomes

### Story 4: Lose nothing else

**As a** player or host
**I want** the new screens to work where the old ones did
**So that** nothing I rely on breaks

**Acceptance criteria:**

- [ ] **AC-4.1** Given the units of fixed movement and retreat positions, among them a sea route of other powers' fleets, one of the seat's own fleets and one that mixes the two When every choice on every step is followed Then the orders that can be saved are exactly each unit's legal orders, less each "by convoy" order that FR-4 leaves out
- [ ] **AC-4.2** Given JavaScript is off When the player walks any step Then every choice is a link or a small form, and the last pick saves
- [ ] **AC-4.3** Given a link from before this change (a `draft[kind]` of "move" or "retreat", or a `draft[to]`) When it is opened Then the answer is a 303 to the unit's first screen, nothing is saved and nothing from the link is shown
- [ ] **AC-4.4** Given a 360 pixel wide screen, England's fleet in the Mid-Atlantic Ocean and army in Brest When the fleet's first screen is drawn (three buttons and a row for each of two coasts) Then every button and row is at least 44 pixels high and wide, and none cuts off its words
- [ ] **AC-4.5** Given a 360 pixel wide screen and the position of AC-2.2 When the army's first screen is drawn (a "by convoy" row with its note, and a "Needs a convoy" part) Then every button and row is at least 44 pixels high and wide, and none cuts off its words
- [ ] **AC-4.6** Given a 360 pixel wide screen When the longest rows of each kind are drawn (a fleet in Norway's "St Petersburg (STP), north coast", and an army in Ankara's "Constantinople (CON) by convoy" with its note, a French fleet in the Black Sea) Then none cuts off its words
- [ ] **AC-4.7** Given a host stepped into a seat When they use that seat's first screen Then it offers the same choices and saves for that seat
- [ ] **AC-4.8** Given the native path rules When any picker step's address is matched Then it is still a sheet, with no change to the rules file
- [ ] **AC-4.9** Given a picker step has just been drawn When a tap lands on it within 0.4 seconds, such as the second tap of a double tap on the unit or the choice that led there Then nothing is chosen or saved; When the same tap comes later Then it works as usual
- [ ] **AC-4.10** Given a browser that runs no animations When a picker step is drawn Then its choices work at once

## Functional Requirements

### FR-1: The first screen

The first screen of a movement unit or a dislodged unit is the list of what it can be told to do.

**Must:**
- Show, from the top: the unit; the action buttons ("Hold", "Support", "Convoy" for a movement unit, each of the last two only when legal; "Disband" for a dislodged unit); "No order (holds)" or "No order (disbands)", on a row of its own, only when an order is saved; then the places.
- Draw every action button in the secondary style, whether it saves at once (Hold, Disband, No order) or opens the next step (Support, Convoy).
- Give each part of the list its own heading ("Move to", "Needs a convoy", "Retreat to"), name the list by its heading for a screen reader, and draw no heading for an empty part.
- Keep the rows of one province together. Within a part, provinces come in the order of their first appearance in the rules engine's legal orders; the plain move comes before "by convoy"; coasts come in the engine's order.
- Save on a tap of any place.

**Must not:**
- Offer a choice the rules engine does not list for that unit.
- Write anything on a `GET`.

### FR-2: Coasts

**Must:**
- List each reachable coast as its own row, worded as a coast is worded everywhere else.

**Must not:**
- Ask "Which coast?" on a separate page.

### FR-3: Places only a convoy can reach

Such a place is one where the unit is an army and the two provinces are not next to each other by land.

**Must:**
- List them under "Needs a convoy", after the other places, whatever has been ordered.

### FR-4: When "by convoy" is offered

A "by convoy" row is drawn for a destination exactly when the rules engine still lists that "by convoy" order after every fleet of the army's own power is taken off the board: other powers' fleets could carry the army by themselves. Its note reads "another power's fleet", however many fleets or powers the route needs.

**The reason**, which rests on the gem's convoy routing (`adjudicator/docs/interface.md`, "Convoy routing"):

- A plain move to a neighbor goes by sea once a fleet of the army's own power gives the matching convoy order, and by land otherwise.
- A move "by convoy" only ever uses the sea.
- So unless other powers' fleets alone could carry the army, a sea route needs the army's own power to order a convoy, and then the plain move goes by sea too. "By convoy" either does the same as the plain move, or has no route and the army does not move.

AC-3.7 guards this across gem upgrades.

**Must:**
- Decide from the open phase's position and the unit's power alone.
- Leave the plain move as the one row for the destination otherwise.

**Must not:**
- Read any saved order or submission, of any seat, to decide.
- Change which orders the server accepts.

### FR-5: Old addresses

**Must:**
- Send any draft that does not name a step to the unit's first screen.

### FR-7: A double tap cannot choose

A place saves on the tap that used to open a page, and the choices of a step are drawn where the unit rows were, so the second tap of a double tap would choose whatever appears under the finger.

**Must:**
- Take no tap on a picker step's choices for 0.4 seconds after the step is drawn.
- Work with JavaScript off.
- Fail open: where the wait cannot run, the choices work at once.

**Must not:**
- Delay the "Back" link, the keyboard or the order screen.

### FR-6: The system documents

**Must:**
- Rewrite every passage of `docs/behavior/orders.md` that stops being true, among them: the table of steps and the statement that the steps reach every legal order; the draft's rules; the order of choices; "Convoys and split coasts each get a clear step"; the picker sentence under "Retreat phases"; and "Under a minute" (13 taps walked, at most 45 seconds, and a worst case of five supports or convoys and Submit, 21, as today).
- State there FR-4 as a rule, with its reason; that every other legal order can be picked; that the server still accepts the ones left out; and that a player who wants the sea route with their own fleets orders the plain move and the fleet's convoy.
- Update the picker's entry in `docs/design-system.md`, and add any new component to the style guide.
- Update `docs/gem-boundary.md` if what the app asks of the rules engine changes.
- Add a line under "Unreleased" in `CHANGELOG.md`.

## Design and Contracts

### Data Model

No change. No new table, column or stored value.

### Interface Contracts

Picker addresses (`…/orders/<province>`, and the same under the host's stepped-in path). In a movement phase:

| Query | Page |
|---|---|
| none | the first screen |
| `draft[kind]=support` | "Support which unit?" |
| `draft[kind]=support&draft[target]=<province>` | "Support it how?" |
| `draft[kind]=convoy` | "Convoy which army?" |
| `draft[kind]=convoy&draft[target]=<province>` | "Convoy it where?" |
| any other draft | 303 to the first screen |

In a retreat phase the first screen is the only page, and any draft is a 303 to it. A build's and a disband's picker are unchanged. `PUT …/orders` is unchanged.

Every other rule of `docs/behavior/orders.md`, "Order pickers", holds as before: the draft lives in the address, only the last pick writes, the headers, the "Saves when you pick" line and the "Back" link.

## Non-Functional Requirements

### Performance

- In a movement phase, drawing a picker page's choices asks the rules engine for legal orders at most twice, and the second time only for an army whose list holds a move "by convoy". What the seat's duties ask is as today.
- The seeded check of AC-3.7 runs in under 5 seconds on a laptop. If the generated check cannot, fixed cases of the same kinds stand in for it.

### Security

- Order secrecy holds as `docs/behavior/secrecy.md` states it. The "by convoy" row and its note depend only on the position, which every player may see, and on the army's power. The page, its size and the work done to draw it never depend on another power's orders or submission.
- A seat's picker depends on its own saved orders only to offer "No order", as today.
- The secrecy sweep requests each picker's first screen, on the seat's own address and the stepped-in one, as well as its deeper pages.

### Reliability

- A draft that names no legal choice, and a province that is not the seat's unit, are answered as today.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| An old or hand-made draft | 303 to the first screen; nothing saved |
| A saved "by convoy" order the screens do not offer (saved before a deploy, or by a hand-made request) | Shown as saved; any new pick replaces it (AC-3.5) |
| The host edits the position while a picker is open, then the player taps a place that is no longer legal | The save is refused as today (422 with its sentence); nothing stored |
| The host's edit changes whether "by convoy" matters | The next page load draws from the new position; the edit has already cleared saved orders |
| The phase is revealed while a picker is open | As today: the save is refused with 409 |

## Open Questions

None.

## Out of Scope (Future Considerations)

- Support on one page (3 taps instead of 4): not chosen.
- Opening the next unit by itself: not chosen.
- Words that confirm a sea route between neighbors when the seat's own convoy order makes one: the order screen reads "Move to …", as today.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2027-01-01 | Initial approved spec |
| 1.1.0 | 2027-01-01 | FR-7, AC-4.9 and AC-4.10: a double tap cannot choose |
