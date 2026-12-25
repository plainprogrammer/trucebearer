# Feature 340: Name a fleet's coast everywhere it is named

**Type:** architectural
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-24
**Last Updated:** 2026-12-24
**Branch:** `web/340-coast-everywhere`

---

## Problem Statement

A fleet on Spain, Bulgaria or St Petersburg stands on one coast, and the coast decides where it can go and what it can support. "Check the board", the order list's unit rows and the picker's unit line name it. The picker's supported-fleet choices and trail, the words of a support order, the results rows, the dislodged-unit banner and the "nowhere to retreat" line don't, so a player reading them can't tell which coast the fleet stood on.

## Goals

- Every place that names a fleet standing on a split-coast province names its coast, in the coast words "Check the board" uses.
- Every line this work changes takes its coast words from one shared piece, the one "Check the board" uses. No new copy of them appears.

## Non-Goals

- No change to armies, or to fleets on any other province: their words stay byte for byte as they are.
- No change to destination coasts. A move, a retreat and a build already name theirs ("Move to Spain (SPA), north coast", "Build a fleet, south coast"). A support's destination never has one, because the order names a province only, so "Support ... to Spain (SPA)" stays as it is.
- No coast on convoy words. A convoyed unit is always an army.
- No change to the convoy remarks on move words ("needs a convoy", "convoy ordered"); that is separate work on the same lines.
- No change to the position editor, the board page or the history's board-change sentences. The board page and the editor's unit page already write the board words in the unit's line (the unit page's heading, "Russia's fleet in St Petersburg", sits directly above that line), and a board change reads "SPA (north coast)".
- No change to the refusal sentences ("The fleet in STP can't reach there."). The pickers offer legal choices only, so a player does not meet them in normal play.
- No change to the reveal confirmation page. It names no unit and no order, only the powers that have not submitted and the open board flags.
- No change to the gem, stored data or routes.

## Users and Context

**Primary users:** players entering orders and reading results on phones.
**Secondary users:** the host, reading the revealed results.
**Usage context:** at the table, on a narrow screen, comparing the words with the physical board.
**User mental model:** a fleet is "the fleet on Spain's south coast"; the words should match what "Check the board" told them.

## User Stories

Below, "the board words" for a fleet are "Fleet in <Province> (<ABBR>), <north|south|east> coast", for example "Fleet in Spain (SPA), south coast".

### Story 1: Choosing to support a fleet

**As a** player ordering a support
**I want** the supported fleet's coast in the choices and the trail
**So that** I support the fleet I mean

**Acceptance criteria:**

- [ ] **AC-1.1** Given a unit whose support orders include a fleet on a split-coast province When the "Support which unit?" step is drawn Then that fleet's choice reads the board words, followed by its power's name as today.
- [ ] **AC-1.2** Given that fleet is chosen When the "Support it how?" step is drawn Then the trail reads "Support → " followed by the board words.
- [ ] **AC-1.3** Given a supported or convoyed army on a split-coast province, or a supported unit anywhere else When a support or convoy step is drawn Then its words are unchanged.

### Story 2: Reading a support order

**As a** player checking an order
**I want** a support of a coast fleet to say which coast that fleet is on
**So that** the order's words identify the unit

**Acceptance criteria:**

- [ ] **AC-2.1** Given a saved support of a move by a fleet on a split-coast province When the order list draws it Then it reads "Support Fleet in Spain (SPA), south coast, to <destination>". *(Wording pending, Open Question 1.)*
- [ ] **AC-2.2** Given a saved support of a hold by such a fleet When the order list draws it Then it reads "Support hold in Spain (SPA), south coast". *(Wording pending, Open Question 1.)*
- [ ] **AC-2.3** Given a support of an army, of a unit on any other province, or of a province with no unit in the position, or a convoy order of any kind When its words are drawn Then they read as they do today.
- [ ] **AC-2.4** Given the same orders after the reveal When the results rows draw them Then they read the same words, taking the coast from the position the results were adjudicated from, including for results a reopening replaced.

### Story 3: Reading results

**As a** player or the host reading a revealed phase
**I want** each fleet's row and dislodged warning to name its coast
**So that** I can move the right piece on the board

**Acceptance criteria:**

- [ ] **AC-3.1** Given a result row for an order of a fleet on a split-coast province When it is drawn Then its unit line reads the board words for the coast the fleet stood on when the order was given, not a destination coast.
- [ ] **AC-3.2** Given a retreat phase's results When a dislodged coast fleet's row is drawn Then it names the dislodged fleet's coast, not that of the unit now in the province.
- [ ] **AC-3.3** Given a row for an army, a fleet elsewhere, a build, or an order whose unit is not the power's ("Order for ...") When it is drawn Then its unit line is unchanged.
- [ ] **AC-3.4** Given the latest revealed phase dislodged a coast fleet When the host's banner is drawn Then, with the coast taken from the dislodged unit in that phase's resulting position, it reads "Warning: <Power>'s fleet in Spain (SPA), south coast, was dislodged. It retreats or disbands in the next phase." *(Wording pending, Open Question 2.)*

### Story 4: A dislodged fleet with nowhere to retreat

**As a** player whose coast fleet cannot retreat
**I want** the line about it to name its coast
**So that** I know which piece comes off the board

**Acceptance criteria:**

- [ ] **AC-4.1** Given a dislodged fleet on a split-coast province with no legal retreat When the seat page, the order screen or a stepped-in order screen says so Then the line reads "Your fleet in Spain (SPA), south coast, has nowhere to retreat, so it will be disbanded." *(Wording pending, Open Question 2.)*
- [ ] **AC-4.2** Given a dislodged army, or a fleet on another province, with no legal retreat When the line is drawn Then it reads as it does today ("Your army in VIE has nowhere to retreat, so it will be disbanded.").

### Story 5: On a phone, without leaking

**Acceptance criteria:**

- [ ] **AC-5.1** Given a 360 pixel wide screen When each line below is drawn Then it fits: no box's content passes its width, none passes the viewport, overflow stays visible with no ellipsis, and the page does not scroll sideways. Wrapping onto further lines is fine. Each line's own box is measured, because a list hides its overflow.
  - Order list row: "Fleet in Baltic Sea (BAL)" / "Support Fleet in St Petersburg (STP), south coast, to Gulf of Bothnia (BOT)".
  - Order list row and picker unit line: "Fleet in St Petersburg (STP), south coast".
  - Picker choice: "Fleet in St Petersburg (STP), south coast" with its power's name. Picker trail: "Support → Fleet in St Petersburg (STP), south coast".
  - Results row in the host's reading view (larger type) with that unit line, "Dislodged", "Support cut" (a held tag is dropped beside "Dislodged", so it would measure a shorter row) and "Changed".
  - Banner: "Warning: England's fleet in St Petersburg (STP), south coast, was dislodged. It retreats or disbands in the next phase."
  - "Your fleet in St Petersburg (STP), south coast, has nowhere to retreat, so it will be disbanded."
- [ ] **AC-5.2** Given an open phase with a coast fleet on the board When another power's orders change, a support of that fleet included Then no page a viewer can read changes: the coasts come only from the board position and, on the viewer's own pages, from their own orders.
- [ ] **AC-5.3** Given the pull request is ready When `docs/behavior/orders.md`, `docs/behavior/results-and-history.md`, `docs/behavior/phase-lifecycle.md` (which quotes the banner) and `docs/design-system.md` ("Picker step", "Result row") are read Then they state these rules as present-tense facts.
- [ ] **AC-5.4** Given the test suite When each place in Stories 1 to 4 is looked for Then a helper, view or request spec covers it with both coasts of at least one province and with an army on a split-coast province.

## Functional Requirements

### FR-1: One source for the coast words

**Must:**
- Have one shared piece that words a place from a province and an optional coast ("Spain (SPA), south coast"). "Check the board" uses it, and so does every line this spec changes, so a change to those words changes them all at once.
- Read a unit's coast from the stored or current position that names the unit: the open phase's position on order screens; the position the results were adjudicated from for result rows and support words; the adjudication's resulting position, which the banner is already read from, for the banner.

**Must not:**
- Write a new copy of the coast words.
- Read a coast from an order, except the destination and build coasts the order words already read.
- Read any order or submission to word a unit.

### FR-2: Only coast fleets change

**Must:**
- Leave every line about an army, or about a unit on a province without split coasts, exactly as it is.

**Must not:**
- Add a unit type, a full province name or punctuation to any of those lines.

## Design and Contracts

### Data Model

- No stored data changes. A position's unit already has a location with a province and, for a fleet on a split-coast province only, a coast. A support order's hash names the supported unit by province alone (`target`, or `from`), so its coast is looked up in the position.
- A result row carries two more facts, both resolved by the results reader from the position's hash form: its own unit's coast, and the coast of the fleet its order supports. Each is empty when there is none, which is also the default for a row built by hand (the style guide and specs).
- A dislodged banner entry carries its unit's coast.
- The order words take the supported fleet's coast as an added optional input. Without it they read as today, so a caller that doesn't pass it is unaffected.
- The banner and the nowhere-to-retreat sentence hold the province's abbreviation in the mono face when they use the full form, so they are built as markup the page does not escape.

### Interface Contracts

| Place | Today | Coast fleet |
|---|---|---|
| Picker choice, "Support which unit?" | "Fleet in Spain (SPA)" + power | "Fleet in Spain (SPA), south coast" + power |
| Picker trail | "Support → Fleet in Spain (SPA)" | "Support → Fleet in Spain (SPA), south coast" |
| Order words, support of a move | "Support Spain (SPA) to Gulf of Lyon (GOL)" | "Support Fleet in Spain (SPA), south coast, to Gulf of Lyon (GOL)" |
| Order words, support of a hold | "Support hold in Spain (SPA)" | "Support hold in Spain (SPA), south coast" |
| Result row, unit line | "Fleet in Spain (SPA)" | "Fleet in Spain (SPA), south coast" |
| Host's dislodged banner | "France's fleet in SPA was dislodged. ..." | "France's fleet in Spain (SPA), south coast, was dislodged. ..." |
| Nowhere to retreat | "Your fleet in SPA has nowhere to retreat, ..." | "Your fleet in Spain (SPA), south coast, has nowhere to retreat, ..." |

The words reach these pages: the seat page (results and the nowhere-to-retreat line), the order screen and picker (a seat's own and stepped-in), and every page that draws results (seat, host, results, replaced results).

## Non-Functional Requirements

### Performance

- No new query and no new adjudication. The coast is read from a position already loaded.

### Security

- `docs/behavior/secrecy.md` holds unchanged. Unit positions are public at the table and already shown by the picker; nothing new comes from an order.

### Reliability

- A support that names a province with no unit (possible only for a void or stale order) is worded as today and never fails the page.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A support order whose supported province holds no unit in the position | Today's words, no coast |
| A result row whose unit is absent or another power's | "Order for ...", no coast |
| A stored result from an older gem release (hash form) | Coast read from the stored position's hash; a unit without a coast reads as today |

## Open Questions

The spec is approved with these three points pending the maintainer's answer; it is written to the recommendations until then. No code that depends on a point is written before its answer. The coordinator's recommendation on point 1 differs: coast only, without "Fleet in".

- Pending (maintainer), point 1: Support words name no unit type today. Recommended: add "Fleet in" only for a supported coast fleet ("Support Fleet in Spain (SPA), south coast, to ..."), and keep "Support hold in Spain (SPA), south coast" for a hold. Alternative: no "Fleet in" ("Support Spain (SPA), south coast, to ..."). Asked of the coordinator.
- Pending (maintainer), point 2: The banner and the nowhere-to-retreat line use the short "in SPA" form. Recommended: the board words for a coast fleet only, as in AC-3.4 and AC-4.1. Alternative: keep the short form and add the coast ("Your fleet in SPA, south coast, has ..."). Asked of the coordinator.
- Pending (maintainer), point 3: The Issue lists the host's reveal page, which names no unit. Recommended: change nothing there; the host's revealed results and banners carry the coast. Asked of the coordinator.

## Out of Scope (Future Considerations)

- The coast in refusal sentences.

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-12-24 | Initial approved spec, with three wording points pending |
