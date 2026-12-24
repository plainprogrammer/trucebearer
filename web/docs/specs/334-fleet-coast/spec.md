# Feature 334: Name a fleet's coast in the order list

**Type:** bounded
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-24
**Branch:** `web/334-fleet-coast`

## Problem

A fleet in Spain, Bulgaria or St Petersburg stands on one coast, and the coast decides where it can go. The unit rows on the order screen and the unit line on the order picker leave it out ("Fleet in St Petersburg (STP)"), while "Check the board" on the seat page names it for the same unit.

## Acceptance Criteria

### The order list

- [ ] **AC-1.1** Given a seat with a fleet on any of the six coasts (Bulgaria east or south, Spain north or south, St Petersburg north or south) When its order screen is drawn Then that unit's row names the unit as "Check the board" does for it, for example "Fleet in St Petersburg (STP), south coast"
- [ ] **AC-1.2** Given an army in Bulgaria, Spain or St Petersburg When the order screen is drawn Then its row reads "Army in Spain (SPA)" (and likewise), with no coast
- [ ] **AC-1.3** Given a retreat phase with a dislodged fleet on a coast that has a retreat, or an adjustment phase with a disband due from a power with a fleet on a coast When the order screen is drawn Then that unit's row names the coast and does not say "dislodged"
- [ ] **AC-1.4** Given a host stepped into a seat with a fleet on a coast When the stepped-in order screen or picker is drawn Then it names the coast as the seat's own pages do

### The order picker

- [ ] **AC-2.1** Given a fleet on a coast When any picker step for it is drawn (What should it do?, Move where?, Support which unit?, and so on) Then the unit line above the choices names the unit with its coast, in the same words as its row
- [ ] **AC-2.2** Given an army in a split-coast province, or any unit elsewhere When a picker step is drawn Then the unit line has no coast and is worded as before

### Fit at phone width

- [ ] **AC-3.1** Given a 360 pixel wide viewport and a fleet on St Petersburg's south coast (the longest unit line there is) with the saved order "Support Gulf of Bothnia (BOT) to Livonia (LVN)" When the order screen and a picker step are drawn Then the page does not scroll sideways; the row, its unit line and the picker's unit line each have `scrollWidth <= clientWidth`; and nothing is cut off or ellipsized, so the coast words are all visible. Text may wrap onto a further line

## Contracts

- The words come from one place: the helper that words "Check the board" (`BoardCheckHelper#board_unit_words`, without its dislodged mark). No view writes the coast wording again. The province abbreviation stays in the mono face.
- A unit without a coast is worded exactly as before, on every screen.
- The style guide gains no new sample: the component looks the same, and the phone-width spec covers the wrapped row.
- `spec/system/whole_game_spec.rb` finds rows by their exact words, so it and its script parser (`spec/support/whole_game.rb`) learn the coast of the unit being ordered.
- No change to orders, routes, stored data, JavaScript, stylesheets (unless AC-3.1 needs one) or the rules engine boundary.
- `docs/behavior/orders.md` states that a unit row and the picker's unit line name the unit as "Check the board" does, without "dislodged" (every unit on a retreat screen is a dislodged one, and the lead says so); `docs/design-system.md`'s "Unit row" entry says the coast is shown; `CHANGELOG.md` records it under "Unreleased".

## Out of Scope

- A coast on any other unit named in words: the supported or convoyed unit in picker choices and in the picker's trail, order words ("Support ... to ..."), the line for a dislodged unit with nowhere to retreat, results and history, the host's reveal page. The Issue names the order list and the picker heading.
- The position editor's own coast wording, which already names the coast.
- The words and layout of "Check the board".
