# Feature 037: Adjudicate adjustment phases

**Status:** Approved
**Version:** 1.1.1
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #37
**Branch:** `adjudicator/37-adjustments`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2026-11-29 | Initial draft. The maintainer has ruled on the two open choices: Option A for the boundary with #38 (D4), and declined builds allowed (D6). The readings that the fixtures force (D5, D7, D8) are decided |
| 1.1.0 | 2026-11-29 | Folded in the Gate A review (round 1, approve with changes, two blocking):<br>• "Pass unchanged" ACs (AC-3.9, AC-5.6, AC-6.14) now exclude the existing assertions about an adjustment position, which are replaced.<br>• AC-10.2 now lists every `interface.md` statement that becomes false (outcomes table, shared-symbol promise, value-objects intro, `Disband`, `submitted`, reasons, "Errors", the retreat sections); AC-10.3 and AC-10.4 add the `ruleset.md` and `CHANGELOG.md` lines.<br>• `AdjustmentCount` has no hash form and no `format` (D3, D13, AC-9.1): it is a read-only query result and `docs/architecture.md` lists the stored objects.<br>• A `Disband` in an adjustment position can't give `:wrong_phase` (table, AC-4.2, AC-6.9). D7 defines the distance graph. `:ignored` and `Build` outcomes are tied to the adjustment phase (AC-9.5). New ACs: no free home center, stale dislodged units, a fleet on a split coast in the distance, concrete values in AC-2.5 and AC-3.3 |
| 1.1.1 | 2026-11-29 | Gate A approved by the coordinator under the maintainer's delegation; no second review round (the blocking items were about ACs and the record). D1 to D14 and the six open choices accepted. Status is now Approved. Notes for the plan: open the "Interface change" Issue (label `web`) when the pull request is ready; the plan names each existing spec assertion about an adjustment position that is replaced; the pull request says the gem has no linter |

## Problem Statement

`docs/interface.md` promises adjustments in 0.3 and stops there: its "Adjustments" section reads "Coming in 0.3", `TA.adjudicate` refuses a position in the adjustment phase, and `TA.check` answers `:wrong_phase` for every order given in one. Spec 036 left two hand-offs open: the change of supply-center ownership after a fall, which it and `interface.md` both say is #38's, and the adjustment phase itself, which it leaves to this feature. Until this feature exists, the app can't tell a power how many units it may build or must disband, can't offer builds and disbands in the pickers, can't check a build or disband as it is entered, and can't resolve the phase. The playtest gets round it by having the host edit the position by hand (`docs/architecture.md`, "Targets"). Release 1.0 needs the gem to do it.

The Issue is a placeholder. It names five pieces: supply-center ownership after fall, build and disband counts, checking builds and disbands, legal adjustment orders for the order pickers, and default disbands for a power that orders too few, all tested by DATC 6.I and 6.J. This spec gives them shape. It follows the entry points of 0.1.0 to 0.3.0 (`TA.check`, `TA.legal_orders`, `TA.adjudicate`) and the pattern of spec 036: the position's phase picks the rules (D1 there), `Order::Disband` is shared (D2 there), and a position in a given state hands over to #38 (D5 there).

## Goals

- A caller can ask how many units each power may build or must disband, and can update supply-center ownership after a fall.
- A caller can ask what a power may build and what a unit may do (disband), and whether one given order is legal, with a reason when it isn't.
- A caller can resolve an adjustment phase: give the build and disband orders, get an outcome for each, get a default disband for every unit a power failed to remove, and get the position with the units placed or gone.
- All 7 DATC 6.I cases, all 12 DATC 6.J cases and 6.B.14 (a build) are fixtures, written in our own words and named by section number, and pass.
- The new entry points follow the style and guarantees of the old ones: value objects with a hash form, an exact agreement between listing and checking, and a broken rule shown as a result, never as an exception.
- `docs/interface.md` says exactly what the new entry points take and return. `docs/ruleset.md` records each choice.

## Non-Goals

- **The next phase (#38):** the new season, phase and year, skipping an adjustment phase that nobody needs, and the check for a solo victory. This feature supplies two things #38 calls, `TA.capture_centers` and `TA.adjustment_counts`, and says what position each one takes and gives (D4, D11).
- **The release (#41).** The changes go under "Unreleased" in `CHANGELOG.md`.
- **Anything in `web/`.** The app side learns of the changes through the "Interface change" Issue this feature opens (FR-8).
- **A map other than the classic one.**
- **Reading or reproducing the DATC's text.** Cases are cited by number only.
- **Playing a power out of the game.** A power with no centers and no units simply has nothing to do. Declaring a power eliminated, or a game over, belongs to #38.

## Users and Context

**Primary users:** the app. In the adjustment phase it shows each power its count, fills the order pickers (builds for a power, a disband for a unit), checks an order as it is entered, and, when the host reveals the phase, adjudicates it. Between phases it needs the count to decide whether the phase is needed at all (#38's job, using this feature's counts).

**Secondary users:** the maintainer, who reads `docs/interface.md` and expects every example in it to run; and the agent building #38, who relies on the shape of the hand-off positions.

**Usage context:** an adjustment phase is entered once a year; a power builds or disbands a handful of units, and a position holds at most 34 centers. Every call is fast, so this feature has no performance target beyond "no measurable cost".

## Decisions made in this spec

Each decision answers a question the Issue leaves open. The ones that change something `docs/interface.md` already promises are marked **(changes)**, and are the ones the "Interface change" Issue lists. Where the maintainer has ruled, the decision says so.

**D1. The phase picks the rules; the entry points stay the same. (changes)** `TA.check`, `TA.legal_orders` and `TA.adjudicate` each handle the adjustment phase as well as the movement and retreat phases, as spec 036 D1 did for retreats. The position's `phase` says which rules apply, and its season is not looked at: an adjustment-phase position in the spring is judged like one in the fall. Three things the contract says today change: `TA.adjudicate` on an adjustment position raises today and gives a result from 0.3; `TA.legal_orders` is empty today for an adjustment position and from 0.3 lists the disband of a unit that must go; and `:wrong_phase` is reworded (D9).

**D2. One new order class, `Order::Build`; `Order::Disband` is reused.** A build order is `Build(power, at, unit_type, coast)`: `at` is the province (a province field, like every `at`), `unit_type` is `:army` or `:fleet`, and `coast` is a coast of that province or `nil`. A fleet built in a split-coast province names the coast, as a fleet's move does (DATC 4.B.7); the unit type is part of the order, so a build with the unit left out can't be made (DATC 4.C.3). The disband of a unit is the existing `Disband(power, at)` of spec 036 (D2 there), with `at` the province of a unit in `units`. No class is added for declining a build (D6).

**D3. Counts are a value object, `TA::AdjustmentCount`, from `TA.adjustment_counts(position)`.** One entry for each of the seven powers, sorted by power identifier, each holding `power`, `centers` (the supply centers the position's `ownership` gives the power), `units` (the power's units in `units`), `builds` (`centers - units` when that is positive, else 0) and `disbands` (`units - centers` when that is positive, else 0). It is a read-only query result derived from a stored position, like the map: an immutable `Data` object with no hash form and no `format`. It looks at nothing but `ownership` and `units`, so it works for a position of any phase. `builds` is the number of builds the power is entitled to; how many it can actually place depends on its free home centers (see the rule for a build, below), which is what `TA.legal_builds` shows.

**D4. Ownership after a fall: the rule is #37's, the moment is #38's. (changes; maintainer ruling, Option A)** `TA.capture_centers(position)` returns the position with its `ownership` updated: in a position of season `:fall`, every supply center that holds a unit of `units` belongs to that unit's power afterwards; a center that holds no unit keeps its owner (or stays unowned). Nothing else changes. In a spring position it returns the position unchanged, since ownership changes only after a fall. It ignores `dislodged_units`, which are not on the board. It is a pure step: it never decides that a fall is over. #38 calls it once the fall's retreat phase is over (spec 036 D5: a retreat-phase position with no dislodged units), then asks `TA.adjustment_counts` of the result whether anyone needs an adjustment phase, and sets the new season, phase and year. This changes two sentences of spec 036's text (`interface.md`, "The next position" and "Adjudicating a retreat phase", which say the ownership change is #38's); they are reworded to point at `TA.capture_centers`.

**D5. Orders are judged one at a time, then carried out in the order given. (fixture-forced: DATC 4.D.4, 4.D.5, 4.D.6; 6.I.1, 6.I.7, 6.J.1, 6.J.2)** Each order is first checked alone against the position (`TA.check`); one that fails is `:void`. The legal ones are then taken in the order given, and each is carried out unless the power's allowance is used up or an earlier carried-out order already used the same place or unit:

- a legal `Build` is carried out while the power has builds left (`builds` minus the builds already carried out), unless an earlier carried-out build used the same province; else it is `:ignored`;
- a legal `Disband` is carried out while the power has disbands left, unless an earlier carried-out disband removed the same unit; else it is `:ignored`.

So too many orders mean the first legal ones win and the rest have no effect (6.I.1, 6.J.1), a second build in one province or a second disband of one unit has no effect (6.I.7, 6.J.2), and an order that fails checking uses up nothing (6.B.14). `:ignored` is a new result symbol (D10), kept apart from `:void` so that an order that is legal on its own is never reported as failing the check.

**D6. A power may build fewer units than its count. (maintainer ruling; DATC 4.D.7, preferred option)** A build that is not ordered is not made. There are no default builds and no class for declining. The app tells a power that declined from one that hasn't submitted; the gem can't and needn't.

**D7. A power that removes too few units has the rest removed by the civil-disorder rule. (fixture-forced: DATC 4.D.8; 6.J.2 to 6.J.12)** After the orders are carried out, a power with disbands left has that many of its remaining units removed, one at a time, each time the unit that comes first by these keys, in order:

1. The farthest from the power's owned supply centers. The distance of a unit is the fewest steps from its province to any province that is a supply center the power owns, over the map's province graph, whatever the type of the unit or of the province (an army counts steps through the sea, and a fleet through inland provinces). That graph joins two provinces when the map's army table or its fleet table lets a unit go from one to the other, with coasts dropped, so a coast makes no difference; a unit standing on an owned center is at distance 0. A power that owns no center has no distance, so its units tie on this key (and, since it then loses every unit, the order only fixes the order of the outcomes' causes).
2. A fleet before an army.
3. The province's English name (`Province#name` in the map data), compared as a plain string in alphabetical order.

Each removal is an implied `Disband`, with `submitted: false`. DATC 6.J.8 needs a fleet to reach an inland center and 6.J.12 needs the owned centers, not the home ones, so the older rule (home centers, a fleet's own moves) is not offered.

**D8. In the adjustment phase two orders for one place never raise. (fixture-forced: 6.I.7, 6.J.2; changes)** In the movement and retreat phases two orders from one power that name one province raise `TA::InvalidInput` (DATC 4.D.3). In the adjustment phase 6.I.7 and 6.J.2 need the second order to be an outcome, so it is `:ignored` (D5) and nothing raises. An argument of the wrong class still raises. A `Build` or `Disband` given in a movement or retreat phase is `:void` and counts in the duplicate rule of that phase, as every order does.

**D9. Five new rejection reasons, and a wider `:wrong_phase`. (changes)** `:no_builds_due`, `:not_home_center`, `:center_not_owned`, `:fleet_not_allowed` and `:no_disbands_due`. The earlier `:occupied`, `:coast_not_allowed` and `:coast_required` are reused for builds, with the meaning they have for a move. `:wrong_phase` now means "the order's class doesn't belong to the position's phase": the six movement orders belong to the movement phase, `Retreat` to the retreat phase, `Build` to the adjustment phase, and `Disband` to both the retreat phase and the adjustment phase. For the eight classes in a movement or retreat position the answer is what it was.

**D10. Build and Disband results. (changes)** A `Build` outcome is `:void`, `:succeeded` (the unit is placed) or `:ignored`. A `Disband` outcome is `:void`, `:disbanded` or `:ignored`; `:ignored` happens only in an adjustment phase. `:ignored` is the one new symbol and makes eleven. No outcome of an adjustment phase is dislodged. The line in `interface.md` that says no two conditions share a symbol keeps its per-class reading from spec 036.

**D11. After an adjustment phase the position stays in `:adjustment`: that is "adjustment over". (maintainer ruling on the hand-off)** The next position has the same season and year and phase `:adjustment`; `units` holds the surviving and the built units; `ownership` is untouched; `dislodged_units` and `standoffs` are empty. An adjudicated adjustment position is what #38 takes to mean "the adjustment phase is over", and from it the next position is the spring of the next year. Nothing in the position tells a pending adjustment phase from a finished one, since a power may have declined builds and so still show a count; the caller's flow does, and this is the contract. No field is added: that would change the `Position` hash form and its `format`.

**D12. `TA.legal_builds(position, power)` lists a power's legal builds.** A build has no unit, so the unit-keyed `TA.legal_orders` can't list it. `TA.legal_builds` returns the legal `Build` orders of a power, sorted by province, then unit type (army before fleet), then coast. `TA.legal_orders(position, unit)` lists the disband of a unit. The two together are the picker's content; `TA.check` decides every one of them, as for the other phases.

**D13. Format stays `1`.** The new class, the new result symbol and the new reasons are additions to sets, and `AdjustmentCount` is a new object with no hash form. A 0.3 value that uses one of them can't be read by 0.2.0, which is expected for an addition.

**D14. The input contract is the movement one, except for D8.** `TA.adjudicate` raises `TA::InvalidInput` for a `position` that isn't a `TA::Position`, an `orders` that isn't an `Array`, and an element that isn't one of the nine classes. An order of a class the phase doesn't take is `:void`, never an exception.

## The rule for a build and for a disband

A **build** is legal when all of these hold, and each failing one gives the reason in brackets, tried in this order:

1. The position is in the adjustment phase (`:wrong_phase`).
2. The power has builds due: `builds` of its count is above 0 (`:no_builds_due`).
3. The province is a home center of the ordering power (`:not_home_center`). A province that is not a supply center, or is another power's home center, fails here (DATC 6.I.6).
4. The power owns the center now (`:center_not_owned`). A home center that is unowned or owned by another power fails here (6.I.5).
5. No unit of `units` stands in the province, on any coast, whoever owns it (`:occupied`; 6.I.3, 6.I.4). A dislodged unit left in `dislodged_units` of an adjustment position is not on the board: it doesn't block a build, and the next position drops it (D11).
6. A fleet needs a province that can hold one (`:fleet_not_allowed`; 6.I.2).
7. An army names no coast (`:coast_not_allowed`).
8. A fleet in a split-coast province names a coast (`:coast_required`; 6.B.14). The coast must belong to the province: a `Build` can't even be made with another one (see FR-1).

A **disband** in an adjustment position is legal when all of these hold, tried in this order: the position is in the adjustment phase or the retreat phase (`:wrong_phase` otherwise, which a movement position gives; in a retreat position spec 036 judges the `Disband` and nothing changes); a unit of `units` stands at `at` (`:no_such_unit`); it belongs to `power` (`:foreign_unit`); and the power has disbands due, so `disbands` of its count is above 0 (`:no_disbands_due`).

## Interface (what this feature adds to `docs/interface.md`)

```ruby
TA.adjustment_counts(position)        # => Array of TA::AdjustmentCount, seven, sorted by power
TA.capture_centers(position)          # => TA::Position, ownership updated after a fall
TA.legal_builds(position, power)      # => Array of O::Build
TA.check(position, order)             # order may now be Order::Build, or a Disband in an adjustment position
TA.legal_orders(position, unit)       # in an adjustment position: the disband of a unit that must go
TA.adjudicate(position, orders)       # position may now be in the adjustment phase
```

### `Order::Build`

```ruby
O::Build.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc).to_h
# => {"format" => 1, "type" => "build", "power" => "russia", "at" => "stp", "unit_type" => "fleet", "coast" => "sc"}
O::Build.new(power: :russia, at: :mos, unit_type: :army).to_h
# => {"format" => 1, "type" => "build", "power" => "russia", "at" => "mos", "unit_type" => "army", "coast" => nil}
```

`coast` defaults to `nil`. `TA::Order.from_h` accepts `"build"`. The `Disband` is the one of spec 036.

### `TA.adjustment_counts(position)` and `TA::AdjustmentCount`

```ruby
TA.adjustment_counts(position).find { _1.power == :france }
# => #<data Trucebearer::Adjudicator::AdjustmentCount power=:france, centers=1, units=2, builds=0, disbands=1>
```

`AdjustmentCount` is an immutable `Data` class with no hash form and no `format`, since it is a query result and never stored (D3). Each field is an `Integer` of 0 or more, except `power`.

### `TA.capture_centers(position)`

Returns a new `TA::Position`, equal to the given one except for `ownership` (D4).

### `TA.legal_builds(position, power)`

`power` is a power identifier. Returns the `Build` orders the power may legally give, per the rule above, sorted by province, then army before fleet, then coast. It is `[]`, without raising, when the position isn't in the adjustment phase or the power has no builds due. A `position` that isn't a `TA::Position`, or a `power` that isn't a power identifier, raises `TA::InvalidInput`.

### `TA.check` for adjustment orders

Reasons, in precedence order:

| Order type | Reasons, in precedence order |
|---|---|
| Build | `:wrong_phase`, `:no_builds_due`, `:not_home_center`, `:center_not_owned`, `:occupied`, `:fleet_not_allowed`, `:coast_not_allowed`, `:coast_required` |
| Disband in an adjustment position | `:no_such_unit`, `:foreign_unit`, `:no_disbands_due` (and `:wrong_phase` first, which only a movement position gives) |

A legal order has no reasons; an illegal one has exactly one. `TA.check` looks at one order and the position only, never at another order.

### `TA.legal_orders` in an adjustment position

For a unit in `units` whose power has disbands due, the list is its `Disband`. For any other unit, or any other phase than the movement, retreat and adjustment phases, it is empty. Every listed order passes `TA.check`, and every `Disband` for the unit that passes is listed.

### `TA.adjudicate` for the adjustment phase

`TA.adjudicate(position, orders)` takes a position in the adjustment phase and an array of orders, and returns a `TA::Adjudication`: `outcomes`, `paradox: false`, and the position after the phase (D11). The outcomes are the submitted orders in the order given, then one implied `Disband` for each unit removed by the civil-disorder rule, sorted by province. The results are those of D10; an order of a class the phase doesn't take is `:void` (`:wrong_phase`). The builds and disbands are carried out as D5 says and the civil disorder as D7 says; a build that was not ordered is not made (D6).

## User Stories

Every acceptance criterion is verified by a passing spec in this pull request, except those marked (review), which the implementation review and the pull request check.

### Story 1: The first example

**As an** app developer
**I want** to ask how many units a power must disband or may build
**So that** the app can tell each power what its adjustment phase asks of it

- [ ] **AC-1.1** Given the position of DATC 6.J.1 (adjustment phase, fall 1901; France owns Paris and has armies in Paris and Picardy; no other center is owned and no other unit stands) When `TA.adjustment_counts(position)` is called Then it has seven entries sorted by power, France's is `AdjustmentCount(power: :france, centers: 1, units: 2, builds: 0, disbands: 1)`, and each of the other six is `centers: 0, units: 0, builds: 0, disbands: 0`. This is the first spec written; it fails until `TA.adjustment_counts` exists
- [ ] **AC-1.2** Given the position of DATC 6.I.1 (Germany owns Kiel, Munich and Warsaw and has armies in Prussia and Silesia) When counts are asked Then Germany's is `centers: 3, units: 2, builds: 1, disbands: 0`
- [ ] **AC-1.3** Given a position with a power whose `centers` equal its `units` When counts are asked Then both `builds` and `disbands` are 0 for it

### Story 2: Ownership after a fall

**As an** app developer
**I want** the ownership update after a fall
**So that** the count is worked out from the centers each power holds

- [ ] **AC-2.1** Given a fall position in which Germany's army stands in Belgium (unowned), France's army stands in Munich (owned by Germany), and England's fleet stands in a sea When `TA.capture_centers(position)` is called Then `ownership[:bel]` is `:germany`, `ownership[:mun]` is `:france`, and every other entry of `ownership` is as before
- [ ] **AC-2.2** Given a center that holds no unit, owned and unowned When captured Then each keeps its owner, and a province that is not a supply center never enters `ownership`
- [ ] **AC-2.3** Given a spring position When `TA.capture_centers` is called Then the result equals the given position
- [ ] **AC-2.4** Given any position Then the result equals the given position except for `ownership`: `units`, `dislodged_units`, `standoffs`, `season`, `year` and `phase` are unchanged, a dislodged unit (in a fall retreat position) does not capture the center it stood on, and the given position is not changed
- [ ] **AC-2.5** Given the chain from the movement phase: a fall movement position in which France's army takes Belgium with support, adjudicated by `TA.adjudicate`, its retreat phase adjudicated, `TA.capture_centers` applied to the result, and `TA.adjustment_counts` asked of that Then France's `centers` is one more than before, and with France at 4 centers and 4 units before, its count is `centers: 5, units: 4, builds: 1, disbands: 0`
- [ ] **AC-2.6** Given an argument that isn't a `TA::Position` When `TA.capture_centers` or `TA.adjustment_counts` is called Then it raises `TA::InvalidInput` and the message includes the argument

### Story 3: Checking a build order

**As an** app developer
**I want** one build checked as it is entered
**So that** a player sees at once why a build is refused

- [ ] **AC-3.1** Given an adjustment position and a legal build (an army in an owned, empty home center of a power with builds due, a fleet in a coastal one, a fleet in St Petersburg naming a coast) When each is checked Then `legal` is `true` with no reasons
- [ ] **AC-3.2** Given one illegal build for each of the eight reasons a build can give (`:wrong_phase`, `:no_builds_due`, `:not_home_center`, `:center_not_owned`, `:occupied`, `:fleet_not_allowed`, `:coast_not_allowed`, `:coast_required`) When each is checked Then it gives exactly that one reason
- [ ] **AC-3.3** Given a build that fails two conditions at once, one pair for each neighbouring pair in the precedence table (for example: a fleet in Burgundy, an inland province that is no supply center, gives `:not_home_center`, not `:center_not_owned` or `:fleet_not_allowed`; a fleet built in an occupied inland home center gives `:occupied`, not `:fleet_not_allowed`) When checked Then the reason is the first in the precedence table, and `:wrong_phase` is never given with another reason
- [ ] **AC-3.4** Given the build cases 6.I.2, 6.I.3, 6.I.4, 6.I.5, 6.I.6 and 6.B.14 When each illegal build is checked Then the reasons are `:fleet_not_allowed`, `:occupied`, `:occupied`, `:center_not_owned`, `:not_home_center` and `:coast_required`
- [ ] **AC-3.5** Given a build in a movement position or a retreat position When checked Then `:wrong_phase`; and given each of the six movement orders and `Retreat` in an adjustment position When checked Then `:wrong_phase`
- [ ] **AC-3.6** Given a build whose province holds a unit of another power, or a unit on the other coast of a split-coast province When checked Then `:occupied`
- [ ] **AC-3.7** Given a `Build` built with a coast that its province doesn't have, an unknown unit type, or any field of the wrong kind When `new` or `from_h` is called Then it raises `TA::InvalidInput` (an army that names a coast is not one of these: it is built, and checking gives `:coast_not_allowed`)
- [ ] **AC-3.8** Given a value that isn't an order of the nine classes, or a position that isn't a `TA::Position` When `TA.check` is called Then it raises `TA::InvalidInput`
- [ ] **AC-3.9** Given the existing specs of `TA.check` Then they pass unchanged, except the assertions about an adjustment position (every order `:wrong_phase`), which this feature replaces by the rules above; and `TA.check` of a `Disband` in a retreat position is as spec 036 says

### Story 4: Checking a disband in the adjustment phase

**As an** app developer
**I want** one disband checked as it is entered
**So that** a player sees at once why a disband is refused

- [ ] **AC-4.1** Given an adjustment position and a power that has disbands due When its `Disband` for one of its units is checked Then `legal` is `true`
- [ ] **AC-4.2** Given one illegal disband for each of the four reasons (`:wrong_phase` from a movement position, then `:no_such_unit`, `:foreign_unit`, `:no_disbands_due` from an adjustment position) When each is checked Then it gives exactly that reason, in the precedence of the table; and given a unit of `units` in a retreat position Then a `Disband` for it is `:no_such_unit` (spec 036)
- [ ] **AC-4.3** Given DATC 6.J.1 When `Disband` of the fleet in the Gulf of Lyon (no such unit) is checked Then `:no_such_unit`; and given the army in Paris, and the army in Picardy Then each is legal alone, since the check never looks at other orders

### Story 5: Legal orders and agreement with checking

**As** the maintainer
**I want** the lists and the checker proved to say the same thing
**So that** a player can't pick an order the adjudicator then refuses

- [ ] **AC-5.1** Given Russia owning Moscow, Sevastopol, St Petersburg and Warsaw with no unit (four builds due) When `TA.legal_builds(position, :russia)` is called Then it is the army in Moscow, the army in Sevastopol, the fleet in Sevastopol, the army in St Petersburg, the fleet on its north coast, the fleet on its south coast, and the army in Warsaw, in that order
- [ ] **AC-5.2** Given every power of each sampled adjustment position When its builds are listed Then every listed `Build` passes `TA.check`, and every `Build` over all 34 supply centers, both unit types and each coast that passes `TA.check` for the power is listed. The samples are the DATC adjustment fixtures' positions and the seeded random positions of Story 8
- [ ] **AC-5.3** Given every unit of the same samples When its legal orders are listed Then each listed order passes `TA.check`, and the `Disband` of the unit is listed exactly when it passes
- [ ] **AC-5.4** Given each listed power or unit Then the list holds no duplicate; every order names the power as `power`; and `legal_builds` is sorted as D12 says
- [ ] **AC-5.5** Given the same position and power, built twice or rebuilt from `to_h` and `from_h` Then the lists are equal, and the call never changes the position
- [ ] **AC-5.6** Given a movement position, a retreat position, a power with no builds due, or a unit that is not in `units` or whose power has no disbands due When listed Then `[]`; and the existing specs of `TA.legal_orders` pass unchanged, except the assertions about an adjustment position, which this feature replaces
- [ ] **AC-5.7** Given a `position` that isn't a `TA::Position`, a `power` that isn't a power identifier, or a `unit` that isn't a `TA::Unit` When `TA.legal_builds` or `TA.legal_orders` is called Then it raises `TA::InvalidInput` and the message includes the argument

### Story 6: Resolving an adjustment phase

**As an** app developer
**I want** the host's reveal to resolve the adjustment
**So that** every phone shows the same result

- [ ] **AC-6.1** Given a power with builds due and legal builds, fewer than its count When adjudicated Then each build is `:succeeded`, each unit stands in `position.units` where built (a fleet with its coast), and no other unit appears (DATC 6.I.7: the first build in Moscow)
- [ ] **AC-6.2** Given a power with more legal builds than its count (6.I.1) When adjudicated Then the first legal builds up to the count are `:succeeded` and every later legal one is `:ignored`, whatever their provinces
- [ ] **AC-6.3** Given two builds in one province from one power, and two disbands of one unit (6.I.7, 6.J.2) When adjudicated Then the second of each is `:ignored`, no exception is raised, and the build or removal happens once
- [ ] **AC-6.4** Given a power with disbands due and more legal disbands than its count (6.J.1) When adjudicated Then the first legal ones are `:disbanded` and every later legal one is `:ignored`
- [ ] **AC-6.5** Given a build or a disband that fails checking When adjudicated Then its outcome is `:void`, and it uses up nothing: a later legal order of the power is carried out in its place (6.B.14 with a following build; 6.J.1 with the disband of a missing unit before the real one)
- [ ] **AC-6.6** Given a power with disbands due and fewer legal disbands than its count, and a power that orders none When adjudicated Then the missing ones are removed in the order of D7, each by an implied `Disband` (`submitted: false`, `:disbanded`) listed after the submitted outcomes, sorted by province, and none of those units is in the next position
- [ ] **AC-6.7** Given a power that orders fewer builds than its count, or none When adjudicated Then no build is made for it, no outcome is made for the missing builds, and no unit is removed (D6)
- [ ] **AC-6.8** Given a power with builds due and one with disbands due in one position, each with orders for the other's kind When adjudicated Then each order of the wrong kind is `:void` (`:no_builds_due` or `:no_disbands_due`), and a power with nothing due is untouched
- [ ] **AC-6.9** Given an order of a movement class or a `Retreat` When adjudicated in an adjustment phase Then it is `:void` and has no effect; and given a `Build` in a movement or retreat position, or a `Disband` in a movement position, or a `Disband` of a unit of `units` in a retreat position Then it is `:void` and the movement or retreat result is as if the order were absent (two orders of one power for one province in those phases still raise, as D8 says)
- [ ] **AC-6.10** Given any adjudicated adjustment phase Then `paradox` is `false`; the next position has the same season, year and map, phase `:adjustment`, `ownership` unchanged, and `dislodged_units` and `standoffs` empty; every unit that wasn't removed is unchanged; no two units share a province; and the result is a valid `TA::Adjudication` that round-trips through `to_h`, JSON and `from_h`
- [ ] **AC-6.11** Given a position with no unit and no count due, or a power whose count is zero When adjudicated with `[]` Then `outcomes` is `[]` and the next position equals the given position with no dislodged units and no standoffs
- [ ] **AC-6.12** Given a `position` that isn't a `TA::Position`, an `orders` that isn't an `Array`, or an element that isn't one of the nine classes When adjudicated Then it raises `TA::InvalidInput`; and given an adjustment position and two orders that name one province from one power Then it does not raise
- [ ] **AC-6.13** Given a power that owns no center and still has units, and a power in a position of a spring season When adjudicated Then the units of the first are all removed by civil disorder, and the second is judged as any adjustment position (D1)
- [ ] **AC-6.14** Given a power with builds due and no free home center (all its owned home centers occupied or none owned) When counts and builds are asked and a build is adjudicated Then the count shows `builds` above 0, `TA.legal_builds` is `[]`, every build is `:void`, and the next position equals the given one
- [ ] **AC-6.15** Given an adjustment position that holds a dislodged unit and a standoff in `dislodged_units` and `standoffs` When a build in the province the dislodged unit stands in is checked and the phase adjudicated Then the build is not `:occupied` by that unit, and the next position has no dislodged units and no standoffs
- [ ] **AC-6.16** Given a power that owns Greece and has a fleet on the east coast of Bulgaria and an army in Serbia (one disband due) and no orders When adjudicated Then the fleet is removed by an implied `Disband` (both are one step from Greece, a fleet goes first, and the coast makes no difference)
- [ ] **AC-6.17** Given the existing specs of `TA.adjudicate` Then they pass unchanged, except the assertions that an adjustment position raises, which this feature replaces by the rules above (the plan names each one)

### Story 7: The DATC adjustment cases

**As** the maintainer
**I want** every DATC 6.I and 6.J case encoded
**So that** the engine is proved against the published test cases

- [ ] **AC-7.1** Given the 19 cases 6.I.1 to 6.I.7 and 6.J.1 to 6.J.12, and 6.B.14 (the one build outside 6.I; `interface.md` "DATC scope" leaves it to this feature) When the specs run Then there is one fixture for each, in `spec/datc/adjustment/`, named by its section number (`6.I.1.yml` to `6.J.12.yml`, and `6.B.14.yml`), written in our own words, and each passes. Each holds: the adjustment position (units and ownership), the orders each with its expected check result and outcome, the implied disbands in province order, the expected counts, and the units after the phase
- [ ] **AC-7.2** Given the cases that the DATC resolves as this spec does Then they match as follows: 6.I.1: the first legal build, the third is `:ignored`, the first is `:void`; 6.I.2: `:fleet_not_allowed`; 6.I.3, 6.I.4: `:occupied`; 6.I.5: `:center_not_owned`; 6.I.6: `:not_home_center`; 6.I.7: the second build is `:ignored`; 6.B.14: `:coast_required`, `:void`; 6.J.1: the missing unit `:void`, the first real one `:disbanded`, the last `:ignored`; 6.J.2: the second disband of one unit `:ignored` and the other fleet removed by an implied `Disband`; 6.J.3 to 6.J.12: the unit D7 names is removed by an implied `Disband` with no order given
- [ ] **AC-7.3** Given the fixture loader Then it rejects a fixture that has a missing or unknown key, as the movement and retreat loaders do, and a spec proves it with a bad sample
- [ ] **AC-7.4** (review) Given the fixtures, spec names and comments Then none quotes the DATC; each cites case numbers only; and no name contains or echoes the game's trademarked name or its three-letter prefix

### Story 8: Many positions, one reference

**As** the maintainer
**I want** random adjustment phases checked against a slow independent reference
**So that** a rule the fixtures don't reach can't hide

- [ ] **AC-8.1** Given at least 200 adjustment positions made from seeded random ownership and units (surplus, deficit and balanced powers, owned and unowned home centers, units on and off centers, fleets on split coasts) and random orders for each (legal and illegal builds and disbands, too many, too few, duplicates, orders of the wrong class) When each phase is adjudicated Then the outcomes and the next position equal those of a reference written in the spec from the rules in this document, and the reference decides without calling `TA.check`, `TA.legal_builds` or `TA.adjustment_counts`, and works out the distances by a search other than the gem's
- [ ] **AC-8.2** Given every such position Then, for each power, the units it has in the next position number its units before, plus the builds that were `:succeeded`, minus the units removed by `:disbanded` outcomes (submitted or implied), and the removals equal its `disbands` whenever it has any

### Story 9: Value objects

**As** the maintainer
**I want** the new objects to keep every guarantee of the old ones
**So that** a phase can always be saved and replayed

- [ ] **AC-9.1** Given `O::Build` Then it is an immutable `Data` class with `to_h` and `from_h` that round-trips through JSON (a `nil` coast stays `nil`), carries `format` `1`, raises on a wrong or missing key, a missing `format` or a `"type"` of another class, and survives `Marshal` as the other orders do; `TA::Order.from_h` rebuilds it from `"build"`; the hash forms of the eight earlier classes are unchanged, pinned by spec
- [ ] **AC-9.2** Given `TA::Outcome` Then `Build` takes the results `:void`, `:succeeded`, `:ignored`, `Disband` takes `:void`, `:disbanded`, `:ignored`, no other class takes `:ignored`; a `Build` outcome with `dislodged: true` raises `TA::InvalidInput`; and every other rule of the existing `Outcome` still holds, including that an implied outcome is a `Hold` with `:held` or a `Disband` with `:disbanded`
- [ ] **AC-9.3** Given `TA::AdjustmentCount` Then it is immutable, `centers` and `units` are Integers of 0 or more, `builds` and `disbands` are never both above 0, `builds` equals `centers - units` when that is positive and `disbands` equals `units - centers` when that is positive, and a value that breaks this raises `TA::InvalidInput`
- [ ] **AC-9.4** Given `TA::CheckResult` Then the five new reasons are accepted and every earlier one still is, and the list of reasons in the code equals the list in `docs/interface.md`
- [ ] **AC-9.5** Given `TA::Adjudication` Then an adjustment-phase result may hold two submitted outcomes for one power and province, a result of any other phase may not, an `Adjudication` whose position is not in the adjustment phase rejects the result `:ignored` and a `Build` outcome other than `:void`, an adjustment-phase one rejects an implied `Hold`, and every other rule of its validation still holds (a submitted outcome after an implied one still raises, and implied outcomes still must be in ascending order of province)
- [ ] **AC-9.6** Given the gem is loaded Then `TA.singleton_methods(false)` is `[:adjudicate, :adjustment_counts, :capture_centers, :check, :legal_builds, :legal_orders, :retreat_options]` and `TA.constants` gains `AdjustmentCount` and nothing else, compared without regard to order; and the new internal code is not reachable as a constant

### Story 10: The record

**As** the maintainer
**I want** the contract and the choices written down
**So that** the document stays true and the app knows what changed

- [ ] **AC-10.1** Given every Ruby example in the new `## Adjustments` section of `docs/interface.md`, built as the document builds it When the specs run Then each is a passing example. This includes the examples above
- [ ] **AC-10.2** (review) Given `docs/interface.md` Then: the Releases table lists adjustments against `0.3.0`; and each of these says what this spec says, with nothing left that promises otherwise: "Province fields and location fields" (`Build#at` is a province field; `unit_type` and `coast` are the two other kinds of field), `TA::Order` (nine classes, nine types), `TA::Outcome` (the order classes, the eleven results, `:ignored`), "Impossible objects" (the `Build` outcome and the adjustment-phase `Adjudication` rules), "Rejection reasons" and the `:wrong_phase` text, "Legal orders", "When each order type is legal", "Adjudicating a movement phase" (the raise cases, and the example that raises on an adjustment position), "The next position" (the sentence that gives the ownership change to #38), "Adjudicating a retreat phase" (the same sentence), "DATC scope" (the 6.B.14 exception goes), "Errors" (the three new entry points are listed with the argument errors; the duplicate rule is per phase; the sentence that adjudicating any position but a movement or retreat one raises goes), and the "Adjustments" section, which replaces the placeholder. Also, naming each: "Value objects" (the list of storable objects, and the `format` bullet's "other value objects only appear nested", now that `AdjustmentCount` is a query result with no hash form), `TA::Order::Disband` (also in an adjustment phase), `TA::Outcome#submitted` (an implied disband is not only a retreat-phase thing), "Outcomes" (a `Build` row, `:ignored` on `Disband`, `:succeeded` and `:disbanded` no longer retreat-only, and the per-class reading of shared symbols, with `:ignored` covering both of its conditions as one), "The `dislodged` flag" and "Void orders" (a `Build` or `Disband` is void in the movement phase too), the reasons `:no_such_unit`, `:occupied`, `:coast_not_allowed` and `:coast_required` (now also for builds and, for `:no_such_unit`, for a disband), "Checking a retreat order" (`Disband` also belongs to an adjustment phase), "Legal orders in a retreat position" (empty in an adjustment position only for a unit that needn't go) and "Adjudicating a retreat phase" (the sentence that an adjustment position raises, and the ownership sentence)
- [ ] **AC-10.3** (review) Given `docs/ruleset.md` Then it has an entry for each of D5, D6, D7, D8 and the capture rule (D4), the build conditions (including 4.C.3, 4.C.4 and 4.B.7) and the choice that a legal order past the allowance is `:ignored` and not `:void`, each citing the DATC section that decides it or saying that it is our own contract choice; and the 4.E.2 row (the number of result symbols) is brought up to date, the 4.D.3 row and the departure "duplicate orders raise" gain the adjustment-phase exception, and the "departures" list says that adjustments have none
- [ ] **AC-10.4** (review) Given `adjudicator/CHANGELOG.md` Then "Unreleased → Added" lists `Order::Build`, `AdjustmentCount`, `TA.adjustment_counts`, `TA.capture_centers`, `TA.legal_builds` and the adjustment phase, and "Changed" lists what D1, D4, D8, D9 and D10 change (`adjudicate` on an adjustment position, `legal_orders` for a disband in an adjustment position, `:wrong_phase`, the duplicate rule in an adjustment phase, the ownership sentences, the `Adjudication` rule), each citing #37; and the earlier "Unreleased" lines that become false (a position in the adjustment phase still raises, eight order classes, ten results) are amended to say so
- [ ] **AC-10.5** (review) Given the pull request Then it touches only paths under `adjudicator/`, and the "Interface change" Issue is opened for the changes in D1, D4, D8, D9 and D10
- [ ] **AC-10.6** (review) Given the pull request description Then it records the implementation review, and what was done about each finding

## Functional Requirements

### FR-1: `Order::Build`

One new order class of the module `TA::Order`, built like the eight existing ones (Data, `to_h`, `from_h`, `format`, `Marshal`), with type `"build"` and fields `power`, `at`, `unit_type`, `coast`.

**Must:** keep `at` a province field; accept `unit_type` `:army` or `:fleet` only; accept `coast` `nil` or a coast of `at`'s province, raising `TA::InvalidInput` for any other (as `Location` does); be accepted by `TA::Order.from_h`.
**Must:** (also) extend the shared order builder with two field kinds (`unit_type`, `coast`) and a default of `nil` for `coast`, so that a `nil` coast serialises as `nil`.
**Must not:** change the hash form of any existing class; raise for an army that names a coast, or a fleet that names none in a split-coast province (those are `TA.check` results).

### FR-2: `TA.adjustment_counts` and `TA::AdjustmentCount`

**Must:** apply D3; look at `ownership` and `units` only; give seven entries sorted by power.
**Must not:** raise for a position of any phase, or look at dislodged units.

### FR-3: `TA.capture_centers`

**Must:** apply D4; return a new position.
**Must not:** change anything but `ownership`; decide when a fall is over.

### FR-4: `TA.check` and `TA.legal_builds` and `TA.legal_orders` for the adjustment phase

**Must:** follow the rule and the precedence tables above; decide a build's legality in one place that `TA.check` and `TA.legal_builds` share, and a disband's likewise, so they can't disagree; keep every answer for the earlier orders and phases as it is.
**Must not:** let one order's legality depend on another order.

### FR-5: `TA.adjudicate` for the adjustment phase

**Must:** apply D5 to D8, D10 and D11; return an outcome for each submitted order in the order given, then the implied disbands by province; accept orders of any of the nine classes, voiding those the phase doesn't take.
**Must not:** raise for two orders of one power for one province in this phase; change what `TA.adjudicate` does for a movement or retreat position, other than voiding a `Build`; touch `Resolver` or the movement and retreat code beyond what a shared helper needs.

### FR-6: Outcomes and reasons

**Must:** extend `TA::Outcome`, `TA::CheckResult` and `TA::Adjudication` as AC-9.2, AC-9.4 and AC-9.5 say.

### FR-7: Fixtures

**Must:** put the 19 DATC cases and 6.B.14 in `spec/datc/adjustment/`, each loaded by a loader that rejects an unknown or missing key.
**Must not:** quote the DATC.

### FR-8: Documents

**Must:** update `docs/interface.md` and `docs/ruleset.md` as Story 10 says; add the `CHANGELOG.md` entries; open the "Interface change" Issue for the app side, listing: `TA.adjudicate` now takes an adjustment position; `TA.legal_orders` lists a disband in an adjustment position; `:wrong_phase` is wider (a `Disband` belongs to the adjustment phase too); two orders for one province no longer raise in an adjustment phase; the ownership change after a fall is now `TA.capture_centers`, called by the app until #38; an adjudicated adjustment position means adjustment over; and the new class, the new result symbol, the new reasons, `AdjustmentCount` and the three new entry points are additions.
**Must not:** change anything outside `adjudicator/` except by opening that Issue.

## Non-Functional Requirements

### Performance

No target. A position holds at most 34 centers and at most 34 units, and the distance search is over 75 provinces. The existing spec suite's total time must not grow by more than a few seconds.

### Reliability

- Every call is deterministic: the same position and orders give equal results.
- Only `TA::InvalidInput` is raised, and only for the inputs this spec lists. A broken rule is a result.

### Security

- No input is evaluated or read from disk by the gem. The fixtures are read with `YAML.safe_load_file`, no aliases and no classes, as the earlier ones are.

### Licensing and names

- Fixtures are original; they cite case numbers only. No name contains or echoes the game's trademarked name or its three-letter prefix.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A `Build` in a movement or retreat position, or a movement order or `Retreat` in an adjustment position, given to `TA.check` | A result with `legal: false` and `:wrong_phase` |
| The same order in `TA.adjudicate` | An outcome with `:void`; no exception |
| A build or disband for a power with nothing due | `:no_builds_due` or `:no_disbands_due`; in adjudication `:void` |
| A build in a province that is not the power's home center, not owned, occupied, or that cannot hold the unit | `:not_home_center`, `:center_not_owned`, `:occupied`, `:fleet_not_allowed`, `:coast_not_allowed` or `:coast_required`; in adjudication `:void` |
| More legal builds or disbands than the count, or a second order for one province or unit | The first ones carried out; the later ones `:ignored`; no exception |
| A power that removes too few units | The rest removed by implied `Disband`s in the order of D7 |
| A power that orders fewer builds than its count | The unordered builds are not made; no outcome |
| Two orders from one power naming one province, in an adjustment position | Both judged; the later legal one `:ignored`; no exception |
| The same in a movement or retreat position | Raises `TA::InvalidInput`, as before |
| `TA.capture_centers` on a spring position | Returns the position unchanged |
| `TA.legal_builds` on a position not in the adjustment phase | `[]` |
| An argument of the wrong class | Raises `TA::InvalidInput`, the message names the argument |

## Open Questions

None blocking. The maintainer has ruled on the two choices that were open (the ownership boundary, D4, and declined builds, D6), and D5, D7 and D8 are forced by the fixtures. These are choices made in this spec, put to the maintainer at Gate A so approval settles them.

1. **D2: the shape of `Order::Build`.** Fields `at`, `unit_type`, `coast` keep every order's `at` a plain province and make a build with no unit type impossible to make. Another shape, a `Location` plus a type, would repeat the province. Changing it costs one class and the examples.
2. **D3, D12: the names `TA::AdjustmentCount`, `TA.adjustment_counts`, `TA.legal_builds`.** A rename costs one line in each place.
3. **D4: `TA.capture_centers` returns the position unchanged in a spring.** The alternative is to raise `TA::InvalidInput`. Not raising keeps #38 free of a season test and matches the rule that ownership changes only after a fall.
4. **D10: `:ignored` as a new symbol, separate from `:void`.** The alternative is to report a legal order that was not carried out as `:void`. That would make `:void` mean two things (failed checking, and legal but not carried out), and `TA.check` would then disagree with the adjudicated result.
5. **Relaxing `TA::Adjudication` validation by phase (AC-9.5).** Two submitted outcomes for one power and province are impossible in a movement or retreat result and possible in an adjustment result. It is a narrowing of a promise in "Impossible objects", listed in the Interface-change Issue.
6. **6.B.14 is in this feature.** `interface.md` leaves it out of the movement fixtures as a build; it is encoded here with 6.I and 6.J although the Issue names only those.
7. **No contradiction found** between the existing contract, `ruleset.md` and the 20 cases.

## Out of Scope

The next phase, the solo victory and the skipping of an adjustment phase nobody needs (#38), the release (#41), convoy and retreat changes, any change in `web/`, and maps other than the classic one.
