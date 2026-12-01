# Feature 045: Upgrade to adjudicator-v0.3.0

**Status:** Approved
**Version:** 1.0.2
**Created:** 2026-11-30
**Last Updated:** 2026-11-30
**Issue:** #45
**Branch:** `web/45-gem-0.3.0`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.2 | 2026-11-30 | Patch after the implementation review: AC-5.3 quotes spec 025's AC-8.1 as "one row for each tag"; Known limits names three more sentences that are #46's (`coast_required`, `coast_not_allowed` and `no_such_unit` assume a move and a unit, and the gem gives them for builds and retreats too); the results helper takes the position that was adjudicated. No scope change |
| 1.0.1 | 2026-11-30 | Patch while planning, approved with the plan at Gate B: (1) `load_order` builds an order from a hash with the gem's `from_h`, which already takes all nine classes, so AC-2.2's hash half is true today and its red half is the order *object* pass-through; D3's remark about "couldn't be read" is corrected, because a build order in a movement phase is refused by the check as `wrong_phase` already, and AC-4.4's red is the sentence only; (2) AC-4.2 stores results made by the real engine, through a new helper `revealed_phase_with_result`, and the existing fixture builder is not changed (D8). No scope change |
| 1.0.0 | 2026-11-30 | Approved at Gate A by the coordinator under the maintainer's delegation (round 2 of the Fable review approved), with D4 (keep and reword the paradox banner) and D2's close decision (this pull request closes #134 only; #135 and #144 stay open with a comment listing what remains for #46) |
| 0.2.0 | 2026-11-30 | Changed after the first Fable review (2 blocking, 9 non-blocking, all taken): the styleguide's every-tag check becomes a subset check (D5, D8); AC-5.3 names the text spec 025 really has, and AC-5.4 the third Known limit of 029; amendments for specs 023 and 082 and `docs/design-system.md` (AC-5.5); AC-2.2 and AC-2.3 trace to the files that hold the loader and column examples; AC-4.3 exempts the sentences with no unit; the paradox sentence and the two new words are fixed here (D4, D5); the results fixture gets a helper for real results (D8); the #144 comments and two "must do" bullets get their own rows (D2); the order-words and retreat-row gaps are named for #46 |
| 0.1.0 | 2026-11-30 | First draft, for review and Gate A |

## Problem Statement

The gem's 0.3.0 release, tagged `adjudicator-v0.3.0`, adds the retreat and adjustment phases, the step between phases, the solo victory and settled convoy paradoxes. It also changes promises the app was built on: `TA.adjudicate`, `TA.check` and `TA.legal_orders` now take retreat and adjustment positions; `:wrong_phase` means more than it did; there are two new results (`:disbanded`, `:ignored`) and eight new rejection reasons; `:disrupted` can come with a fleet that was not dislodged; and the outcomes of a convoy paradox are now specified. Three open "Interface change" Issues (#134, #135, #144) say what the app must do about these when it upgrades.

Today the app pins 0.2.0. One of its specs, `spec/models/rules_engine_adjudicate_spec.rb` ("raises InvalidInput for a position outside the movement phase"), expects a raise that 0.3.0 no longer gives, so the "Early warning" job has been red on that line since #36. Several app texts and tables are about to be wrong or to raise: the paradox warning says the outcomes "can't be trusted" when the gem now specifies them; `OutcomeHelper` reads its words with `fetch`, so a `disbanded` or `ignored` outcome would raise `KeyError`; `RulesEngine` refuses the three new order classes; and the sentence for `:wrong_phase` says "movement phase".

This feature moves the pin to the tag and makes the **existing movement-phase game** correct against 0.3.0's changed promises. It does not play the new phases. That is #46, which comes after this one and needs the upgraded engine.

## Goals

- `Gemfile` and `Gemfile.lock` pin `adjudicator-v0.3.0`.
- `RulesEngine` and its specs are correct for every item under "Changed" in the gem's 0.3.0 `CHANGELOG.md`.
- A revealed movement phase is read correctly: a convoy that was set aside by the paradox rule but not dislodged is shown as "Convoy disrupted" and not as dislodged, and the paradox warning no longer says the outcomes can't be trusted.
- No outcome the gem can produce, in any phase, can make a results page raise, and no order the gem can refuse gets the generic refusal sentence by mistake.
- Every item of #134, #135 and #144 is accounted for in this spec (D2): fixed here, not applicable to the app (with the reason), or handed to #46 by name.
- The "Early warning" job is green for this branch, or the PR says exactly what is still red and why.

## Non-Goals

- Anything that makes a retreat or adjustment phase playable: pickers for retreats, builds and disbands; the per-power build screen; host step-in for those phases; the phase sequence; the solo-victory screen; results text for those phases. These are #46.
- **`TA.next_phase` and the phase sequence.** `RulesEngine.next_movement_position` stays as the playtest's own rule (spec 022 D3, spec 027), unchanged in behavior. #45 does not move any part of it onto `TA.next_phase`, `TA.capture_centers` or `TA.adjustment_counts`, so the sequence players see does not change in this pull request. The maintainer's rule for this run is one sequencing change, in #46.
- New `RulesEngine` wrappers for `TA.retreat_options`, `TA.legal_builds`, `TA.adjustment_counts`, `TA.capture_centers` and `TA.next_phase`. None is needed by a spec of this feature, so none is added. #46 adds what it uses.
- A data migration. Stored results from 0.2.0 are the same hash form (`format` 1), and the gem's 0.3.0 `from_h` reads them (D6).
- Any change to `adjudicator/`, `.github/` or the root files.

## Users and Context

**Primary users:** The table at the playtest. The host and the players still play movement phases only and settle retreats and builds by hand with the position editor (spec 027). What they must see is: results that are right, a convoy shown for what it was, and no new crash.
**Secondary users:** The agent who builds #46, who needs the upgraded engine behind `RulesEngine` and a clear list of what is left for them.

## Decisions

**D1. The scope line with #46.** #45 moves the pin and makes the app correct against what 0.3.0 changed; #46 plays the new phases. Concretely:

| #45 (this feature) | #46 (play retreats and adjustments) |
|---|---|
| The pin | Retreat, build and disband pickers; the build screen per power |
| `RulesEngine`: the nine order classes; the adjudicate and loader specs | Wrappers for `retreat_options`, `legal_builds`, `adjustment_counts`, `capture_centers`, `next_phase`, if it uses them |
| Words for the two new results; sentences for the eight new reasons and the wider `:wrong_phase` | The phase sequence, built on `TA.next_phase` (and its comments on #144), and the solo-victory screen |
| `:disrupted` and `dislodged` on a revealed movement phase; the paradox warning | Results text and rows for retreat and adjustment phases (D2) |
| Amended specs 019, 022, 023, 025, 029 and 082 | `Phase` and `Seat` handling of orders that are not tied to a unit (a build) |

The maintainer's delegate (the coordinator) confirmed this split, and that `TA.next_phase` stays out of #45 even partly. The first comment on #144 (the note for this upgrade about #38) says that #45 "should move the app's own next-phase logic onto `TA.next_phase`". That is therefore handed to #46, on purpose, and the pull request says so.

**D2. The Interface change Issues, item by item.** "Fixed" means by this feature with a test. "Not applicable" says why. "#46" names the item that #46 carries.

*#134 (`:disrupted` without `dislodged`).*

| Item | Answer |
|---|---|
| Show "disrupted" for a convoy that was set aside but not dislodged; read `dislodged`, never infer it from `:disrupted` | **Fixed (verified).** The app already reads the flag: `OutcomeHelper#outcome_tags` adds the Dislodged tag from `row.dislodged` only, and the banners come from the stored position's dislodged units. A real-engine spec (DATC 6.F.16, which sets a fleet aside without dislodging it) proves a "Convoy disrupted" tag with no Dislodged tag and no dislodged banner (Story 3). |
| On a flagged board every outcome and the next position are now specified | **Fixed.** The paradox warning said the outcomes "can't be trusted" and told the host to settle the phase by hand. That is no longer true. D4 rewords it, and the existing 6.F.14 spec now asserts the outcomes (Story 3). |

*#135 (retreat phases).*

| Item | Answer |
|---|---|
| Changed 1: `TA.adjudicate` takes a retreat position (it raised) | **Fixed.** `rules_engine_adjudicate_spec.rb:43` expects a result for a retreat position (Story 2). The app never opens a retreat phase (every phase it opens is a movement phase), so no flow reaches this yet: **#46** builds that flow. |
| Changed 2: `TA.legal_orders` lists a dislodged unit's orders in a retreat position | **Not applicable here, #46.** The pickers call `RulesEngine.legal_orders` for movement positions only; nothing in the app asks for a retreat position's orders until #46's retreat picker. |
| Changed 3: `:bounced` is also a failed retreat (the unit is disbanded) | **Fixed.** "Bounced" is already a word, so a retreat row cannot raise. What a failed retreat row should say beyond that word is **#46** (results text for retreats). |
| Changed 4: `:wrong_phase` is about the order's class and the phase | **Fixed.** The sentence for `:wrong_phase` no longer says "movement phase" (D5). |
| Added: `Retreat` and `Disband` order classes | **Fixed.** `RulesEngine`'s order classes include them, so `load_order` accepts them (D3). |
| Added: `TA.retreat_options` | **#46.** |
| Added: the result `:disbanded` | **Fixed.** It gets a word (D5). |
| Added: reasons `:attacker_province`, `:occupied`, `:standoff` | **Fixed.** Each gets a sentence (D5). |
| Must do: offer `legal_orders` for each dislodged unit; skip units whose only order is a disband | **#46.** |
| Must do: check each order as entered with `TA.check` | **Fixed.** `Seat` already checks every order through `RulesEngine.check`; the three new reasons have sentences (D5). |
| Must do: reveal a retreat phase with `TA.adjudicate` and handle `:disbanded` and a bounced `Retreat` | The engine call is **fixed** (it works through `RulesEngine.adjudicate`); the words exist (D5). Revealing a retreat phase from the game flow is **#46**. |
| Must do: the next position stays in phase `:retreat`; the app builds the next position itself until #38 | **#46** (D1: `TA.next_phase`). |
| Must do: stop relying on the raise for a retreat position and on empty `legal_orders` | **Fixed** for the raise (spec `:43`); the app never relied on the empty list. |

*#144 (adjustment phases).*

| Item | Answer |
|---|---|
| Changed 1: `TA.adjudicate` takes an adjustment position | **Fixed.** The same spec expects a result for an adjustment position too (Story 2). The flow is **#46**. |
| Changed 2: `TA.legal_orders` gives a unit's `Disband` when its power has disbands due | **#46**, as Changed 2 of #135. |
| Changed 3: `:wrong_phase` is wider (a `Build` is an adjustment-phase order) | **Fixed**, with #135 Changed 4 (D5). |
| Changed 4: two orders of one power naming one province no longer raise in an adjustment phase | **Not applicable.** The app stores one order per seat, phase and province (`SavedOrder`), so two orders for one province cannot reach the engine. #46 keeps that key in mind for builds, which name a province but not a unit. |
| Changed 5: `TA::Adjudication` validation depends on the phase of its position | **Fixed (checked).** The app builds results only through `from_h`. A spec loads an adjustment-phase result hash that only 0.3.0 accepts and round-trips it through the loader and the stored column (Story 2). No app code changes. |
| Changed 6: `Disband` gains the result `:ignored` | **Fixed.** The word is added (D5). |
| Changed 7: ownership after a fall is `TA.capture_centers` | **#46** (D1). The app's playtest rule keeps ownership unchanged and the host corrects it by hand (spec 022 D3), as today. |
| Changed 8: an adjudicated adjustment position means the adjustment phase is over | **#46.** The flow is the app's. |
| Added: the `Build` class | **Fixed** (D3). |
| Added: the result `:ignored`; five new reasons (`:no_builds_due`, `:not_home_center`, `:center_not_owned`, `:fleet_not_allowed`, `:no_disbands_due`) | **Fixed** (D5). |
| Added: `TA::AdjustmentCount`, `adjustment_counts`, `capture_centers`, `legal_builds` | **#46.** `AdjustmentCount` has no hash form, so the app can't store it; #46 reads it and keeps only what it derives. |
| Must do: `capture_centers`, then `adjustment_counts`, skipping an adjustment phase when every count is zero | **#46** (with `TA.next_phase`'s `skipped`). |
| Must do: per-power build picker from `legal_builds`; unordered builds are not made | **#46.** |
| Must do: handle the results `:succeeded` for a `Build`, `:disbanded`, `:ignored`; implied `Disband`s with `submitted: false` come back sorted by province | The words are **fixed** (D5) and a results page must not raise on them (Story 4). The row text, which for an implied civil-disorder `Disband` would say "No valid order, so it held", is wrong for it and is **#46**. |
| Must do: after the reveal the position stays in phase `:adjustment`; the next position is spring of the next year | **#46.** |
| Code to look at: `OutcomeHelper::OUTCOME_WORDS` (`KeyError`) | **Fixed** (D5). |
| Code to look at: `RulesEngine::ORDER_CLASSES` lists six | **Fixed** (D3). |
| Code to look at: `Seat::REASONS` lacks the new reasons | **Fixed** (D5). |
| Code to look at: the text at `seat.rb:13` | **Fixed** (D5). |
| Code to look at: `PhaseResults` looks up a row's unit by `order["at"]`; a `Build` has no unit there | **Not a crash, rows for it are #46.** A row with no unit already draws (spec 025 D8). A spec confirms an adjustment-phase result and a retreat-phase result draw (Story 4). The text of those rows is **#46**: `order_words` returns nothing for a retreat, disband or build (an empty order line), a retreat row finds the attacker and not the dislodged unit in the position's units so it reads "Order for …", and a build's `unit_type` and `coast` are not shown. |
| Code to look at: `next_movement_position` keeps ownership and accepts only a retreat position | **#46** (D1). It is unchanged and says so in its comment. |
| Must do: check an order as entered with `TA.check` and handle the five new reasons | **Fixed.** `Seat` already checks every order through `RulesEngine.check`; the five new reasons have sentences (D5). |
| Must do: stop relying on the raise for an adjustment position, on empty `legal_orders` there, and on duplicates raising in that phase | **Fixed** for the raise (spec `:43`). The app never relied on the empty list, and never meets duplicates (Changed 4). |
| Comment 1 on #144: move the app's own next-phase logic onto `TA.next_phase` | **#46**, by the maintainer's rule (D1). |
| Comment 2 on #144: check `winner` before `position.phase` | **#46.** It is about reading `TA.next_phase`'s result. |
| Comment 2 on #144: adjudicate an adjustment phase even when no orders were submitted | **#46.** It is about the flow into `TA.next_phase`. The engine call itself works for an empty order list (Story 2). |

Close decision (for Gate A): **#134 is fully handled and this pull request closes it.** #135 and #144 each keep "what the app must do" items that are #46's (play and sequence the new phases), so this pull request does not close them. It leaves each open with a comment that lists exactly what remains and names #46, and #46 closes them. If the coordinator prefers to close #135 on the ground that its upgrade obligations are all met, that is a one-line change.

**D3. `RulesEngine` takes all nine order classes.** The list of order classes it accepts in `load_order` gains `Retreat`, `Disband` and `Build`. Nothing else in `RulesEngine`'s public interface changes: `adjudicate`, `check`, `legal_orders` and the four loaders pass through. A player can now send a retreat, disband or build order to a movement phase: it is refused with the `:wrong_phase` sentence, which it already was before this feature: `Seat` loads the order from its hash, which the gem accepts for all nine classes, and the check refuses it. What the list of classes changes is the pass-through of an order object that is not one of the six. Orders for units the seat does not have, or builds on an empty province, are still refused by `Seat` as before; making a build orderable is #46.

**D4. The paradox warning.** The gem now specifies every outcome of a flagged board (the Szykman rule's fleet-holds form; DATC 4.A.2, which is cited by number here and never quoted). The banner stays, with the same marker (`data-paradox`) and the same `warning` tone, because a table may play another paradox rule and the host should know a paradox was settled. Its text changes from "…so these outcomes can't be trusted. Settle this phase by hand." to a sentence that says what the engine did and that a table with another paradox rule can settle the phase by hand. The new sentence, written from scratch and free of the words spec 025 AC-7.3 forbids, is: "The rules engine found a convoy paradox in this phase and settled it with the Szykman rule: each convoying fleet caught in it counts as holding. If your table settles paradoxes another way, settle this phase by hand." *Recommended; Gate A confirms.* The alternative, removing the banner, loses the only sign that a paradox happened. A paradox result stored under 0.2.0 (its outcomes were then unspecified) shows the same sentence; see Known limits.

**D5. Words and sentences, all in one place each.**
- `OutcomeHelper::OUTCOME_WORDS` gains `disbanded` and `ignored`, so every result the gem can give has a word: eleven results plus "dislodged". No glyph is added (spec 082 D7 keeps four). The two words are "Disbanded" and "Not carried out". The styleguide's Results sample is unchanged: it shows ten tags and `styleguide_spec.rb` expected exactly the word table's values, so that one check becomes "every tag the sample shows is a word of the table, and the sample shows the four glyphed ones". The two new words join the sample in #46, which draws those rows.
- `Seat::REASONS` gains a sentence for each of `attacker_province`, `occupied`, `standoff`, `no_builds_due`, `not_home_center`, `center_not_owned`, `fleet_not_allowed` and `no_disbands_due`. The sentence for `wrong_phase` becomes about the kind of order and the phase, with no mention of "movement". Sentences for an order not tied to a unit (a build), and the one for `occupied`, which a retreat and a build both give, do not use the unit placeholders: `wrong_phase`, `occupied`, `no_builds_due`, `not_home_center`, `center_not_owned`, `fleet_not_allowed` and `no_disbands_due` name no unit; `attacker_province` and `standoff` do.

**D6. Stored results from 0.2.0.** No migration. A 0.2.0 result is a hash form the 0.3.0 gem still reads (`format` stays 1, no existing hash form changes, per the Changelog). A 0.2.0 paradox result (unspecified outcomes) also still loads. It simply shows the new paradox sentence. The only stored results are the playtest's own.

**D7. The early-warning job.** `early-warning.yml` triggers on a pull request only when `adjudicator/**` changes, so it will not start on this web-only pull request by itself. It is started by hand on the pushed branch (`gh workflow run early-warning.yml --ref web/45-gem-0.3.0`) and its run is linked in the pull request. It runs the app's specs against the gem's code in the same checkout, which is what the tag points at, so it should be green. If it is not, the pull request names what is red and why. It never blocks a merge.

**D8. Files touched.** The plan lists every file with its reason; the set is: `Gemfile`, `Gemfile.lock`; `app/models/rules_engine.rb` (the class list, and the comments that say "until 1.0 uses what gem 0.3.0 works out"); `app/models/seat.rb` (the sentences); `app/helpers/outcome_helper.rb` (the words); `app/views/results/_section.html.erb` (the paradox sentence); `app/models/phase_results.rb` (a comment that names gem 0.2.0); their specs, including `spec/support/results_fixtures.rb` (a new helper, `revealed_phase_with_result`, stores a result made by the real engine; `revealed_phase_with` is unchanged) and `spec/requests/styleguide_spec.rb` (D5); the specs this feature amends (019, 022, 023, 025, 029 and 082), `docs/design-system.md` ("the other six kinds") and `spec/docs/spec_amendments_spec.rb`; and the spec files under `spec/` named in the traceability table. Never `adjudicator/`.

## User Stories and Acceptance Criteria

### Story 1: The app uses the released gem

**As a** maintainer **I want** the pin on the 0.3.0 tag **So that** the app runs what was released

- [ ] **AC-1.1** Given `Gemfile` When read Then the tag is `adjudicator-v0.3.0` in the pinned branch and the `ADJUDICATOR_PATH` branch is unchanged (`spec/config/gemfile_pin_spec.rb`).
- [ ] **AC-1.2** Given `Gemfile.lock` When `BUNDLE_FROZEN=true bundle install` runs Then it succeeds and resolves `trucebearer-adjudicator (0.3.0)` from the tag (a proof command, not a spec).

### Story 2: The engine door matches the new promises

**As a** developer **I want** `RulesEngine` and its specs to say what 0.3.0 says **So that** nobody relies on a raise or a list that is gone

- [ ] **AC-2.1** (the first test written) Given a retreat-phase position and an adjustment-phase position, each with no orders When `RulesEngine.adjudicate` runs on each Then it returns a result for each (no raise), the retreat result's position is in the retreat phase, and the adjustment result's position is in the adjustment phase. A `nil` position, orders of the wrong class and a movement position with two orders for one province still raise `RulesEngine::InvalidInput` (`spec/models/rules_engine_adjudicate_spec.rb`, replacing the example at line 43).
- [ ] **AC-2.2** Given a hash form of each of the nine order classes (hold, move, move via convoy, support hold, support move, convoy, retreat, disband, build) When `RulesEngine.load_order` runs on it Then it returns an order of that class whose `to_h` equals the hash; and given an order object of each of the nine classes it returns that same object; a hash for any other `type`, and a value that is neither a hash nor an order, raise `RulesEngine::InvalidInput`.
- [ ] **AC-2.3** Given a stored-form result of an adjustment phase that only 0.3.0 accepts (two submitted outcomes for one power and province, the later `ignored`, and an implied `Disband` with `submitted` false) When it is loaded with `RulesEngine.load_adjudication`, saved in a phase's adjudication column and loaded again Then it equals the original and its stored text is the hash form with `format` 1.
- [ ] **AC-2.4** Given three results as hash forms: a movement result with `paradox` true, a retreat result with a `bounced` retreat and a `disbanded` outcome, and an adjustment result When each is loaded through `RulesEngine.load_adjudication` Then each loads, and a hash that breaks a 0.3.0 rule (an `ignored` outcome in a movement result) raises `RulesEngine::InvalidInput`.
- [ ] **AC-2.5** Given the existing movement-phase flow When `Phase#reveal!` runs on a movement phase Then it behaves as before (the next phase is the movement phase of D1's playtest rule): the spec 022 and 027 examples pass unchanged, and `RulesEngine.next_movement_position`'s behavior is unchanged (`spec/models/rules_engine_next_phase_spec.rb` passes unchanged).

### Story 3: A revealed movement phase is read correctly

**As a** host **I want** the results to say what the engine found **So that** I settle by hand only what needs it

- [ ] **AC-3.1** Given the DATC 6.F.16 position (a convoying fleet set aside by the paradox rule while both attacks on it bounce) with its orders saved through the seats and the phase revealed When the host page and a seat page are fetched Then the French fleet's convoy outcome has `result` "disrupted" and `dislodged` false in the stored result; its row shows the "Convoy disrupted" tag and no Dislodged tag; the host page has no `data-dislodged` banner; and each page has exactly one `data-paradox` warning.
- [ ] **AC-3.2** Given the DATC 6.F.14 position with its orders saved through the seats and the phase revealed When the stored result is read Then its convoy outcome is "disrupted" with `dislodged` true, its other three outcomes are the ones the gem documents for this case ("succeeded", "given", "no_route"), the host page has one `data-dislodged` banner for France's fleet, the fleet's row shows the Dislodged tag first and then "Convoy disrupted", and each page has one `data-paradox` warning.
- [ ] **AC-3.3** Given a stored result whose `paradox` is true When any results view is drawn Then it carries one `warning` banner marked `data-paradox` whose text is the sentence of D4 (compared in full in one spec, after the banner's "Warning: " lead word), does not include "can't be trusted", and passes the words scan of spec 025 AC-7.3; given `paradox` false there is none.
- [ ] **AC-3.4** Given any real movement result When the results pages are drawn Then `PhaseResults` is unchanged in behavior (it still reads only the hash form), and the existing results, secrecy and system specs pass, and no existing assertion is weakened; the existing specs change only where this spec says so: the 6.F.14 example of `real_results_spec.rb` (AC-3.2), the paradox examples of `results_spec.rb` and `results_partials_spec.rb` (AC-3.3), the fixture builder and new examples of `results_spec.rb` (AC-4.2), and the styleguide's every-tag check (D5).

### Story 4: No result and no refusal can raise

**As a** player **I want** no page to break on a result or reason the gem can now give **So that** the table is never stopped by a crash

- [ ] **AC-4.1** Given the gem's eleven results When `OutcomeHelper` is asked for the words of each Then each has a non-empty word and none raises; the words are "Disbanded" and "Not carried out" for the two new ones; `OUTCOME_WORDS.keys` equals the eleven results plus "dislodged" (`spec/helpers/outcome_helper_spec.rb`).
- [ ] **AC-4.2** Given a stored adjustment-phase result with a succeeded `Build`, an ignored `Build`, a disbanded `Disband` and an implied `Disband`, and a stored retreat-phase result with a succeeded `Retreat`, a bounced `Retreat` and a disbanded `Disband` When the host results page and a seat results page are fetched Then each answers 200 and every row shows the word of its result, with no `KeyError` and no 500 (the text of those rows beyond their tags is #46). The results are built from `RulesEngine.adjudicate` on a real retreat position and a real adjustment position, and stored with a new helper, `revealed_phase_with_result` (D8).
- [ ] **AC-4.3** Given each of the 25 rejection reasons the gem documents (the 17 of 0.2.0 and the eight new ones) When `Seat::REASONS` is read Then each has its own sentence (none falls to the generic "That order isn't legal."), each formats without error with the unit placeholders, each names the unit ("army in LON") except the seven of D5 that name none, and the sentence for `wrong_phase` does not contain the word "movement" (`spec/models/seat_orders_spec.rb`, extending the examples at lines 79 to 88).
- [ ] **AC-4.4** Given a player who saves a build order for the seat's own unit's province in a movement phase When the seat saves it Then the save is refused with the `wrong_phase` sentence and nothing is stored (the order is a gem order class now, so it is checked and not "couldn't be read").

### Story 5: Earlier specs are brought up to date

**As a** reader of specs 019, 022, 023, 025, 029 and 082 **I want** them to say what changed **So that** none describes the gem as it was

- [ ] **AC-5.1** Given spec 019 (now 1.3.0) When read Then its version moves to 1.4.0 and a changelog row says that "the six order types" of AC-2.5 and AC-4.2 and the six classes `load_order` tests are nine from gem 0.3.0, by spec 045, and that nothing else of the boundary changes.
- [ ] **AC-5.2** Given spec 022 (now 1.10.0) When read Then its version moves to the next free minor and a changelog row says that AC-5.6's "the gem may change this at 0.3.0" and D3's "until 1.0 uses what gem 0.3.0 works out" are settled by spec 045: gem 0.3.0 is in use, `next_movement_position` is unchanged, and the move onto `TA.next_phase` belongs to #46.
- [ ] **AC-5.3** Given spec 025 (now 1.3.0) When read Then its version moves to the next free minor and a changelog row says that, by spec 045, D6's paradox paragraph and AC-7.4's sentence are amended (the outcomes are specified, the warning's text changes, its marker and tone stand), D6's `disrupted` row and the nine-symbol lines (D6, AC-1.4 and the error table) read eleven, a `disrupted` fleet carries the Dislodged tag only when `dislodged` is true, and AC-8.1's "one row for each tag" is the subset check of D5.
- [ ] **AC-5.4** Given spec 029 (now 1.0.1) When read Then a changelog row (a patch) says that its Known limits about unspecified paradox outcomes, the absence of retreat and build phases, and a disrupted fleet carrying the Dislodged tag describe 0.2.0, and that spec 045 moved the pin to 0.3.0.
- [ ] **AC-5.5** Given specs 023 and 082 and `docs/design-system.md` When read Then spec 023's sentence that six order shapes "are all there is" and spec 082's and the design system's "the other six kinds" are amended by changelog rows (023 and 082) and an edit (the design system): the gem has nine order classes (the movement picker covers the six of the movement phase; the other three are #46) and eight outcome kinds show their word alone (`spec/views/glyph_partials_spec.rb`'s word-alone list gains `disbanded` and `ignored`).
- [ ] **AC-5.6** Given those six specs When `spec/docs/spec_amendments_spec.rb` runs Then one example each finds the row by its text "spec 045" and checks that the version line is that row's own version or a later one, as for the earlier amendments.

## Functional Requirements

### FR-1: The boundary

**Must:** every call to the gem stays in `RulesEngine`; `load_order` accepts the nine documented classes; `adjudicate`, `check` and `legal_orders` pass through unchanged; no gem class or constant is named outside `rules_engine.rb` (the boundary spec passes).
**Must not:** add a wrapper that no spec of this feature uses; change `next_movement_position`'s behavior; read a gem object in a view.

### FR-2: The results views

**Must:** draw every result the gem can give from `phase.adjudication.to_h` alone, with a word for each; show "dislodged" only from the outcome's `dislodged` flag; carry the reworded paradox warning.
**Must not:** raise on a retreat- or adjustment-phase result; infer "dislodged" from `:disrupted`.

### FR-3: The order refusals

**Must:** give each documented rejection reason its own sentence.
**Must not:** put a gem message, an order or a position in a sentence (spec 022's rule: a message never carries what was sent).

## Non-Functional Requirements

- **Secrecy.** Nothing here reads a saved order outside `Seat` and `Phase`, or shows one to another viewer before the reveal. The secrecy sweeps (spec 025 AC-5.x, spec 022 AC-7.8) pass unchanged.
- **Performance.** No new call per request: only a longer class list and two longer tables. The full suite runs in about the time it did before.
- **Compatibility.** The stored column keeps the gem's `format` 1.

## Error Scenarios

| Situation | Behavior |
|---|---|
| A player sends a retreat, disband or build order in a movement phase | The save is refused with the `wrong_phase` sentence; nothing is stored. |
| A player sends a build order for a province where the seat has no unit | Refused as before ("You have no unit in …"). Orderable builds are #46. |
| A results page reads a `disbanded` or `ignored` outcome | It shows its word; no error. |
| A 0.2.0 paradox result is read | It loads and shows the new paradox sentence. |
| The early-warning job is red after the pin | The pull request names the spec and the reason. |

## Known limits

- Retreats and builds are still made by hand by the host with the position editor (spec 027) until #46. The game flow never opens a retreat or adjustment phase.
- A results row for a civil-disorder `Disband` would read "No valid order, so it held" (spec 025 D8) if one were drawn. No flow draws one yet; #46 fixes it.
- Supply-center ownership after a fall is still corrected by the host (spec 022 D3) until #46.
- A paradox result stored under 0.2.0 had unspecified outcomes but now shows the sentence that says the engine settled it. Only playtest games hold one.
- Three existing sentences of `Seat::REASONS` assume a move and a unit: `coast_required`, `coast_not_allowed` and `no_such_unit`. The gem also gives those reasons for a build (no unit) and for a retreat, so #46 rewrites them when it makes those orders orderable (D2).
- A retreat, disband or build row would show an empty order line, and a retreat row "Order for …", if one were drawn (D2). No flow draws one yet; #46 does.

## Read first (the Issue's first "Done when" item)

The gem's `CHANGELOG.md` at the tag was read, section 0.3.0, "Added" and "Changed" (nine entries, all accounted for in D2). `adjudicator/docs/interface.md` and `adjudicator/docs/datc-compliance.md` were read; the app uses nothing beyond `interface.md`. The open Interface change Issues are #134, #135 and #144, with the two comments on #144 (comment 1, the note for #45 about moving onto `TA.next_phase`; comment 2, the `winner` check and the adjudication of an adjustment phase with no orders). Nothing else under `gh issue list --label interface` is open for the app.

## Open Questions

None blocking. Two points are for Gate A: the paradox warning's treatment (D4, recommended: keep and reword) and whether #135 is closed here (D2, recommended: no, #46 closes it).

## Out of Scope

Everything in the right-hand column of D1, and any change under `adjudicator/`.

## Traceability

| AC | Where it is checked |
|---|---|
| AC-1.1 | `spec/config/gemfile_pin_spec.rb` |
| AC-1.2 | `BUNDLE_FROZEN=true bundle install` |
| AC-2.1, AC-2.4 | `spec/models/rules_engine_adjudicate_spec.rb` (AC-2.1 written first, it is the example that is red today) |
| AC-2.2 | `spec/models/rules_engine_spec.rb` (the loader examples) and `spec/models/stored_gem_objects_spec.rb` (the order column) |
| AC-2.3 | `spec/models/stored_gem_objects_spec.rb` (the adjudication column) |
| AC-2.5 | `spec/models/phase_reveal_real_engine_spec.rb`, `spec/models/rules_engine_next_phase_spec.rb`, `spec/models/phase_reveal_spec.rb` (unchanged) |
| AC-3.1, AC-3.2 | `spec/requests/real_results_spec.rb` |
| AC-3.3 | `spec/requests/results_spec.rb`, `spec/views/results_partials_spec.rb` (sentence in full) |
| D5's styleguide check | `spec/requests/styleguide_spec.rb` |
| AC-3.4 | The whole results, secrecy and system suites, and review |
| AC-4.1 | `spec/helpers/outcome_helper_spec.rb` |
| AC-4.2 | `spec/requests/results_spec.rb`, with `spec/support/results_fixtures.rb` |
| AC-4.3, AC-4.4 | `spec/models/seat_orders_spec.rb` |
| AC-5.1 to AC-5.6 | `spec/docs/spec_amendments_spec.rb`; AC-5.5's word-alone claim also in `spec/views/glyph_partials_spec.rb` |
