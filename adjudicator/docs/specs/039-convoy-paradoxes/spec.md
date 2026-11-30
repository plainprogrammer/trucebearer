# Feature 039: Resolve convoy paradoxes

**Status:** Approved
**Version:** 1.2.2
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #39
**Branch:** `adjudicator/39-convoy-paradoxes`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.2.2 | 2026-11-29 | Record for AC-3.6 (wording only): the wide sweep ran the resolver and the reference over 10 500 seeded small convoy boards (the 500 of the suite, seeds 15 000 to 15 499, and 10 000 on five seed bases of this run: 100 000, 200 000, 300 000, 400 000 and 500 000, 2 000 boards each; spec 015's own seed bases for its 10 000 are not recorded, so its 1 157 flagged boards and the 1 188 here come from different boards and are not comparable), of which 1 188 are flagged. Every flagged board needed exactly one round of the rule (the other 9 312 needed none); no board reached the empty-core branch; on every flagged board the flag matched the reference, the board with the turned fleets carrying nothing had exactly one consistent result equal to the resolver's (results, `dislodged`, dislodged units), and each turned fleet met the cycle condition. No board needed a second round, so the "later rounds" text of "How it fits the passes" is untested by the seeded boards. The sweep script is not committed |
| 1.2.1 | 2026-11-29 | Gate B approved by the coordinator under the maintainer's delegation, with three wording changes made at Gate B (the precedent is spec 015 v1.2.1), none of which changes a result of the table:<br>• "Reads no other loop" is transitive (the loop reads nothing in another loop, directly or through other decisions) and counts only loops that hold a route decision, so that the core is never empty while a loop that holds a route decision exists.<br>• AC-3.1, AC-3.3 and AC-3.4: the reference does not find the core by a separate method. The core is defined over what the resolver's ranges have already decided (a move decided by strengths is not an open decision), and a brute-force reference has no ranges, so a separate finder would either copy the resolver or disagree with it for reasons that are not bugs. The reference checks what the rule must achieve instead: with the fleets the resolver turned carrying nothing, the board has exactly one consistent result, equal to the resolver's; each turned fleet carries a convoyed move and is attacked by a move; and a necessary condition for "loop only", built from the orders alone, holds. The twelve hand-derived fixtures are the independent oracle for which fleets are the core.<br>• The shuffled-orders check of spec 015 (AC-8.6) is extended to flagged boards (AC-3.5) |
| 1.2.0 | 2026-11-29 | Gate A approved by the coordinator under the maintainer's delegation, as proposed (round 2 approved; no third round). The Interface-change Issue of AC-4.4 is opened with the pull request and keeps to the `:disrupted` change. Status is now Approved |
| 1.1.1 | 2026-11-29 | Gate A review round 2 (approve, six non-blocking): the core is the loops that hold a route decision and read no other loop; the read-edges also include a convoyed rival's prevent strength, and "could change" means "appears in the formula"; wording of AC-2.1, AC-3.4 and Open Question 1 aligned |
| 1.1.0 | 2026-11-29 | Folded in the Gate A review (round 1, changes required, four blocking):<br>• The loop is now defined over open **decisions** (moves not yet decided, and routes still open), with an edge through a route, because a convoyed move that is already decided still cuts supports while its route is open. As first written, the core was empty for nine of the twelve cases.<br>• "Turned into a hold" is made exact: it only removes the fleet from the carriers of the move. Which moves go by convoy, and which convoy orders match, stay fixed by the original orders (6.G.11 must not fall back to land).<br>• Two wrong references fixed (the fleets of 6.F.28 that are not core; the AC of the empty-core branch). The empty-core test, termination and the flag are stated exactly.<br>• Non-blocking findings folded in: `:disrupted` is one condition; the other `interface.md` and `ruleset.md` edits are named; loops that wait on other loops; testing of AC-2.4, AC-2.6 and AC-5.6; the DATC-like wording of one sentence |
| 1.0.0 | 2026-11-29 | Initial draft. The paradox rule is the maintainer's ruling: Szykman's rule in its fleet-holds form, applied only to the loop (the options, and what each would do to the twelve cases and to the five that must stay clear, were put to the maintainer first; see "Why this rule") |

## Problem Statement

`TA.adjudicate` detects a convoy paradox and sets `paradox`, but does not resolve it (spec 015, "What a paradox does today"). Every move that is still undecided after strengths and circular movement fails, and the contract leaves every outcome of a flagged board unspecified "until 0.3". Twelve DATC cases (6.F.14 to 6.F.18, 6.F.22 to 6.F.24, 6.F.26 to 6.F.28 and 6.G.11) are fixtures that check only the flag and a valid position, and each carries a skipped example that names this Issue. A host who plays a game with convoys cannot be told what happened in such a phase, because the engine has no rule.

## Goals

- Choose and apply a paradox rule: **Szykman's rule in its fleet-holds form, applied only to the loop** (see "The rule"). Record it in `docs/ruleset.md` (row 4.A.2) with the cases it settles.
- Give each of the twelve pending cases a fixed expected result, in a fixture with `after:` and a `result:` on every order, and make each pass.
- Keep 6.F.19, 6.F.20, 6.F.21, 6.F.25 and 6.F.29 exactly as they are: `paradox: false`, same results.
- Specify the outcomes of a flagged board in `docs/interface.md`, and widen `:disrupted` as the contract already allows.
- Update the independent reference and the random-board sweep of spec 015 so that they check the new rule, or explain in this spec why they stay as they are.

## Non-Goals

- **A different rule**, such as the printed rulebook's reversal rule, the 1982 rule or the all-hold rule. The maintainer chose Szykman's rule. The 1982 rule would also break the five cases that must stay clear.
- **Changing what the flag means.** `paradox` is `true` exactly when the orders hold a convoy paradox, as defined by the contract, and is detected exactly as spec 015 detects it. This feature changes what follows the detection, not the detection.
- **Retreats, adjustments, the next phase** (#36, #37 and others). Only the movement-phase adjudication changes.
- **A different map.** The classic map only.
- **Any change to `TA.adjudicate`'s signature, to a value object's shape or to its hash form.** `Resolver` stays internal.

## Users and Context

**Primary users:** the app, which calls `TA.adjudicate` once per movement phase and shows the outcomes to a table of players; the maintainer, who plays with convoys in the playtest; and the author of the release that carries this (0.3.0).

The app does not need to change. It already reads the outcomes and `paradox` as they are. After this feature, the outcomes of a flagged board mean what they say (before, they were unspecified). The app may use the flag to tell the host that the phase held a paradox.

## The rule

This extends the resolver of specs 014 and 015. Everything there still applies. The terms **matching**, **working convoy route** and **convoy paradox** are those of `docs/interface.md` under "Terms used in adjudication". **Residue** is the term of spec 015, "Detecting a paradox".

### Why this rule

The maintainer chose among four options. The DATC prefers the one taken, says that every adjudicator written since the DATC uses it, and states results for all twelve cases under it. The others:

- **The printed rulebook's rule** (a convoyed army does not cut the support of a unit that backs an attack on a fleet its convoy needs) settles the simple cases, but gives no answer for the betrayal case, the second-order cases and the ring (6.F.18, 6.F.22 to 6.F.24, 6.F.27, 6.F.28), so it would need a second rule behind it. In 6.F.17 it also lets the convoyed army dislodge the unit that shielded the fleet.
- **The 1982 rule** settles every case, but changes 6.F.19, 6.F.20, 6.F.21, 6.F.29 and (by our reading) 6.F.25, which must stay as they are (`ruleset.md`, 4.A.2).
- **The all-hold rule** fails every move of the loop and never dislodges the fleet. It differs from the DATC's preferred result already at the simplest case, 6.F.14.

### What it says

When the orders hold a convoy paradox, each convoying fleet that is part of the loop is treated as if it had been ordered to hold instead of to convoy. The army it carried then has no route through it, and its move fails if every one of its routes goes through such a fleet. Everything else is adjudicated as usual, so the fleet can be attacked, supported and dislodged like any holding fleet.

This is exact in the following sense. **Which moves go by convoy, and which convoy orders match which moves, are fixed by the original orders and never change** (spec 015, "Which moves go by convoy"; this is what keeps 6.G.11 from falling back to a land move, `ruleset.md` row 4.A.3). The rule only removes the fleet from the fleets that carry the move. A convoy order never changes how strong its fleet is: a fleet that convoys already counts as a unit that stays, and a support to hold already matches it. So the only effect of the rule is on routes.

### Which fleets: the loop

The rule applies only to the fleets of the loop, so that an unrelated convoy next to a paradox is untouched (DATC 6.F.15, 6.F.26).

After the ranges and circular movement have decided what they can, the moves still undecided are the residue (spec 015). The loop is found among the **open decisions**, of two kinds:

- **a move's success**, for each residue move;
- **a convoyed move's route**, for each convoyed move whose route is still open, **whether or not the move itself is already decided**. A convoyed army that can't win its attack still cuts a support while it has a route, so its route matters even after its success is decided (this is the case in 6.F.14, where Brest to London fails on strength at once, and its route still decides London's support).

One open decision **reads** another in three ways. "Could change" means that the other appears in the formula that decides the first (a strength, a cut, a dislodgement), not that it can alter the verdict numerically, so that two independent implementations build the same graph:

1. A move's success reads another residue move's success when learning whether the other succeeded could change what decides the first: through strengths, through a support the other cuts by dislodging its supporter, or because the unit in the first move's destination is the other move's unit.
2. A move's success reads a convoyed move's route when that route could change what decides the first: the convoyed move is the first move itself (its attack and prevent strength), or it is a rival into the same destination (its prevent strength), or it moves into the province of a supporter whose support the first move's decision counts (it would cut the support).
3. A convoyed move's route reads a residue move's success when that move goes into the province of a fleet that carries the convoyed move (dislodging the fleet breaks the route).

A **loop** is a set of open decisions that read one another all the way round: a group of more than one decision in which each can be reached from each, or a decision that reads itself. A decision that only reads a loop, without being read by it, is not in the loop.

The **core** is made of the loops that contain at least one route decision and that read, directly or through other decisions, no other loop that holds a route decision. The **core fleets** of a loop are the fleets that carry a convoyed move whose route is in the loop and that a move whose success is in the loop goes into. A fleet that carries a core move but that no move of the loop attacks is not a core fleet, and keeps its convoy order (the fleets in the North Atlantic Ocean and the Barents Sea of 6.F.28 are examples: they carry convoyed armies of the ring, and nobody attacks them).

All core fleets of all core loops are turned into holds **at once**, so that second-order paradoxes, tied paradoxes and the ring of six (6.F.22 to 6.F.24, 6.F.28) are handled by one step, and two separate loops (6.F.27) by the same one. A loop that only reads another loop is not in the core of this round; if a residue is left once the round is done, the next round deals with it (see below).

### How it fits the passes

The resolver decides moves by ranges and then circular movement, as before. When neither decides anything and moves are still undecided, **the orders hold a convoy paradox: `paradox` is set to `true`**, whatever follows (detection is exactly spec 015's). Then:

1. Find the core. If it has **no core fleet that is not already a hold**, this rule can decide nothing. By the argument of spec 015 and its sweep this does not happen; if it did, the moves still undecided fail as in spec 015, so the engine never raises. (A spec shows no seeded random board reaches this branch, AC-5.6.)
2. Turn the core fleets into holds and go back to deciding. A turned fleet carries no move from now on, so an army whose routes all go through turned fleets has a lost route.
3. If a residue appears again, repeat from the start of this list. Every round turns at least one fleet that was not a hold into one, and there are finitely many fleets, so it ends. (The sweep records whether any board needs a second round, AC-3.6.)

### The results

- A **move** whose route is lost has the result `:no_route`, as it does today. A move that goes by land is never affected.
- A **convoy order** of a core fleet has the result `:disrupted`, **whether or not the fleet was dislodged** (approved by the maintainer). `dislodged` on that outcome is `true` only when a move dislodged the fleet. A fleet that carries the same move but is not a core fleet keeps its result: `:given`, or `:disrupted` if a move dislodged it, as the contract says for other fleets on a route.
- A **support** is `:cut` or `:given` as the decisions say. In particular a support attacked by a convoyed move that has no route is not cut by it.
- `dislodged`, `by_convoy`, the units, the dislodged units and the standoffs are built from the decisions as for any board. No unit is lost or counted twice.
- `paradox` stays `true`. The outcomes of a flagged board are now **specified**: they are the results above (approved by the maintainer; this is an addition to the contract, not a break).
- `:disrupted` is **one condition**: the convoy did not stand, because its fleet was dislodged or because the paradox rule set it aside. It is not a new symbol (`interface.md`, "Two further promises").

For a board with `paradox: false`, nothing changes: the rule is never reached. This is what keeps 6.F.19, 6.F.20, 6.F.21, 6.F.25 and 6.F.29 as they are.

## DATC cases

Each of the twelve gets a fixture with `after:` and a `result:` and `dislodged:` on every order, replacing the fixtures of #15 (which have `paradox: true`, no `result:` and no `after:`). The results below are hand-derived from the rule above and agree with the results the DATC states for Szykman's rule; the labels are ours (DATC 4.E.2). Moves not listed as succeeding fail, and a move that fails because its route is lost has `:no_route`. In every case the supports and convoys that the table does not list keep the result `:given`.

| Case | Succeeds | Dislodged (by) | `:no_route` | `:disrupted` convoy orders (core fleets) | Other facts |
|---|---|---|---|---|---|
| 6.F.14 | Wales to the Channel | the French fleet in the Channel (Wales) | Brest to London | the Channel | London's support is given |
| 6.F.15 | Wales to the Channel; North Africa to Wales | the French fleet in the Channel (Wales) | Brest to London | the Channel | the Irish Sea and Mid-Atlantic convoys stay `:given` |
| 6.F.16 | none (both attacks on the Channel bounce) | none | Brest to London | the Channel, not dislodged | the Channel is occupied, so no standoff is recorded |
| 6.F.17 | none | none | Brest to London | the Channel, not dislodged | London is not dislodged; Yorkshire's support is given |
| 6.F.18 | none (Skagerrak bounces) | none | London to Belgium | the North Sea, not dislodged | Belgium's support is given |
| 6.F.22 | Edinburgh to the North Sea; Picardy to the Channel | the Russian fleet in the North Sea (Edinburgh); the French fleet in the Channel (Picardy) | Brest to London; Norway to Belgium | the North Sea; the Channel | |
| 6.F.23 | none | none | Brest to London; Norway to Belgium | the Channel; the North Sea, neither dislodged | |
| 6.F.24 | Edinburgh to the North Sea | the Russian fleet in the North Sea (Edinburgh) | Brest to London; Norway to Belgium | the Channel (not dislodged); the North Sea | the Irish Sea attack on the Channel bounces |
| 6.F.26 | Wales to the Channel; Spain to Brest; Clyde to Wales | the French fleet in the Channel (Wales); the French army in Brest (Spain, by convoy; the army's own move to London is `:no_route`) | Brest to London | the Channel | the Italian and Russian convoys stay `:given` |
| 6.F.27 | Aegean to Ionian | the Italian fleet in the Ionian (Aegean) | London to Belgium; Tunis to Greece | the North Sea (not dislodged); the Ionian | Skagerrak bounces |
| 6.F.28 | Finland to Bothnia; Prussia to the Baltic; Skagerrak to the North Sea; Norway to the Norwegian Sea; Wales to the Channel; Spain to the Mid-Atlantic | the six attacked convoy fleets: Bothnia (by Finland), the Baltic (by Prussia), the North Sea (by Skagerrak), the Channel (by Wales), the Norwegian Sea (by Norway), the Mid-Atlantic (by Spain) | the six convoyed armies | the six attacked fleets | the fleets in the North Atlantic Ocean and the Barents Sea keep `:given` |
| 6.G.11 | North Sea to Skagerrak | the Russian fleet in Skagerrak (North Sea) | Sweden to Norway | Skagerrak | Norway is not dislodged; Barents's support is given |

6.G.11 is read with no fall-back to land, as `ruleset.md` row 4.A.3 already says.

The five cases that must stay clear are untouched: their fixtures stay as they are, `paradox: false`.

### Fixture format

The loader of #14 and #15 accepts `paradox: true` only with no `after:`. It now accepts `paradox: true` **with** `after:`, `check:` and `result:` on every order, meaning "this case holds a convoy paradox, so the flag must be set and the result is the fixed one". A `paradox: true` without `after:` is refused (nothing is pending any more). Any other value of `paradox` is refused as before. The adjudication runner adjudicates every case with `after:`, and expects `paradox` to equal the fixture's.

## User Stories

Every acceptance criterion is verified by a passing spec in this pull request, except those marked (review), which the implementation review and the pull request check.

### Story 1: The twelve cases

**As** the maintainer
**I want** each paradox case of 6.F and 6.G to have the result the rule gives
**So that** the DATC is the test

**Acceptance criteria:**

- [ ] **AC-1.1** Given each of the twelve fixtures of the table above When adjudicated Then every order has the fixture's result and `dislodged`, the position equals `after:`, and `paradox` is `true`
- [ ] **AC-1.2** Given each of the twelve When the orders are given in another order Then the outcomes (by order), the position and the flag are the same
- [ ] **AC-1.3** Given the five cases 6.F.19, 6.F.20, 6.F.21, 6.F.25 and 6.F.29 Then each has `paradox: false` and the results of its existing fixture
- [ ] **AC-1.4** Given the twelve Then no example of the suite is `skip`ped or `pending` for #39, and the example named "gives the preferred result of the DATC" is gone
- [ ] **AC-1.5** Given 6.F.15 and 6.F.26 Then the convoys that are not part of the loop (Italy's, Russia's) are `:given` and their armies move: the rule touches only the core

### Story 2: The rule

**As** the app's author
**I want** a paradox to give the same result whatever order the orders arrive in, and without raising
**So that** the host sees one result

**Acceptance criteria:**

- [ ] **AC-2.1** Given a board whose residue holds a loop that holds a route decision When adjudicated Then `paradox` is `true` and each core fleet's convoy order is `:disrupted`, `dislodged` only when a move dislodged it
- [ ] **AC-2.2** Given a fleet that carries a core move but that no move of the loop attacks (6.F.28: the fleets in the North Atlantic Ocean and the Barents Sea) Then its convoy order stays `:given`
- [ ] **AC-2.3** Given two separate loops on one board (6.F.27) Then both are resolved, in one adjudication
- [ ] **AC-2.4** Given a board that holds a paradox and, in a disjoint part of the map, independent orders Then those orders have the same outcomes as when that part is adjudicated alone, and every unit is in the next position once
- [ ] **AC-2.5** Given every board Then `TA.adjudicate` raises nothing and every outcome is a valid `TA::Outcome`, one for each order and one for each implied hold
- [ ] **AC-2.6** Given a board with `paradox: false` Then the rule is never applied: its outcomes are those of #15 (shown by the 126 fixtures of #15, which include the five cases of AC-1.3, all unchanged, and by the seeded boards of #15, which give the same results as before)

### Story 3: The independent check

**As** a maintainer
**I want** the rule checked by something apart from the resolver
**So that** a rare combination can't give a wrong result in a game

**Acceptance criteria:**

- [ ] **AC-3.1** The reference of spec 015 (`spec/support/reference.rb`) gets a way to check a flagged board against this rule, given the fleets the resolver turned: it takes those fleets out of the carriers (it does not change which moves go by convoy) and returns the results, with `:disrupted` for each of them. It also builds the read graph of "Which fleets: the loop" from the orders alone, treating every move's success and every convoyed move's route as open (a larger graph than the resolver's), so that AC-3.3 can check a necessary condition. The reference does not find the core itself (see the changelog, v1.2.1)
- [ ] **AC-3.2** Given the twelve DATC fixtures Then the reference's resolution equals each fixture's `after:` and results, so the fixtures, the reference and the resolver agree, each written separately
- [ ] **AC-3.3** Given every seeded small random board that the reference flags (at most 12 moves) Then each fleet the resolver turned carries a convoyed move and is attacked by a move, and, in the read graph built from the orders alone, the route of a convoyed move it carries and the success of a move into it lie on one cycle; and the resolver's outcomes and position equal the reference's results for the board with those fleets carrying nothing. At least 20 such boards exist, counted by the spec. A board where this fails stops the work and is reported to the coordinator, not changed to fit
- [ ] **AC-3.4** Given every flagged small board Then the board with the fleets turned in any round carrying nothing has exactly one consistent result under the reference, and it is the one the resolver gives (so the rule settled the paradox, not just moved it)
- [ ] **AC-3.5** Given the large random boards (13 to 34 units) that are flagged Then the adjudication finishes and the result is valid (every unit once, no unit dislodged by its own power); the same boards with the orders shuffled give the same outcomes and position (flagged or not); and the existing checks of spec 015 for unflagged boards stay as they are
- [ ] **AC-3.6** Given the sweep of spec 015 (10 500 seeded boards, 1 157 of them flagged) Then it is run again with the rule on and the counts are recorded in the spec's changelog (review): how many flagged boards the rule resolved, how many needed a second round, and that none reached the empty-core branch

### Story 4: The records

**As** the next person to read the repository
**I want** each choice written where the contract says
**So that** nothing is decided silently

**Acceptance criteria:**

- [ ] **AC-4.1** `docs/ruleset.md`: the row for 4.A.2 that says "outcomes unspecified until #39" is replaced by the rule, written in our own words, with the cases it settles (the twelve), the five that stay clear, why the other rules were not taken, and that the flag stays `true`. The first 4.A.2 row (no rule when there is no paradox) keeps its list of five cases, and its "for #39" sentence becomes a statement of what was done. The 5.B.9 row that says undecided moves fail is reworded: that is now only the safety net of the rule, and the row points to the 4.A.2 rule
- [ ] **AC-4.2** `docs/interface.md`: "Convoy paradoxes" no longer says outcomes are unspecified; it states the rule's results; `:disrupted` says it is also given to a convoying fleet that the paradox rule turned into a hold, dislodged or not, as one condition; the term "Working convoy route" ("no fleet is dislodged") is widened to match; "DATC scope" no longer lists the pending cases, and says every case of 6.F and 6.G except 6.F.7's retreat step is required; the sentence "The flag is set for each pending case…" is reworded; the `paradox_pos` example shows its results. The version in which it arrives is stated (0.3.0)
- [ ] **AC-4.3** `CHANGELOG.md`: under "Added", the outcomes of a flagged board are specified by Szykman's rule and the twelve cases are fixtures with results (#39); under "Changed", `:disrupted` also means a fleet turned into a hold by the paradox rule. The 0.2.0 entries are not edited
- [ ] **AC-4.4** An Issue with the "Interface change" template is opened for the app side: the one visible change is that `:disrupted` can now appear on a fleet that was not dislodged, and an app that shows `:disrupted` as "dislodged" must read `dislodged` instead. (review: the number goes in the pull request)
- [ ] **AC-4.5** The comments of the resolver and of `lib/trucebearer/adjudicator.rb`, and the notes in the spec files that say "unspecified until #39", say what the code now does
- [ ] **AC-4.6** `git diff --name-only main...HEAD` lists only paths under `adjudicator/`

### Story 5: The runners and the safety net

**As** a maintainer
**I want** the runners to match the fixtures
**So that** the suite says what is encoded

**Acceptance criteria:**

- [ ] **AC-5.1** The loader accepts `paradox: true` with `after:`, refuses it without `after:`, and refuses any other value; a spec shows each
- [ ] **AC-5.2** `Datc::ADJUDICATED` has 138 entries (126 and the twelve), the constant `Datc::PARADOX_PENDING` is removed, a new list `Datc::PARADOX_CASES` names the twelve, and the runners expect 138 fixtures with `after:` and exactly the twelve with `paradox: true`. The checking runner still passes
- [ ] **AC-5.3** The reference runner of #15 keeps its check that each paradox fixture has none or more than one consistent result, and gains the check of AC-3.2
- [ ] **AC-5.4** The two interface examples and every other example of the contract still pass; the `paradox_pos` example now asserts the results. The random-board spec of #15 counts a dislodged carrying fleet from `dislodged`, not from the result `:disrupted`, since a fleet can now be `:disrupted` without being dislodged
- [ ] **AC-5.5** A position of 34 units, with convoys and a paradox in it, adjudicates in under a second
- [ ] **AC-5.6** No seeded random board reaches the empty-core branch of "How it fits the passes": a spec counts how often it is reached, and the count is 0. `Resolver` is private, so the spec observes the branch through the private constant, as other specs of the gem reach private constants. The wording of the branch's test is the one of step 1 (no core fleet that is not already a hold)

## Open Questions

1. **How the loop is found.** The definition above is by what each open decision reads. The resolver finds the loops from the reads of each verdict, so the graph is exactly the formula's. The reference builds a larger graph from the orders alone and checks a necessary condition (AC-3.3). **Resolved at Gate B** (v1.2.1).
2. **Size.** The rule is small (a core step and its helper in the resolver), but there are twelve new fixtures with `after:`, a reference method and a re-run sweep. **Proposal:** one pull request, unless the plan shows more than about 1 200 added lines apart from fixtures; then split at Gate B between the rule with the twelve fixtures and the reference and sweep.

## Notes for the plan

- The route is the only place the rule acts: `Resolver#route` takes the carrying fleets of a move; the core step removes the core fleets from them. Which moves go by convoy, and the matching of convoy orders, stay as the original orders fix them. Nothing in strengths, supports or circular movement changes.
- The residue test of the old code (a move still undecided after both passes) already finds the moment to run the core step. An unsupported convoyed army that cannot win is decided early by its ranges, while its route is still open, so the loop must be found among decisions of both kinds (moves and open routes), not among residue moves alone.
- `convoy_result` becomes: `:unmatched` when no matching move goes by convoy; `:disrupted` when the fleet is dislodged or was turned into a hold; else `:given`.
- A support that matches a unit that stays already matches a convoying fleet, so a fleet turned into a hold needs no new support rule (6.F.18, 6.F.27).
- The reference must not call the resolver and must not copy its method; it may reuse the facts of spec 015's reference (`facts`, `demanded`, `consistent?`), which are already independent of the resolver.
- Fixtures are written by hand from the DATC position and the table above, in our own words, with no DATC text.
