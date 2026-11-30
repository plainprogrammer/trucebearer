# Feature 038: Work out the next phase and detect a solo victory

**Status:** Approved
**Version:** 1.1.2
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #38
**Branch:** `adjudicator/38-next-phase`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.1.2 | 2026-11-29 | Wording only, found while planning (the plan review round 1 and a prototype of the walks): AC-9.1 says how the random starts are biased (a third of the boards hold one power at 17 or 18 centers with an army on each, a sixth crowd every home center, a sixth are built around a fight) instead of "a quarter with 15 to 19 centers", because only that mix reaches every kind of step of AC-9.3 in a few seconds; the interface example builds `balanced` like the other examples. No decision, result or other AC changes |
| 1.1.1 | 2026-11-29 | Gate A approved by the coordinator under the maintainer's delegation; no second review round. D6 is accepted: a build owed with no free home center does not keep the adjustment phase alive, since nothing could be ordered. `docs/ruleset.md` and `docs/interface.md` say so plainly, as a refinement of the wording of spec 037. No "Interface change" Issue, since everything is an addition (the pull request says why). The coordinator comments on #144 and opens the `repo` Issue for the `docs/architecture.md` boundary list. Status is now Approved |
| 1.1.0 | 2026-11-29 | Folded in the Gate A review (round 1, approve with changes, four blocking) and the maintainer's ruling on the timing of the solo victory:<br>• **Ruling:** option A (D5): checked at the end of a fall, right after `TA.capture_centers`, before the adjustment phase. The pending markers are gone.<br>• AC-7.5 carves out the assertion that pins the public method list (AC-7.4); AC-5.3 and its fixture now resolve the retreat first and test the count after capture; AC-3.8 runs the real 037 chain (the dislodged army, the pending retreat, then the step); D6 is marked for the maintainer to see.<br>• Smaller: the example's undefined variable, D7's "carry on" wording, AC-5.8's use of the private loader, AC-3.1, AC-3.9, AC-5.9 and AC-9.2 made testable or removed, the "Changed" versus Interface-change question (additions only), 25 fixtures, two-year walks with a biased generator, a second sample of odd hand-made positions |
| 1.0.0 | 2026-11-29 | Initial draft. The route and the entry point, the raising rules, the retreat-pending rule, the skip rule, the exclusions and the unchanged `format` were put to the coordinator first and accepted. The timing of the solo victory (D5) was left to the maintainer |

## Problem Statement

The three phases of a turn are adjudicated, but nothing says what comes after each one. `docs/interface.md` stops at three hand-offs: after the movement phase the position is in the retreat phase, whether or not anything was dislodged; after a retreat phase it is a retreat position with no dislodged units; after an adjustment phase it is an adjustment position. Each says that "the next phase is #38's". Until it exists, the app builds the next movement position by hand, copying the units from the retreat position and counting the season and year itself, and the host makes the retreats, builds and ownership changes in the position editor (`docs/architecture.md`, "Targets"). Release 1.0 asks the gem for whole games, so the gem must say which phase follows: the fall that follows spring, the retreat phase that is only entered when a unit was dislodged, the adjustment phase that is only entered when someone has something to build or disband, the spring of the next year, and the end of the game when one power holds enough centers to win alone.

The Issue is a placeholder. Its one sentence names three things: the phase that follows each phase, skipping retreats and adjustments when nothing needs them, and a check for a solo victory. Specs 036 and 037 already wrote the hand-offs into the contract (the "retreat phase over" state, `TA.capture_centers` and `TA.adjustment_counts` for the end of a fall, the "adjustment over" state). This spec honours them and does not reopen them. Its job is the step that ties them together, and the rule for a solo victory.

## Goals

- A caller can hand over the position at the end of a phase and get back the position of the next phase to play, with the supply-center ownership already updated after a fall, and with a retreat phase or an adjustment phase left out when nothing needs it.
- A caller can tell from the answer whether a power has won alone, and which one.
- The step says exactly what it assumes about each phase of the input position (D3), because the position can't tell a pending phase from a finished one.
- The new entry point follows the style of the earlier ones: a value object with a hash form and a `format`, a broken rule that is a result and never an exception, and one place where each rule is decided.
- Every hand-off of the contract is exercised by a spec (Story 9), and `docs/interface.md`, `docs/ruleset.md` and `CHANGELOG.md` say what the gem now does, with the "until #38 arrives" sentences replaced.
- The step is proved on whole years of play: seeded random boards walked from a spring through the phases of a year, against a slow reference written in the specs.

## Non-Goals

- **A draw, a game end other than a solo victory, and a year limit (D8).** None of them is a rule of the board game that the gem can decide: a draw is a vote of the players, and a limit is a setting of one group.
- **Declaring a power eliminated (D8).** Spec 037 pointed this at #38. This spec declines it: nothing in the rules changes when a power has no center and no unit, and the app can read it from `TA.adjustment_counts`.
- **Changing what `TA.adjudicate`, `TA.check`, `TA.legal_orders`, `TA.legal_builds`, `TA.retreat_options`, `TA.adjustment_counts` or `TA.capture_centers` do.** The step calls the last two and changes none.
- **The release (#41) and the DATC compliance report (#40).** The changes go under "Unreleased" in `CHANGELOG.md`.
- **Anything in `web/`.** The app side learns of the new entry point through the pull request and, when it upgrades, `docs/interface.md`.
- **A map other than the classic one.** The threshold is map data, so a variant can set its own later (D4), but only the classic map exists.
- **Reading or reproducing the DATC's or the rulebook's text.** Rules are explained in our own words and cited by section number where the DATC has one.

## Users and Context

**Primary users:** the app. After each reveal it holds the position the adjudication returned and needs to open the next phase: which season, which phase, which year, and whether the game has just been won. Today it computes those itself.

**Secondary users:** the maintainer, who reads `docs/interface.md` and expects every example in it to run; and the agent building the app's upgrade to gem 0.3.0 (Issue #144), who needs to know exactly when to call the step.

**Usage context:** the step is called once per phase, after the adjudication of that phase. It looks at one position, counts at most 34 centers, and asks for the legal builds of at most seven powers. No performance target beyond "no measurable cost".

## Decisions made in this spec

Each decision answers a question the Issue leaves open. Where the coordinator accepted a choice before drafting, or the maintainer ruled, the decision says so.

**D1. One entry point: `TA.next_phase(position)`, returning a `TA::NextPhase`.** It takes the position at the end of a phase and returns the position the game moves to, together with the result of the solo-victory check and a note of the phase it skipped. It is a pure function of the position: no orders, no clock, and no state kept between calls. The alternatives were a function that returns only a `Position` (it could not carry the winner) and two entry points, one for the position and one for the winner (the caller would then have to run them in the right order, and a caller who forgot the second would play on after a win). One entry point, one answer.

**D2. `TA::NextPhase` has three fields: `position`, `winner` and `skipped`.** `position` is a `TA::Position`; `winner` is a power identifier, or `nil` when nobody has won; `skipped` is `:adjustment`, or `nil`. It has a hash form and carries `format` 1, like `TA::CheckResult` and `TA::Adjudication`: the app keeps a record of what happened at a phase boundary, and a replayed boundary must give the same answer. `skipped` names only the adjustment phase, because only that phase is decided by this step: a retreat position that has no dislodged units is the same whether its retreat phase was played or never needed, so the step can't say which, and reports nothing about it (see D3).

**D3. What the step assumes about each input phase. (the contract of the step)** The position can't tell a pending phase from a finished one, so the step reads each phase by the one way the earlier entry points leave it, and the caller's flow keeps to that.

| The position is | The step takes it to be | The next position |
|---|---|---|
| Phase `:movement` | Not the end of any phase: `TA.adjudicate` never returns one, so a caller who passes one skipped a step | The step raises `TA::InvalidInput` |
| Phase `:retreat` with dislodged units | The movement phase's result, with the retreat phase still to play | The same position, unchanged. The retreat phase is next. Nothing is skipped and nobody has won |
| Phase `:retreat` with no dislodged units, season `:spring` | The retreat phase is over (spec 036 D5), whether it was played or never needed | The fall of the same year, phase `:movement`; the same units and ownership; no dislodged units or standoffs |
| Phase `:retreat` with no dislodged units, season `:fall` | The same, at the end of a year | Ownership is updated by `TA.capture_centers` (spec 037 D4). Then the solo-victory check (D5). Then the adjustment phase, or the spring of the next year when no adjustment is needed (D6) |
| Phase `:adjustment` | The adjustment phase is over (spec 037 D11): the caller passes the position `TA.adjudicate` returned for it | The spring of the next year, phase `:movement`; the same units and ownership; no dislodged units or standoffs. Nothing is skipped and the solo-victory check is not made again (D5) |

A retreat position with no dislodged units may still hold standoffs (the movement phase leaves them there). They are dropped in every next position that has no retreat phase: a movement position can't hold them. The season of an adjustment position is not looked at (spec 037 D1): the next position after an adjustment is the spring of the next year whatever the season was. The caller's flow is therefore: after every `TA.adjudicate`, pass the position of its result to `TA.next_phase`, and play the phase of the position that comes back. The caller never passes a position that `TA.next_phase` returned in the adjustment phase to `TA.next_phase` again until that phase has been adjudicated, since that would read as "adjustment over" and skip the phase.

**D4. The threshold is map data: `victory_centers`, 18 in the classic map, read with `Map#victory_centers`.** The rule is "more than half of the supply centers", and how many supply centers there are is a fact of the map (the architecture note says maps are data so that variants stay possible without a rewrite). A constant in the code would have to be changed for a variant. The data file gains one key; the map loader checks that it is an `Integer`, more than half of the supply centers and no more than all of them. "More than half" makes it impossible for two powers to reach it at once, so the check never has to break a tie. `Map#victory_centers` is an addition to the map queries.

**D5. A solo victory is checked once a year, at the end of the fall, right after the ownership change and before the adjustment phase. (maintainer ruling, option A)** Only the fall step (a retreat position in the fall with no dislodged units) checks it: ownership changes only then (spec 037 D4), and the game is decided by the centers a power holds at the end of a year. A power wins when, after `TA.capture_centers`, the count of supply centers that `ownership` gives it is at least `victory_centers`. When one does, the game is over: the adjustment phase is not played, and `NextPhase#winner` is that power. The adjustment step doesn't check again, since adjustments never change `ownership`; a position that reached it with a winner would have been stopped earlier. A spring step doesn't check either: a position in the spring is never the end of a year.

The maintainer ruled on the timing: this reading, and not the other one, in which the winner would be found after the adjustment phase. Ownership is the same in both, so the winner would be the same; the difference is only whether one more phase is played. The DATC has no case for it, and the rulebook is not in the repository, so `docs/ruleset.md` records it as the maintainer's ruling.

**D6. After a fall, the adjustment phase is played when some power has something to do. Otherwise it is skipped. (accepted at Gate A; the extra condition for builds refines the wording of spec 037 D4, and `docs/ruleset.md` and `docs/interface.md` say so)** The step builds the candidate adjustment position (the position after the ownership change, in the fall of the same year, phase `:adjustment`, no dislodged units or standoffs) and asks of it, for each power, whether it has a count:

- **Disbands:** a power with `disbands` above 0 has something to do.
- **Builds:** a power with `builds` above 0 has something to do only when `TA.legal_builds` lists at least one build for it. A power that is owed builds but has no free home center can't act, and an empty phase would only make the host wait for orders that can't be given.

When no power has something to do, the adjustment phase is skipped: the next position is the spring of the next year and `skipped` is `:adjustment`. This reads "asks `TA.adjustment_counts` whether anyone has anything to build or disband" (spec 037 D4) with the extra condition for builds. The plain reading ("builds above 0") is the alternative; it would keep a phase with nothing playable in it. The step calls `TA.adjustment_counts` and `TA.legal_builds` and decides nothing they decide.

**D7. When a power has won, there is no next phase. The position is the final position, and the step is idempotent.** `NextPhase#position` is the position after the ownership change, in the fall of the same year, phase `:retreat`, with no dislodged units and no standoffs: the position as it stands at the end of the game. `skipped` is `nil`. Passing that position to the step again gives the same `NextPhase`, since the ownership change has already been made. The caller shows the winner and stops asking for phases. The gem doesn't forbid more play: the other entry points work on any position, so a host who wants to carry on a game that was won can still adjudicate orders. But the step never leaves a won position (every fall step from it gives the winner again), so the app would have to build the following positions itself. Ending a game is the app's act.

**D8. Draws, year limits and eliminations are out of scope.** A draw is a vote of the players; a year limit is a house rule; a power is "eliminated" when it has no center and no unit, which `TA.adjustment_counts` already shows (`centers` and `units` both 0). None changes what the gem adjudicates, so none gets a result in `NextPhase`. This declines the elimination that spec 037 pointed at #38.

**D9. The hash form of `TA::Position` is unchanged, and `format` stays `1`. (accepted by the coordinator)** No field is added to say that a phase is pending or finished: the caller's flow says it, as specs 036 and 037 decided. `TA::NextPhase` is a new value object with its own hash form and `format` 1; a new object with `format` 1 is an addition (like `TA::Outcome` in 0.2.0), not a change to a stored value. A `NextPhase` can't be read by 0.2.0, which is expected for an addition.

**D10. The step raises `TA::InvalidInput` for two inputs only.** An argument that is not a `TA::Position`, and a position in the movement phase (D3). A rule failure never raises, and every other position gives an answer, including one that no caller should pass (an adjustment position that is still pending, which reads as over). This adds a phase-based raise to the entry points, as `TA.adjudicate` had in 0.2.0 for positions that weren't in a movement phase; the sentence of "Errors" that says nothing else is raised once the inputs are built is reworded to name it.

**D11. The year never has a limit.** After an adjustment (or a skip) the year is the year plus one. Nothing bounds the year.

## The rule

Given a position `p`, `NextPhase` is, in order:

1. `p` is not a `TA::Position`: raise. `p.phase` is `:movement`: raise.
2. `p.phase` is `:adjustment`: the next position is `p` in the spring of `p.year + 1`, phase `:movement`, no dislodged units, no standoffs. `winner` and `skipped` are `nil`.
3. `p.phase` is `:retreat` and `p.dislodged_units` is not empty: the next position is `p`. `winner` and `skipped` are `nil`.
4. `p.phase` is `:retreat`, no dislodged units, `p.season` is `:spring`: the next position is `p` in the fall of the same year, phase `:movement`, no standoffs. `winner` and `skipped` are `nil`.
5. `p.phase` is `:retreat`, no dislodged units, `p.season` is `:fall`: let `q` be `TA.capture_centers(p)` with no standoffs.
   1. When a power owns at least `victory_centers` of the supply centers in `q.ownership`: the next position is `q`, `winner` is that power, `skipped` is `nil`.
   2. Otherwise let `a` be `q` in the phase `:adjustment`. When some power has `disbands` above 0 in `TA.adjustment_counts(a)`, or `builds` above 0 and a non-empty `TA.legal_builds(a, power)`: the next position is `a`, and `winner` and `skipped` are `nil`.
   3. Otherwise the next position is `q` in the spring of `p.year + 1`, phase `:movement`; `winner` is `nil` and `skipped` is `:adjustment`.

## Interface (what this feature adds to `docs/interface.md`)

```ruby
TA.next_phase(position)    # => TA::NextPhase
TA::Map.classic.victory_centers   # => 18
```

### `TA::NextPhase`

An immutable `Data` class carrying `format`. Fields: `position` (a `TA::Position`), `winner` (a power identifier, or `nil`) and `skipped` (`:adjustment`, or `nil`).

```ruby
step = TA.next_phase(over.(balanced))   # `over` and `balanced` are defined under "TA.next_phase(position)" below
step.to_h
# => {"format" => 1, "position" => {...a position's hash form...}, "winner" => nil, "skipped" => "adjustment"}
TA::NextPhase.from_h(JSON.parse(JSON.generate(step.to_h))) == step   # => true
```

The hash form is `{"format" => 1, "position" => <position hash>, "winner" => <power string or nil>, "skipped" => <"adjustment" or nil>}`. `from_h` raises `TA::InvalidInput` for a missing or unknown key, a missing or unknown `format`, or a value of the wrong kind. These are impossible objects, and raise on `new`, `from_h` and `Marshal.load`:

- a `skipped` other than `nil` or `:adjustment`;
- a `winner` that is not a power identifier or `nil`;
- a winner with a `skipped`;
- a winner whose position is not a fall retreat position with no dislodged units and no standoffs, or in which the winner owns fewer than `victory_centers` centers;
- a `skipped` of `:adjustment` whose position is not the spring, phase `:movement`.

### `TA.next_phase(position)`

Takes a `TA::Position` and returns a `TA::NextPhase`, by the rule above and the table of D3. It raises `TA::InvalidInput` for an argument that is not a `TA::Position` (the message includes the argument) and for a position in the movement phase.

The examples use the positions of the adjustment examples in `docs/interface.md` (`russia`, `france`, `germany`), here in the retreat phase:

```ruby
over = ->(position) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: position.units, ownership: position.ownership, dislodged_units: [], standoffs: []) }
step = TA.next_phase(over.(france))                  # one disband is due
[step.position.phase, step.position.season, step.skipped, step.winner]   # => [:adjustment, :fall, nil, nil]
step = TA.next_phase(over.(germany))                 # one build is due, Kiel is free
step.position.phase                                  # => :adjustment
balanced = board.([army.(:france, :par)], {par: :france})     # `board` as in the adjustment examples
step = TA.next_phase(over.(balanced))                # nothing to build or disband
[step.position.season, step.position.year, step.position.phase, step.skipped]   # => [:spring, 1902, :movement, :adjustment]
```

### `Map#victory_centers`

Returns an `Integer`, the number of supply centers a power needs to win alone. 18 for the classic map, which has 34.

## User Stories

Every acceptance criterion is verified by a passing spec in this pull request, except those marked (review), which the implementation review and the pull request check.

### Story 1: The first example

**As an** app developer
**I want** the position of the next phase from the position at the end of this one
**So that** the app stops building the next position by hand

- [ ] **AC-1.1** Given a position in the spring of 1901 in the retreat phase with no dislodged units (a movement phase in which nothing was dislodged and one province was left empty by a standoff) When `TA.next_phase(position)` is called Then the result's position is the fall of 1901, phase `:movement`, with the same units and the same ownership, no dislodged units and no standoffs; `winner` and `skipped` are `nil`. This is the first spec written; it fails until `TA.next_phase` exists
- [ ] **AC-1.2** Given the same position and a copy rebuilt from `to_h` and `from_h` When stepped Then the two results are equal, and the given position is not changed

### Story 2: The retreat phase

**As an** app developer
**I want** the step to know whether a retreat phase is needed
**So that** a retreat phase is played only when a unit was dislodged

- [ ] **AC-2.1** Given the result position of `TA.adjudicate` for a spring movement phase in which a unit was dislodged When stepped Then the result's position equals the given one, and `winner` and `skipped` are `nil`: the retreat phase is next
- [ ] **AC-2.2** Given the same, in the fall When stepped Then the same: the position comes back unchanged, with no ownership change yet
- [ ] **AC-2.3** Given a spring retreat position whose dislodged units have all retreated or been disbanded (the result of `TA.adjudicate` for a retreat phase) When stepped Then the next position is the fall of the same year in the movement phase, with the retreated units where they ended, and ownership unchanged (spec 036 D5)
- [ ] **AC-2.4** Given a spring retreat position with no dislodged units that no retreat phase ever produced (a movement phase in which nobody was dislodged) When stepped Then the answer is the same as in AC-2.3, so the step can't tell the two apart and reports no skipped retreat phase
- [ ] **AC-2.5** Given a retreat position in the fall with dislodged units When stepped Then it is returned unchanged and no ownership is captured, even for a center that holds a unit
- [ ] **AC-2.6** Given a spring retreat position in which a power owns 18 or more centers When stepped Then nobody wins: the check is made at the end of a fall only (D5)

### Story 3: The end of a fall

**As an** app developer
**I want** the ownership updated and the adjustment phase decided
**So that** the app opens the right phase after the fall

- [ ] **AC-3.1** Given a fall retreat position with no dislodged units, Germany's army standing in Belgium (unowned) and France's army standing in Munich (owned by Germany) When stepped Then the next position's `ownership` has `bel` for Germany and `mun` for France, and every other entry of `ownership` is as before (spec 037 D4); the phase that follows is whatever Story 3 says for the counts of that board
- [ ] **AC-3.2** Given a fall position in which a power has more units than centers (France in the examples: one center, two armies) When stepped Then the next position is in the fall of the same year, phase `:adjustment`, with the units and the updated ownership, no dislodged units and no standoffs; `skipped` is `nil`
- [ ] **AC-3.3** Given a fall position in which a power has more centers than units and a free home center (Germany: three centers, two armies, Kiel free) When stepped Then the next position is in the adjustment phase
- [ ] **AC-3.4** Given a fall position in which every power has as many units as centers When stepped Then the next position is the spring of the next year, phase `:movement`, with the same units and the updated ownership; `skipped` is `:adjustment`
- [ ] **AC-3.5** Given a fall position in which a power is owed a build but every owned home center is occupied, or it owns none, and no power has a disband due When stepped Then the adjustment phase is skipped as in AC-3.4 (D6), and `TA.adjustment_counts` of the same position still shows the build (the step reads the legal builds, not the count alone)
- [ ] **AC-3.6** Given a fall position in which one power has a build with a free home center and another has none When stepped Then the adjustment phase is played
- [ ] **AC-3.7** Given a power with no center and units still standing (civil disorder) When stepped Then the adjustment phase is played, since disbands are due
- [ ] **AC-3.8** Given the board of spec 037 AC-2.5 (a fall movement position in which France's army takes Belgium with support from Burgundy and dislodges Germany's holding army; France at 4 centers and 4 units) When it is run through the flow: `TA.adjudicate` for the movement phase; `TA.next_phase` of its result (the retreat position holds a dislodged unit, so it comes back unchanged: AC-2.2); `TA.adjudicate` for the retreat phase with no orders (the dislodged army is disbanded by an implied `Disband`); `TA.next_phase` of that result Then the last step's position is in the fall of 1901, phase `:adjustment`, France owns Belgium, and `TA.adjustment_counts` of it gives France `centers: 5, units: 4, builds: 1, disbands: 0`
- [ ] **AC-3.9** Given any fall step Then the units and the year of the next position are those of the given one, and its `ownership` equals that of `TA.capture_centers` of the given position
- [ ] **AC-3.10** Given a retreat position in the fall that holds a standoff and no dislodged unit When stepped Then the next position (adjustment or spring) has no standoffs

### Story 4: The adjustment phase is over

**As an** app developer
**I want** the next year to open after an adjustment
**So that** the game goes round

- [ ] **AC-4.1** Given the position `TA.adjudicate` returned for an adjustment phase (spec 037 D11) When stepped Then the next position is the spring of the next year, phase `:movement`, with the same units and the same ownership; `winner` and `skipped` are `nil`
- [ ] **AC-4.2** Given the same position with a dislodged unit and a standoff left in it by hand When stepped Then the next position holds neither (a movement position can't hold them)
- [ ] **AC-4.3** Given an adjustment position in the spring (which the gem accepts, spec 037 D1) When stepped Then the next position is still the spring of the next year
- [ ] **AC-4.4** Given a position of the adjustment phase in which one power still owns 18 centers When stepped Then `winner` is `nil`: the check is made once, in the fall step (D5)
- [ ] **AC-4.5** Given the chain of AC-3.8 carried on: the adjustment phase adjudicated with France's build, then stepped Then the next position is the spring of the next year with France's new army standing in its home center and France's five centers owned

### Story 5: The solo victory

**As an** app developer
**I want** the step to say when a power has won
**So that** the app ends the game at the right moment

- [ ] **AC-5.1** Given a fall retreat position with no dislodged units in which Germany owns 18 supply centers When stepped Then `winner` is `:germany`, `skipped` is `nil`, and the position is the given one with ownership captured and no standoffs, still the fall retreat position (D7)
- [ ] **AC-5.2** Given a fall position in which Germany owns 17 centers, and a unit of Germany standing in an 18th center that is unowned or owned by France (the army arrived this fall) When stepped Then `winner` is `:germany`: the check is made after the ownership change
- [ ] **AC-5.3** Given a fall in which Germany owns 18 centers before the movement phase, and a French army dislodges the German army that holds one of them (the German army has nowhere to retreat and is disbanded), the movement phase and the retreat phase both adjudicated by `TA.adjudicate` When the result of the retreat phase is stepped Then the center now belongs to France, Germany is at 17, and nobody wins: the check counts the centers after the ownership change, not before it, and a dislodged unit captured nothing (spec 037 D4)
- [ ] **AC-5.4** Given a fall position in which the powers with the most centers own 17 and 16 When stepped Then `winner` is `nil` and the phase that follows is decided as in Story 3
- [ ] **AC-5.5** Given a winner who also has disbands due, and a second power with builds due When stepped Then the adjustment phase is not played: the next position is the final position and `winner` is set
- [ ] **AC-5.6** Given the result of AC-5.1 When it is passed to `TA.next_phase` again Then the second result equals the first (D7)
- [ ] **AC-5.7** Given `TA::Map.classic.victory_centers` Then it is 18, which is more than half of the 34 supply centers
- [ ] **AC-5.8** Given a copy of `data/maps/classic.yml` written to a temporary file with `victory_centers` missing, not an integer, 0, 17 (half of the 34, which is not more than half), or 35 When the spec calls the map's private loader on it (`TA::Map.send(:from_file, path)`; the loader and the constructor are private, so this is the only way to reach them) Then it raises `TA::InvalidInput`, and the same copy with 18 loads and answers 18. The loader has no validation of its own today; this adds the check for this one key, and `Map#initialize` gains a `victory_centers:` keyword

### Story 6: Inputs and errors

**As** the maintainer
**I want** the step's refusals to be few and exact
**So that** a wrong flow in the app shows at once and a right one never raises

- [ ] **AC-6.1** Given a value that is not a `TA::Position` (`nil`, a `Hash`, a position's hash form) When `TA.next_phase` is called Then it raises `TA::InvalidInput` and the message includes the argument
- [ ] **AC-6.2** Given a position in the movement phase, the starting position of the classic map among them When stepped Then it raises `TA::InvalidInput`, and the message says that a movement position is not the end of a phase
- [ ] **AC-6.3** Given every position of the two samples of Story 9 that is not in the movement phase (retreat or adjustment, any season, any units) When stepped Then it never raises
- [ ] **AC-6.4** Given the same position twice, or the position rebuilt from its hash form Then the results are equal

### Story 7: Value objects

**As** the maintainer
**I want** the new object to keep every guarantee of the old ones
**So that** a phase boundary can always be saved and replayed

- [ ] **AC-7.1** Given `TA::NextPhase` Then it is an immutable `Data` class, with `to_h` and `from_h` that round-trip through JSON (a `nil` winner and a `nil` skipped stay `nil`), carries `format` `1`, raises `TA::InvalidInput` on a missing or unknown key or a wrong or missing `format`, survives `Marshal` as the other value objects do, and its `position` is a `TA::Position`
- [ ] **AC-7.2** Given each impossible object of "`TA::NextPhase`" above When built by `new`, by `from_h` or by `Marshal.load` of an edited payload Then it raises `TA::InvalidInput`
- [ ] **AC-7.3** Given `TA::Position` Then its hash form and its `format` are unchanged, pinned by a spec that compares the hash form of a position with a literal
- [ ] **AC-7.4** Given the gem is loaded Then `TA.singleton_methods(false)` is `[:adjudicate, :adjustment_counts, :capture_centers, :check, :legal_builds, :legal_orders, :next_phase, :retreat_options]` and `TA.constants` gains `NextPhase` and nothing else, compared without regard to order; the new internal code is not reachable as a constant
- [ ] **AC-7.5** Given the existing specs Then they pass unchanged, except the one assertion that pins the public method list and the public constants (`spec/trucebearer/adjudicator/legal_orders_spec.rb`, which AC-7.4 replaces), and any assertion that the map's constructor takes the old keywords (the plan names each)

### Story 8: Hand-written scenarios, since the DATC has none

**As** the maintainer
**I want** the cases of this feature written down as data
**So that** each rule has an example that can be read

The DATC has no cases for the step between phases, nor for a solo victory. Where the earlier phases are proved by DATC fixtures, this one has hand-written scenario fixtures, in our own words, in `spec/next_phase/`.

- [ ] **AC-8.1** Given the scenarios of the table below When the specs run Then there is one fixture file for each, in `spec/next_phase/`, named by a number and a slug (`01-spring-retreat-over.yml`), each holding a summary in our own words, the given position, and the expected next position, `winner` and `skipped`, and each passes. The scenarios: (1) spring retreat over, standoff dropped; (2) spring retreat pending; (3) fall retreat pending; (4) fall, builds due and a free home center; (5) fall, disbands due; (6) fall, balanced, skipped; (7) fall, a build owed with no free home center, skipped; (8) fall, a build owed to one power and none to the other, played; (9) fall, 17 centers, no winner; (10) fall, 18 centers, winner; (11) fall, the 18th center taken by a unit that stands in it; (12) fall, a power at 18 centers before the fall loses one to another power's unit, drops to 17, no winner; (13) spring, 18 centers, no winner; (14) adjustment over, spring of the next year; (15) adjustment over, stale dislodged unit and standoff dropped; (16) fall, a power with units and no centers, played; (17) fall, a winner who also has disbands due, game over; (18) fall, a unit that retreated into a center takes it; (19) fall, a vacated center keeps its owner; (20) fall, more than 18 centers, winner; (21) fall, a standoff dropped, no winner, adjustment skipped; (22) adjustment over in the spring, next year's spring; (23) adjustment over with 18 centers, no winner; (24) a power with no centers and no units, nothing due for it, skipped when no other power has anything; (25) the won position stepped again, the same result
- [ ] **AC-8.2** Given the fixture loader Then it rejects a fixture that has a missing or unknown key, as the DATC loaders do, and a spec proves it with a bad sample
- [ ] **AC-8.3** (review) Given the fixtures, spec names and comments Then none quotes the DATC or the rulebook, and no name contains or echoes the game's trademarked name or its three-letter prefix

### Story 9: A whole year, one reference

**As** the maintainer
**I want** whole years of play walked on random boards against a slow independent reference
**So that** a rule the scenarios don't reach can't hide

- [ ] **AC-9.1** Given at least 150 seeded walks, each starting from a random spring movement position (random ownership and units on and off centers, fleets on split coasts and random orders for the movement phase, with a third of the boards holding one power at 17 or 18 centers with an army on each, a sixth crowding every home center with armies, and a sixth built around a fight so that units are dislodged) When each is run by `TA.adjudicate` and `TA.next_phase` through two years (spring 1901 to spring 1903) or until a winner is found, with random legal retreat orders, and random builds and disbands (legal and illegal, too many, too few), and the walk steps after every adjudication, Then at every step the result of `TA.next_phase` equals that of a reference written in the spec from the rules in this document. The reference decides without calling `TA.next_phase`, `TA.capture_centers`, `TA.adjustment_counts`, `TA.legal_builds` or `Map#victory_centers`: it counts centers from `ownership` and units from `units`, works out the free home centers from the map data, and takes the threshold as half of the supply centers, plus one
- [ ] **AC-9.2** Given every walk Then: the phases follow each other only as D3 allows (movement, then retreat only when a unit was dislodged, then the fall movement, retreat when needed, then adjustment only when a power has something to do, then the spring of the next year); ownership changes only at the step that ends a fall, only to the power of a unit standing in a center, and never in a spring; the units of the next position equal those of the given one; the year grows by one exactly when an adjustment is over or skipped, so it grows twice in a two-year walk; no two powers reach the threshold at once; a winner's position stepped again gives the same result (AC-5.6); and every next position round-trips through `to_h` and `from_h`
- [ ] **AC-9.3** Given the walks Then the sample reaches each of these at least five times, which the spec asserts so that a sample that never reaches one fails: a retreat pending, a retreat that was never needed, an adjustment played, an adjustment skipped because nothing is due, an adjustment skipped because the only builds owed have no free home center, a winner, and a power that stands at 17 centers after the ownership change without winning. The generator is biased to reach them (some boards have all home centers occupied, some have one power at 17 or 18 centers), and says so in its comment
- [ ] **AC-9.4** Given the walk that reaches an adjustment phase Then the adjustment phase adjudicated by `TA.adjudicate` and stepped gives the spring of the next year, and its units are those of the adjudication
- [ ] **AC-9.5** Given a second sample of at least 100 hand-made odd positions (an adjustment position in the spring with stale dislodged units and standoffs, a retreat position with standoffs and no dislodged unit, positions of every season and phase with any units and ownership) Then each is stepped and equals the reference, or raises `TA::InvalidInput` exactly when it is in the movement phase

### Story 10: The record

**As** the maintainer
**I want** the contract and the choices written down
**So that** the document stays true

- [ ] **AC-10.1** Given every Ruby example in the new `## The next phase` section of `docs/interface.md`, built as the document builds it When the specs run Then each is a passing example. This includes the examples above
- [ ] **AC-10.2** (review) Given `docs/interface.md` Then: the Releases table lists the next phase against `0.3.0`; the section `## The next phase` says what this spec says (the table of D3, the flow, the solo victory, the skip rule); "Map" lists `Map#victory_centers`; "Value objects" lists `TA::NextPhase` among the stored objects; "Releases" and the "Adjustments" section reflect it; "Errors" names the two raises of `TA.next_phase` and its sentence that nothing else raises is reworded; and each sentence that gave the next phase to #38 or says "until #38 arrives" is replaced (the "The next position" paragraph of the movement phase, "Adjudicating a retreat phase", "Ownership after a fall" and "Adjudicating an adjustment phase", and any other found by a search for "#38"); and `adjudicator/AGENTS.md` names the next phase among what the gem knows and the victory threshold among what the map data holds
- [ ] **AC-10.3** (review) Given `docs/ruleset.md` Then it has an entry for each of D3's phase reading, D4 and D5 (the solo victory and its threshold, a rulebook rule, with the timing recorded as the maintainer's ruling), D6 (when an adjustment phase is skipped), D7 (the final position) and D8 (draws, limits and eliminations are not rules of the gem); and the two rows that say that #38 owns the moment the ownership change is applied (the capture row and the count row) now say that `TA.next_phase` applies it
- [ ] **AC-10.4** (review) Given `adjudicator/CHANGELOG.md` Then "Unreleased, Added" lists `TA.next_phase`, `TA::NextPhase` and `Map#victory_centers`, each citing #38, and says that the sentences of `docs/interface.md` that gave the next phase to #38 now point to `TA.next_phase`; and the earlier "Unreleased" lines that name #38 as the one to call `TA.capture_centers` and the next position are amended to say that `TA.next_phase` does. These are additions to a 0.3.0 that no release carries yet, so nothing is listed under "Changed"
- [ ] **AC-10.5** (review) Given the pull request Then it touches only paths under `adjudicator/`; and, since every change is an addition (a new entry point, a new value object, a new map query, a new key in the map data) and no earlier entry point or hash form changes, no "Interface change" Issue is opened, and the pull request says why. The guidance that the app builds the next position itself still works. A comment on the app-side upgrade Issue (#144) saying that `TA.next_phase` now exists is left to the coordinator. The boundary list of `docs/architecture.md` (a root file) is not touched here; a `repo` Issue for it is left to the coordinator
- [ ] **AC-10.6** (review) Given the pull request description Then it records the implementation review, and what was done about each finding

## Functional Requirements

### FR-1: `TA.next_phase`

**Must:** apply the rule above and the table of D3; return a `TA::NextPhase`; call `TA.capture_centers`, `TA.adjustment_counts` and `TA.legal_builds` for the fall step and decide nothing they decide; leave the given position untouched (all value objects are immutable).
**Must not:** raise for anything but an argument of the wrong class or a movement-phase position; look at orders, at a clock or at any state outside the position; change what any earlier entry point does.

### FR-2: `TA::NextPhase`

**Must:** be built like the other stored value objects (Data, `to_h`, `from_h`, `format`, `Marshal`), with the validation listed under "`TA::NextPhase`".
**Must not:** change the hash form of any earlier class.

### FR-3: `Map#victory_centers`

**Must:** be read from the map data, validated at load as D4 says, and be the only place the threshold lives.
**Must not:** be a constant of the code.

### FR-4: Fixtures

**Must:** put the scenarios of AC-8.1 in `spec/next_phase/`, loaded by a loader that rejects a missing or unknown key.
**Must not:** quote the DATC or the rulebook.

### FR-5: Documents

**Must:** update `docs/interface.md`, `docs/ruleset.md` and `CHANGELOG.md` as Story 10 says.
**Must not:** change anything outside `adjudicator/`.

## Non-Functional Requirements

### Performance

No target. The step runs one ownership change, one count and at most seven legal-build listings, once per phase. The spec suite's total time must not grow by more than a few seconds; the whole-year walks are the largest addition and are sized for that.

### Reliability

- Every call is deterministic: the same position gives an equal result.
- Only `TA::InvalidInput` is raised, and only for the inputs this spec lists.

### Security

- No input is evaluated or read from disk by the gem, except the map file at load, read with `YAML.safe_load_file`. The fixtures are read the same way, with no aliases and no classes.

### Licensing and names

- Fixtures are original and cite no text of the DATC or the rulebook. No name contains or echoes the game's trademarked name or its three-letter prefix.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| The argument is not a `TA::Position` | Raises `TA::InvalidInput`; the message includes the argument |
| The position is in the movement phase | Raises `TA::InvalidInput`; the message says it is not the end of a phase |
| A retreat position that still has dislodged units | Returned unchanged; nothing skipped, nobody has won |
| An adjustment position that has not been adjudicated yet | Read as "adjustment over": the spring of the next year. This is the caller's mistake and the contract says so (D3, D10) |
| A fall in which a power owns `victory_centers` or more | `winner` is that power; the next position is the final position; no adjustment phase |
| A fall in which nobody has something to build or disband | The spring of the next year, `skipped` is `:adjustment` |
| A fall in which a build is owed but can't be placed, and no disband is due | The same: skipped |
| A `NextPhase` built with a winner that has too few centers, or a winner and a skipped phase together | Raises `TA::InvalidInput` |
| A data file with a `victory_centers` that is missing or out of range | Raises `TA::InvalidInput` at load |

## Open Questions

None blocking. The maintainer ruled on the one choice that was theirs (item 1); item 2 is a refinement of a wording they ruled on, accepted at Gate A.

1. **D5: when a solo victory is checked. Ruled by the maintainer: option A.** At the end of the fall, after the ownership change and before the adjustment phase, so that no adjustment phase is played in a game that has been won.
2. **D6: the skip rule reads the legal builds, not the count alone.** A power that is owed a build and has no free home center does not keep the phase alive. If the maintainer prefers the plain reading of spec 037 D4 ("builds above 0"), the cost is one clause of D6 and AC-3.5.
3. **D10: a movement-phase position raises.** The alternative is to return it unchanged, as a pending retreat position is. Raising shows a wrong flow at once: `TA.adjudicate` never returns a movement position, so nobody who follows the flow can reach this.
4. **D2: `skipped` names only `:adjustment`.** A skipped retreat phase can't be reported, since the position can't tell a played retreat phase from one that was never needed (AC-2.4). The app knows, since it saw whether the movement result held dislodged units.
5. **D2, D9: `NextPhase` has a hash form and a `format`.** The alternative is a read-only query result, like `AdjustmentCount`. It is stored-style because the app keeps a record of what happened at a phase boundary and replays it.
6. **D8: elimination is declined.** Spec 037 had pointed it at #38. The app can read it from `TA.adjustment_counts` (a power with `centers` and `units` both 0).
7. **No contradiction found** between the existing contract, `ruleset.md` and the hand-offs of specs 036 and 037.

## Out of Scope

A draw, a year limit and an elimination (D8), the release (#41), the DATC compliance report (#40), any change in `web/`, any change to what the earlier entry points do, and maps other than the classic one.
