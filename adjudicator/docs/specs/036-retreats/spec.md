# Feature 036: Adjudicate retreat phases

**Status:** Approved
**Version:** 1.1.1
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #36
**Branch:** `adjudicator/36-retreats`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-11-29 | Initial draft |
| 1.1.0 | 2026-11-29 | Folded in the Gate A review (round 1, approve with changes, three blocking):<br>• D7 counts legal retreat orders only, so an illegal retreat can't bounce a legal one (6.H.10); new AC-5.11.<br>• D1 now lists a third changed promise (`legal_orders` is no longer empty in every retreat position), and D3 is marked as a change (`:bounced` for a retreat disbands the unit, where `interface.md` defines it as "the move didn't happen").<br>• AC-9.2 names every section of `interface.md` and every `ruleset.md` row that becomes false.<br>• 6.H.13 and 6.H.14 are no longer cited for `:wrong_phase`; 6.H.3 and 6.H.13 are `:not_reachable`.<br>• The retreat step of 6.F.7 becomes an eighteenth fixture and leaves the "DATC scope" exceptions.<br>• New ACs for `TA::Adjudication` validation (AC-8.5) and for mixed-class duplicate orders; AC-5.4, AC-7.2 and the `:occupied` rule are made literal |
| 1.1.1 | 2026-11-29 | Gate A approved by the coordinator under the maintainer's delegation; no second review round. D1 to D10 accepted. Status is now Approved. Notes for the plan: open the "Interface change" Issue (label `web`) when the pull request is ready; #37 starts only after this merges, so `Order::Disband` is fixed here; the pull request says the gem has no linter |

## Problem Statement

`docs/interface.md` promises retreats in 0.3 and stops there: its "Retreats" section reads "Coming in 0.3", `TA.adjudicate` ends a movement phase with a retreat-phase position (dislodged units, each with `attacker_from` and `by_convoy`, and the provinces left empty by a standoff), and `TA.adjudicate` refuses to take that position any further. Until this feature, the app can't offer a dislodged unit its retreats, can't check a retreat order, and can't resolve the retreat phase. The playtest gets round it by having the host edit the position by hand (`docs/architecture.md`, "Targets"). Release 1.0 needs the gem to do it.

The Issue is a placeholder. It names four pieces: retreat options for each dislodged unit, checking retreat orders, legal retreat orders for the order pickers, and resolving the phase, all tested by DATC 6.H. This spec gives them shape. It follows the movement entry points of 0.1.0 and 0.2.0 (`TA.check`, `TA.legal_orders`, `TA.adjudicate`), and it uses what `docs/ruleset.md` already settles: 4.A.5 (a unit dislodged by a sea-borne attack may retreat to the attacker's origin, recorded as `by_convoy`) and the 6.H definition of a standoff.

## Goals

- A caller can ask what a dislodged unit may do: its retreat options (the provinces and coasts it may go to), the legal orders for it, and whether one given order is legal, with a reason when it isn't.
- A caller can resolve a retreat phase: give the retreat orders, get an outcome for each, and get the position with every dislodged unit either placed or gone.
- All 17 DATC 6.H cases, and the retreat step of 6.F.7, are fixtures in the spec folder, written in our own words and named by section number. Each starts from the movement phase, so the standoff and `by_convoy` facts that the retreat phase depends on are produced by `TA.adjudicate` and not written by hand.
- The new entry points follow the style and guarantees of the movement ones: value objects with a hash form, an exact agreement between listing and checking, and a broken rule shown as a result, never as an exception.
- `docs/interface.md` says exactly what the retreat entry points take and return. `docs/ruleset.md` records each new choice.

## Non-Goals

- **Adjustments (#37):** builds, disbands for civil disorder, adjustment counts. The one thing shared with #37 is the name of the `Disband` order class (see Decision D2).
- **The next phase (#38):** the new season and phase, advancing the year, and the supply-center ownership update that follows a fall. The position this feature returns is the input #38 takes (see Decision D5).
- **Convoy paradoxes (#39)** and the movement resolver. A retreat position built from a paradox case is outside this feature.
- **The release (#41).** The changes go under "Unreleased" in `CHANGELOG.md`.
- **Anything in `web/`.** The app side learns of the changes through the "Interface change" Issue this feature opens (see FR-6).
- **A map other than the classic one.**
- **Reading or reproducing the DATC's text.** Cases are cited by number only.

## Users and Context

**Primary users:** the app. In the retreat phase it fills the order pickers for each dislodged unit (legal orders), checks an order as it is entered, and, when the host reveals the phase, adjudicates it. The app needs to know that a unit has no options at all, so that it can skip entering orders for it (DATC 6.H.16).

**Secondary users:** the maintainer, who reads `docs/interface.md` and expects every example in it to run; and the agents building #37 and #38, who rely on the shape of the retreat result.

**Usage context:** a retreat phase has few units: usually between zero and four dislodged, at most about a dozen in an extreme game. Every call is fast, so this feature has no performance target beyond "no measurable cost".

## Decisions made in this spec

Each decision answers a question the Issue leaves open. The ones that change something `docs/interface.md` already promises are marked **(changes)**, and are the ones the "Interface change" Issue lists.

**D1. The phase picks the rules; the entry points stay the same. (changes)** `TA.check`, `TA.legal_orders` and `TA.adjudicate` each handle the retreat phase as well as the movement phase. The position's `phase` says which rules apply. Only one thing is new as an entry point: `TA.retreat_options`. The alternative, `check_retreat`, `legal_retreat_orders` and `adjudicate_retreats` beside the old three, changes nothing already promised but doubles the surface the app must call. Three things the contract says today change under D1: `TA.adjudicate` on a retreat position raises today and gives a result from 0.3; `TA.legal_orders` is empty today for every position that isn't in the movement phase, and from 0.3 it lists the orders of a dislodged unit in a retreat position; and `:wrong_phase` is reworded (see D4).

**D2. Two new order classes: `Order::Retreat` and `Order::Disband`.** A retreat order is `Retreat(power, at, destination)`, where `destination` is a `TA::Location`, so a fleet can name the coast it retreats to, as for a move. A `Disband(power, at)` order is the explicit choice to remove the unit. It exists so that a picker can offer "disband" and the outcome can say it was ordered. Its fields (`power`, `at`) are the same ones #37's disband order needs, so #37 may reuse the class; this feature defines it for the retreat phase only.

**D3. Retreat results reuse the movement results and add one. (changes)** A `Retreat` outcome is `:void`, `:bounced` (another unit retreats to the same province, so every one of them is disbanded) or `:succeeded`. A `Disband` outcome is `:void` or the new `:disbanded`. In a retreat phase every `dislodged` flag on an outcome is `false`: nothing is dislodged in a retreat phase. Reusing `:bounced` changes two lines of the contract: `:bounced` is defined today as "the move didn't happen" (the unit stays), where a bounced retreat destroys the unit; and "no two different conditions share a symbol" now holds per order class, since the class tells a bounced retreat from a bounced move. A new symbol would buy nothing, because an outcome always carries its order.

**D4. Three new rejection reasons, and a wider `:wrong_phase`. (changes)** `:attacker_province`, `:occupied` and `:standoff`. `:wrong_phase` now means "the order's class doesn't belong to the position's phase": the six movement orders belong to the movement phase, `Retreat` and `Disband` to the retreat phase, and nothing belongs to the adjustment phase yet. For the six movement orders in a movement, retreat or adjustment position the answer is exactly what it was.

**D5. After a retreat phase the position stays in `:retreat`, with nothing pending.** The next position has the same season, year and phase `:retreat`, `dislodged_units: []` and `standoffs: []`; every surviving and retreated unit is in `units`; ownership is untouched. This mirrors 0.2.0, whose movement result is a retreat-phase snapshot in which it is the caller who advances the phase. A retreat-phase position with an empty `dislodged_units` is the one state that means "this retreat phase is over", however it arose: after resolving the phase, or from a movement phase that dislodged nobody. #38 takes exactly such a position and works out the next season, phase and year (and, after a fall, the ownership change). Resolving a position that is already settled is allowed and returns the same units with no outcomes.

**D6. A unit with no legal order is disbanded.** A dislodged unit whose owner gave no order, or only orders that fail checking, follows an implied `Disband`: an outcome with `submitted: false`, listed after the submitted ones, sorted by province. A void order has no effect, like in the movement phase (4.E.1).

**D7. Legal retreats to one province all fail, whatever the coasts.** Void is tried first, as for every order: an order that fails checking is `:void` and takes no part. When two or more *legal* retreat orders name the same destination province, even with different coasts, each of them is `:bounced` and each unit is disbanded (DATC 6.H.7, 6.H.8). So an illegal retreat can never bounce a legal one (DATC 6.H.10).

**D8. `TA.retreat_options(position, unit)` is the one place the retreat rule lives.** It returns the destinations a dislodged unit may retreat to as `TA::Location`s. Checking decides legality with the same rule, and the legal orders are a `Disband` and one `Retreat` for each option. So the three can't disagree.

**D9. Format stays `1`.** No existing hash form changes: the two order classes, the new result symbol and the new reasons are additions to sets. A 0.3 value that uses one of them can't be read by 0.2.0, which is expected for an addition.

**D10. The input contract is the movement one.** Two orders from one power naming one province in `at` raise `TA::InvalidInput`, in either phase (4.D.3, as in `ruleset.md`). Every order must be one of the eight classes. An order of a class the phase doesn't take is void, never an exception.

## The rule for a retreat

A dislodged unit may retreat to a location when all of these hold, and each failing one gives the reason in brackets, tried in this order:

1. It isn't the unit's own province (`:own_province`).
2. The unit can reach it in one step by its own movement: an army by land, a fleet from the coast it stands on. A convoy never carries a retreat (`:not_reachable`; DATC 6.H.13).
3. The coast fits, as for a move: an army names none (`:coast_not_allowed`), a fleet going to a split-coast province names a coast it can reach (`:coast_required`, `:coast_unreachable`). Taken strictly, like `ruleset.md` 4.B.2 and 4.B.6.
4. It isn't the province the attack came from (`:attacker_province`; DATC 6.H.5, 6.H.10), unless the attack was `by_convoy`, when the origin is a province like any other (4.A.5; DATC 6.H.11, 6.H.12). The whole province is closed, so the attacker's other coast is too (DATC 6.H.15, 6.H.16).
5. No unit of `units` stands there (`:occupied`). Only `units` is looked at: a dislodged unit's own province is never a destination, so a dislodged unit can't block one.
6. It isn't a province left empty by a standoff (`:standoff`; DATC 6.H.6). A standoff closes the whole province, so both coasts of a split-coast province are closed (DATC 6.H.17).

A province that a dislodged unit's own earlier attack left empty is not a standoff and is open (DATC 6.H.9), and a retreating unit can never stop a rival from retreating where it stood (DATC 6.H.9, 6.H.10); both follow from the standoff definition in `ruleset.md`.

## Interface (what this feature adds to `docs/interface.md`)

```ruby
TA.retreat_options(position, unit)    # => Array of TA::Location (sorted by province, then coast)
TA.check(position, order)             # order may now be Order::Retreat or Order::Disband
TA.legal_orders(position, unit)       # in a retreat position, for a dislodged unit
TA.adjudicate(position, orders)       # position may now be in the retreat phase
```

### `Order::Retreat` and `Order::Disband`

```ruby
O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas)).to_h
# => {"format" => 1, "type" => "retreat", "power" => "italy", "at" => "mar", "destination" => {"province" => "gas", "coast" => nil}}
O::Disband.new(power: :italy, at: :mar).to_h
# => {"format" => 1, "type" => "disband", "power" => "italy", "at" => "mar"}
```

`at` is the province the unit was dislodged from, a province field. `TA::Order.from_h` accepts `"retreat"` and `"disband"`.

### `TA.retreat_options(position, unit)`

`unit` is a `TA::Unit` that a dislodged-unit entry of the position holds: the same power, type and location. It returns the locations the unit may retreat to under the rule above, sorted by province and then coast. An empty list means the unit has nowhere to go and will be disbanded. It returns `[]`, without raising, when the position isn't in the retreat phase or the unit isn't a dislodged unit of the position (a unit in `units` is not). A `position` that isn't a `TA::Position` or a `unit` that isn't a `TA::Unit` raises `TA::InvalidInput`.

### `TA.check` for retreat orders

`TA.check(position, order)` takes `Order::Retreat` and `Order::Disband` besides the six movement orders. Every order first needs a position in the phase its class belongs to, then a dislodged unit at `at`, and that unit to belong to `power`. Reasons, in precedence order:

| Order type | Reasons, in precedence order |
|---|---|
| every order, checked first | `:wrong_phase`, `:no_such_unit`, `:foreign_unit` |
| Retreat | `:own_province`, `:not_reachable`, `:coast_not_allowed`, `:coast_required`, `:coast_unreachable`, `:attacker_province`, `:occupied`, `:standoff` |
| Disband | none further |

For a retreat order, `:no_such_unit` means no dislodged unit stands at `at`, so a unit that wasn't dislodged is `:no_such_unit` too. A `Retreat` is legal exactly when its destination is one of the unit's retreat options.

### `TA.legal_orders` in a retreat position

For a dislodged unit of a retreat-phase position, the list is the `Disband` first (the order the unit follows when nobody orders it), then one `Retreat` for each retreat option, by destination province and then coast. Every listed order passes `TA.check`, and every `Retreat` or `Disband` for the unit that passes is listed. For a unit that isn't a dislodged unit of the position, or in any other phase, the list is empty, as it is today.

### `TA.adjudicate` for the retreat phase

`TA.adjudicate(position, orders)` takes a position in the retreat phase and an array of orders. Each dislodged unit follows its owner's legal order for it, or else an implied `Disband` (D6). Legal retreat orders that name one destination province all bounce (D7). The result is a `TA::Adjudication`: `outcomes` (the submitted orders in the order given, then one implied disband for each dislodged unit with no legal order, by province), `paradox: false`, and the position after the phase (D5). The outcomes of a retreat phase have only the results of D3; a movement order given in a retreat phase is `:void` and has no effect (DATC 6.H.1, 6.H.2, 6.H.4).

It raises `TA::InvalidInput` for an argument of the wrong class, for a position in the adjustment phase (until #37), and for two orders from one power that name one province. Nothing else raises.

## User Stories

Every acceptance criterion is verified by a passing spec in this pull request, except those marked (review), which the implementation review and the pull request check.

### Story 1: The first example

**As an** app developer
**I want** to ask what a dislodged unit may do
**So that** the picker has something to show

- [ ] **AC-1.1** Given the retreat position after France's army in Gascony takes Marseilles by convoy, with support from Burgundy, and dislodges Italy's army (the situation of DATC 6.H.11) When `TA.retreat_options(position, italian_army)` is called Then it is the locations of `gas`, `pie` and `spa` in that order (Burgundy is occupied), and it includes Gascony because the attack was `by_convoy`. This is the first spec written; it fails until `TA.retreat_options` exists
- [ ] **AC-1.2** Given the same position When `TA.legal_orders(position, italian_army)` is called Then the first order is `O::Disband.new(power: :italy, at: :mar)`, followed by one `O::Retreat` per option in the same order as the options
- [ ] **AC-1.3** Given a dislodged unit that has no option (DATC 6.H.16: a fleet dislodged in Portugal, whose only neighbors are the attacker's province and an occupied sea) When it is asked for its options Then the list is `[]`, and its legal orders are the `Disband` alone

### Story 2: Retreat options

**As an** app developer
**I want** the exact set of places a unit may retreat to
**So that** a player is never offered a retreat that fails

- [ ] **AC-2.1** Given a dislodged unit with open neighbors When its options are listed Then each option is a neighbor the unit reaches in one step, an army's options name no coast, and a fleet's options name the coast when the province has split coasts, one entry for each coast it can reach and none without a coast
- [ ] **AC-2.2** Given the situation of 6.H.5, 6.H.10 and 6.H.15 (attack not by convoy) When options are listed Then the province the attacker came from is not an option, and in 6.H.15 neither coast of it is
- [ ] **AC-2.3** Given 6.H.6 and 6.H.17 (standoffs, the second with both coasts in a split-coast province) When options are listed Then the standoff province is not an option, with neither coast
- [ ] **AC-2.4** Given a province in which a unit stands after the moves When options are listed Then it is not an option; and given a province the dislodged unit's own attack left empty (6.H.9) Then it is an option
- [ ] **AC-2.5** Given a fleet dislodged from a split coast (for example Bulgaria's east coast) When options are listed Then they are the places that fleet reaches from that coast only, and the same province's other coast is never listed
- [ ] **AC-2.6** Given a position that isn't in the retreat phase, a unit that is in `units` and not dislodged, a unit that isn't on the board, and a unit that is one coast away from a dislodged fleet in the same province When options are listed for each Then each result is `[]`
- [ ] **AC-2.7** Given an argument that isn't a `TA::Position`, or a unit that isn't a `TA::Unit` When `TA.retreat_options` is called Then it raises `TA::InvalidInput` and the message includes the argument

### Story 3: Checking a retreat order

**As an** app developer
**I want** one order checked as it is entered
**So that** a player sees at once why an order is refused

- [ ] **AC-3.1** Given a retreat position and a legal retreat order, and a `Disband` for a dislodged unit When each is checked Then `legal` is `true` with no reasons
- [ ] **AC-3.2** Given one illegal retreat order for each of the eleven reasons that `Retreat` can give (`:wrong_phase`, `:no_such_unit`, `:foreign_unit`, `:own_province`, `:not_reachable`, `:coast_not_allowed`, `:coast_required`, `:coast_unreachable`, `:attacker_province`, `:occupied`, `:standoff`) When each is checked Then it gives exactly that one reason
- [ ] **AC-3.3** Given an order that fails several conditions When checked Then the reason is the first in the precedence table, and `:wrong_phase` is never given with another reason
- [ ] **AC-3.4** Given a retreat order in a movement position, and a `Disband` in a movement position When checked Then `:wrong_phase`; and given each of the six movement orders in a retreat position, from a unit in `units` or a dislodged unit, When checked Then `:wrong_phase` (DATC 6.H.1, 6.H.2, 6.H.4)
- [ ] **AC-3.5** Given a retreat order for a unit in `units` that wasn't dislodged When checked Then `:no_such_unit`
- [ ] **AC-3.6** Given an order of any class, and a position in the adjustment phase When checked Then `:wrong_phase`
- [ ] **AC-3.7** Given a value that isn't an order of the eight classes, or a position that isn't a `TA::Position` When `TA.check` is called Then it raises `TA::InvalidInput`
- [ ] **AC-3.8** Given the checks of the six movement orders that pass today (the existing check specs) Then they pass unchanged

### Story 4: Legal orders and agreement with checking

**As** the maintainer
**I want** the list and the checker proved to say the same thing
**So that** a player can't pick an order the adjudicator then refuses

- [ ] **AC-4.1** Given every dislodged unit of each sampled retreat position When its legal orders are listed Then every listed order passes `TA.check`, and every `Retreat` to any of the 81 locations, and the `Disband`, that passes `TA.check` for the unit is listed. The samples are the 17 DATC 6.H fixtures' retreat positions and retreat positions from seeded random movement boards (at least 100, including boards with fleets on split coasts and with convoyed attacks)
- [ ] **AC-4.2** Given each listed unit Then the list holds no duplicate; every order names the unit's owner as `power` and the unit's province as `at`; and the list is the `Disband`, then retreats by destination province and then coast
- [ ] **AC-4.3** Given the same position and unit, built twice or rebuilt from `to_h` and `from_h` Then the lists are equal, and the call never changes the position
- [ ] **AC-4.4** Given a movement position, an adjustment position, or a unit that isn't dislodged When legal orders are listed Then `[]` as before; and the movement-phase specs of `TA.legal_orders` pass unchanged
- [ ] **AC-4.5** Given the options and the retreat orders listed for a unit Then each option is the destination of exactly one listed `Retreat` and no `Retreat` has another destination

### Story 5: Resolving a retreat phase

**As an** app developer
**I want** the host's reveal to resolve the retreats
**So that** every phone shows the same result

- [ ] **AC-5.1** Given a dislodged unit with a legal retreat order that no other unit shares When the phase is adjudicated Then its outcome is `:succeeded`, and the unit stands at the destination (with the coast named) in `position.units`
- [ ] **AC-5.2** Given two, and then three, retreat orders that name one province, including two fleets naming different coasts of one province When adjudicated Then each outcome is `:bounced` and none of those units is in the next position (DATC 6.H.7, 6.H.8)
- [ ] **AC-5.3** Given a unit with no order, a unit whose only order is illegal, and a unit with an explicit `Disband` When adjudicated Then the first two have an implied `Disband` with `submitted: false` and `:disbanded`, listed after the submitted ones by province, and the third has its submitted `Disband` with `:disbanded`; none of the three is in the next position
- [ ] **AC-5.4** Given an order of a movement class for a unit in `units` that isn't dislodged When adjudicated Then its outcome is `:void` and the unit is in the next position where it stood (DATC 6.H.1, 6.H.2, 6.H.4). Given an illegal order for a dislodged unit (a movement-class order, or a retreat that fails checking) Then its outcome is `:void` and the unit has an implied `Disband` (DATC 6.H.5)
- [ ] **AC-5.5** Given an order for a dislodged unit from a power that doesn't own it, and the owner's own legal order When adjudicated Then the foreign order is `:void` and the owner's order stands
- [ ] **AC-5.6** Given a retreat that fails to be legal because a rival retreat takes the same province Then it is not an illegal order: it is `:bounced`, and one legal order never makes another order illegal (checking never looks at other orders)
- [ ] **AC-5.7** Given any adjudicated retreat phase Then `paradox` is `false`; the next position has the same season, year and phase `:retreat`; `dislodged_units` and `standoffs` are `[]`; `ownership` is unchanged; every unit that wasn't dislodged is unchanged; and the result is a valid `TA::Adjudication` that round-trips through `to_h`, JSON and `from_h`
- [ ] **AC-5.8** Given a retreat-phase position with no dislodged units, with and without standoffs When adjudicated with `[]` Then `outcomes` is `[]` and the next position equals the given position without its standoffs
- [ ] **AC-5.9** Given one power giving two orders that name the same province, an element that isn't one of the eight order classes, an `orders` that isn't an `Array`, a `position` that isn't a `TA::Position`, a position in the adjustment phase, and one power giving two orders of different classes that name one province (a `Retreat` and a `Disband`, a `Hold` and a `Retreat`) When adjudicated Then each raises `TA::InvalidInput`
- [ ] **AC-5.10** Given a movement position and a retreat order, or a `Disband`, in `orders` When adjudicated Then that outcome is `:void` and the movement result is as if the order were absent; and the movement-phase specs pass unchanged
- [ ] **AC-5.11** Given one illegal retreat order (for the province the attack came from) and one legal retreat order, both naming one destination province When adjudicated Then the illegal one is `:void`, the legal one is `:succeeded` and the unit is placed (DATC 6.H.10); and given a legal retreat and an illegal one to the same province in the opposite order of `orders` Then the same

### Story 6: The DATC retreat cases

**As** the maintainer
**I want** every DATC 6.H case encoded
**So that** the engine is proved against the published test cases

- [ ] **AC-6.1** Given the 17 cases 6.H.1 to 6.H.17 and the retreat step of 6.F.7 (the one retreat-phase check outside 6.H; `interface.md` "DATC scope" leaves it to this feature) When the specs run Then there is one fixture for each, in `spec/datc/retreat/`, named by its section number (`6.H.1.yml` to `6.H.17.yml` and `6.F.7.yml`), written in our own words, and each passes. Each holds: the movement position and orders, the retreat position they must produce (dislodged units with `from` and `by_convoy`, and standoffs), the expected retreat options for each dislodged unit, the retreat orders each with its expected check result and outcome, and the units after the phase
- [ ] **AC-6.2** Given a fixture Then the movement phase is run through `TA.adjudicate` and its retreat position must equal the fixture's, before the retreat phase is checked; so the standoff and `by_convoy` facts of 6.H.6, 6.H.9, 6.H.11, 6.H.12, 6.H.17 and 6.F.7 (no standoff in the landing province) come from the engine
- [ ] **AC-6.3** Given the cases that the DATC resolves in the same way as this spec Then they match as follows: 6.H.1, 6.H.2, 6.H.4: a movement-class order in a retreat phase is void (`:wrong_phase`), and the retreating units retreat, bounce or disband as the case says; 6.H.3, 6.H.13: a retreat that no step reaches is `:not_reachable` (a convoy or a support from the movement phase gives it nothing); 6.H.5, 6.H.10, 6.H.15: `:attacker_province`; 6.H.6, 6.H.17: `:standoff`; 6.H.7, 6.H.8, 6.H.14: legal retreats to one province, all `:bounced`; 6.H.9: a retreat into the attacker's emptied province succeeds; 6.H.11, 6.H.12: a retreat to the origin of a convoyed attack succeeds; 6.H.16: no option, the unit is disbanded with no order; 6.F.7: a retreat into the landing province of a dislodged convoy succeeds
- [ ] **AC-6.4** Given the fixture loader Then it rejects a fixture that has a missing or unknown key, as the movement loader does, and a spec proves it with a bad sample
- [ ] **AC-6.5** (review) Given the fixtures, spec names and comments Then none quotes the DATC; each cites case numbers only; and no name contains or echoes the game's trademarked name or its three-letter prefix

### Story 7: Many boards, one reference

**As** the maintainer
**I want** random retreat phases checked against a slow independent reference
**So that** a rule the fixtures don't reach can't hide

- [ ] **AC-7.1** Given at least 100 retreat positions made by adjudicating seeded random movement boards (the boards of `spec/support/random_boards.rb`, plus boards that hold convoys) and random retreat orders for each (some legal, some illegal, some to a rival's province, some missing) When each retreat phase is adjudicated Then the outcomes and the next position equal those of a reference written in the spec from the rule in this document, and the reference decides a retreat without calling `TA.check` or `TA.retreat_options`
- [ ] **AC-7.2** Given every such board Then `units` after the phase equals `units` before it plus each unit whose retreat is `:succeeded`, at its destination, and no two share a province

### Story 8: Value objects

**As** the maintainer
**I want** the new objects to keep every guarantee of the old ones
**So that** a phase can always be saved and replayed

- [ ] **AC-8.1** Given `O::Retreat` and `O::Disband` Then each is an immutable `Data` class with `to_h` and `from_h` that round-trips through JSON, carries `format` `1`, is rebuilt by `TA::Order.from_h` from its `"type"`, raises on a wrong or missing key, a coast in a province field, a missing `format`, or a `"type"` of another class, and survives `Marshal` as the other orders do
- [ ] **AC-8.2** Given `TA::Outcome` Then `Retreat` takes the results `:void`, `:bounced`, `:succeeded`, `Disband` takes `:void`, `:disbanded`, and no other class takes `:disbanded`; a `Retreat` or `Disband` outcome with `dislodged: true` raises `TA::InvalidInput`; an implied outcome (submitted false) must be a `Hold` with `:held` or a `Disband` with `:disbanded`; and every other rule of the existing `Outcome` still holds
- [ ] **AC-8.3** Given `TA::CheckResult` Then the three new reasons are accepted and every earlier one still is, and the list of reasons in the code equals the list in `docs/interface.md`
- [ ] **AC-8.4** Given the gem is loaded Then `TA.singleton_methods(false)` is `[:adjudicate, :check, :legal_orders, :retreat_options]` and `TA.constants` is unchanged, compared without regard to order; and the new internal code is not reachable as a constant

- [ ] **AC-8.5** Given `TA::Adjudication` Then it accepts a retreat result: implied outcomes (a `Disband` with `:disbanded`, or a `Hold` with `:held`) come after every submitted outcome, in ascending order of province; two submitted outcomes for one power and province still raise; and every earlier rule of its validation still holds. A retreat result built by `TA.adjudicate` holds no implied `Hold`

### Story 9: The record

**As** the maintainer
**I want** the contract and the choices written down
**So that** the document stays true and the app knows what changed

- [ ] **AC-9.1** Given every Ruby example in the new `## Retreats` section of `docs/interface.md`, built as the document builds it When the specs run Then each is a passing example. This includes the three examples above
- [ ] **AC-9.2** (review) Given `docs/interface.md` Then: the Releases table lists retreats against `0.3.0`; and each of these says what this spec says, with nothing left that promises otherwise: "Province fields and location fields" (`Retreat#destination` is a second location field), `TA::Order` (eight classes, eight types), `TA::Outcome` (the order classes, the ten results, the meaning of `submitted`), "Impossible objects" (the implied-outcome rules for `Outcome` and `Adjudication`), "Rejection reasons" and the `:wrong_phase` and `:no_such_unit` texts, "Legal orders" (empty in a retreat position only for a unit that isn't dislodged), "When each order type is legal", "Adjudicating a movement phase" (the raise cases and the example that raises on a retreat position), "Outcomes" (`:bounced`, and the rule that symbols aren't shared), "The next position" (the sentence that 0.3 will replace it, which must point at #38 for the next phase), "DATC scope" (the 6.F.7 exception goes) and "Errors"
- [ ] **AC-9.3** (review) Given `docs/ruleset.md` Then it has an entry for each of D3, D6, D7, the strict coast rule for retreats, the 6.H standoff reading (as it stands), and the choice that an illegal retreat order is treated as no order, each citing the DATC section that decides it or saying that it is our own contract choice; and the 4.E.2 row (the number of result symbols) and the 4.A.5 row ("so the 0.3 retreat logic can allow it") are brought up to date
- [ ] **AC-9.4** (review) Given `adjudicator/CHANGELOG.md` Then "Unreleased → Added" lists the new classes, `TA.retreat_options` and the retreat phase, and "Changed" lists the four things D1, D3 and D4 change (`adjudicate` on a retreat position, `legal_orders` in a retreat position, `:bounced` for a retreat, the wording of `:wrong_phase`), each citing #36
- [ ] **AC-9.5** (review) Given the pull request Then it touches only paths under `adjudicator/`, and the "Interface change" Issue is opened for the changes D1, D3 and D4 make
- [ ] **AC-9.6** (review) Given the pull request description Then it records the implementation review, and what was done about each finding

## Functional Requirements

### FR-1: `Order::Retreat` and `Order::Disband`

Two new order classes of the module `TA::Order`, built like the six existing ones (Data, `to_h`, `from_h`, `format`, `Marshal`), with types `"retreat"` and `"disband"`.

**Must:** have the fields of D2; keep `destination` a location field and `at` a province field; be accepted by `TA::Order.from_h`.
**Must not:** change the hash form of any existing class.

### FR-2: `TA.retreat_options`

**Must:** apply the rule under "The rule for a retreat"; return a new `Array` of `TA::Location`s, sorted by province and then coast; give `[]` and not an error for anything that isn't a dislodged unit of a retreat-phase position; raise `TA::InvalidInput` only for an argument of the wrong class.
**Must not:** look at any order, or at who owns a supply center.

### FR-3: `TA.check` and `TA.legal_orders` for the retreat phase

**Must:** follow the precedence table and list order above; decide a retreat's legality with the same rule as `TA.retreat_options` (the one place it lives); keep every answer for the six movement orders in a movement position as it is.
**Must not:** let one order's legality depend on another order.

### FR-4: `TA.adjudicate` for the retreat phase

**Must:** apply D5, D6 and D7; return an outcome for each submitted order in the order given, then the implied disbands by province; accept orders of any of the eight classes, voiding those the phase doesn't take; keep the input contract of the movement phase.
**Must not:** change what `TA.adjudicate` does for a movement position, other than voiding a `Retreat` or `Disband`; touch `Resolver` or the movement code beyond what a shared helper needs (the #39 worker edits the resolver).

### FR-5: Outcomes and reasons

**Must:** extend `TA::Outcome` and `TA::CheckResult` as AC-8.2 and AC-8.3 say.

### FR-6: Documents

**Must:** update `docs/interface.md` and `docs/ruleset.md` as Story 9 says; add the `CHANGELOG.md` entries; open the "Interface change" Issue for the app side, listing: `TA.adjudicate` now takes a retreat position; `TA.legal_orders` lists orders in a retreat position; `:bounced` can mean a disbanded unit; `:wrong_phase` is wider; eight order classes are accepted; and the three new reasons, the new result symbol and the new classes are additions.
**Must not:** change anything outside `adjudicator/` except by opening that Issue.

## Non-Functional Requirements

### Performance

No target. A retreat phase holds a few units with at most seven candidate destinations each. The existing spec suite's total time must not grow by more than a few seconds.

### Reliability

- Every call is deterministic: the same position and orders give equal results.
- Only `TA::InvalidInput` is raised, and only for the inputs this spec lists. A broken rule is a result.

### Security

- No input is evaluated or read from disk by the gem. The fixtures are read with `YAML.safe_load_file`, no aliases and no classes, as the movement ones are.

### Licensing and names

- Fixtures are original; they cite 6.H case numbers only. No name contains or echoes the game's trademarked name or its three-letter prefix.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A movement-class order in a retreat position, or a retreat-class order in a movement position, given to `TA.check` | A result with `legal: false` and `:wrong_phase` |
| The same order in `TA.adjudicate` | An outcome with `:void`; no exception |
| A retreat order for a unit that is in `units`, not dislodged | `:no_such_unit`; in adjudication, `:void` |
| A retreat to the attacker's province, an occupied province or a standoff province | `:attacker_province`, `:occupied`, `:standoff`; in adjudication, `:void` and the unit is disbanded |
| Two or more retreats to one province | Each `:bounced`; every such unit is disbanded |
| A dislodged unit with no option and no order | An implied `Disband` |
| One power giving two orders that name one province | Raises `TA::InvalidInput` |
| `TA.adjudicate` on a position in the adjustment phase | Raises `TA::InvalidInput` (until #37) |
| `TA.check`, `TA.legal_orders`, `TA.retreat_options` on a position in the adjustment phase | `:wrong_phase`, `[]`, `[]` |
| An argument of the wrong class | Raises `TA::InvalidInput`, the message names the argument |

## Open Questions

None blocking. These are choices made in this spec, put to the maintainer at Gate A so approval settles them.

1. **D1: phase-dispatching entry points over separate ones.** The cost is entries under "Changed" (`adjudicate` and `legal_orders` on a retreat position, the wording of `:wrong_phase`) and an "Interface change" Issue for the app. If separate entry points are preferred (`check_retreat`, `legal_retreat_orders`, `adjudicate_retreats`), the spec's stories stay and only the entry points' names and those "Changed" entries change. Retreat orders given to the movement entry points would then raise instead of being void.
2. **D2: the name `Order::Disband`.** If #37 defines its own class of that name, the two must be merged, and the first to merge into `main` fixes the shape; a rename costs one line in each place.
3. **D5: a retreat-phase position with no dislodged units is the "retreat phase is over" state.** #38 will take it as its input. If #38 would rather get a position of another phase, it is a one-line change here.
4. **D9: `format` stays `1`.** It would go to `2` only if a reader considered new members of an existing set (order types, result symbols, reasons) to change a hash form. The contract's wording ("goes up whenever any hash form changes") reads as no.
5. **No contradiction found** between the existing contract, `ruleset.md` 4.A.5 and the 6.H standoff reading, and the 17 cases. The DATC 6.H.16 case is encoded as a unit with no option and no order.

## Out of Scope

Adjustments and civil disorder (#37), the next phase (#38), convoy paradoxes (#39), the release (#41), any change in `web/`, and maps other than the classic one.
