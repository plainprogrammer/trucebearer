# Feature 039: Resolve convoy paradoxes

**Status:** Draft
**Version:** 1.0.0
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #39
**Branch:** `adjudicator/39-convoy-paradoxes`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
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

When the orders hold a convoy paradox, each convoying fleet that is part of the loop is treated as if it had been ordered to hold instead of to convoy. The army it carried then has no route through it and its move fails. Everything else is adjudicated as usual, so the fleet can be attacked, supported and dislodged like any holding fleet.

A convoy order never changes how strong its fleet is: a fleet that convoys already counts as a unit that stays, and a support to hold already matches it. So the only effect of the rule is on routes.

### Which fleets: the loop

The rule applies only to the **paradox core**, so that an unrelated convoy next to a paradox is untouched (DATC 6.F.15, 6.F.26).

After the ranges and circular movement have decided what they can, the moves still undecided are the residue (spec 015). Within it:

1. **A move waits on another** when learning whether the other succeeded could change what decides the first. This happens directly (through strengths), through a support that the other cuts, through a fleet that the other dislodges, and through a route that fleet carries.
2. **A loop** is a set of residue moves that wait on one another all the way round: a group of more than one move in which each can be reached from each, or a move that waits on itself. A move that only waits on a loop, without being in it, is not in the loop.
3. **The core** is made of the loops that contain a convoyed move whose route is open, and, for each, the **core fleets**: the fleets that carry a convoyed move of the loop and that a move of the loop attacks. A fleet that carries a core move but that no move of the loop attacks (the fleets in the Mid-Atlantic Ocean and the Barents Sea of 6.F.28 are examples) is not a core fleet; it keeps its convoy order.

The core fleets are all turned into holds **at once**, so that second-order paradoxes, tied paradoxes and the ring of six (6.F.22 to 6.F.24, 6.F.28) are handled by one step, and two separate loops (6.F.27) by the same one.

### How it fits the passes

The resolver decides moves by ranges and then circular movement, as before. When neither decides anything and moves are still undecided:

1. Find the core. If it is empty, nothing can be decided by this rule. This can't happen by the argument of spec 015 and its sweep; the moves still undecided then fail as in spec 015, so the engine never raises. (A spec shows that no seeded random board reaches this branch, AC-7.4.)
2. Set `paradox` to `true`, turn the core fleets into holds, and go back to deciding. The turned fleets carry no move from now on, so each army they carried whose chains are all broken has a lost route.
3. If a residue appears again, repeat. Every round turns at least one more fleet into a hold, and there are finitely many, so it ends.

### The results

- A **move** whose route is lost has the result `:no_route`, as it does today. A move that goes by land is never affected.
- A **convoy order** of a core fleet has the result `:disrupted`, **whether or not the fleet was dislodged** (approved by the maintainer). A convoy order that is `:disrupted` for this reason has `dislodged: false` when no move dislodged the fleet. Fleets that carry the same move but are not core fleets keep their results (`:given`), as the contract says for other fleets on a route.
- A **support** is `:cut` or `:given` as the decisions say. In particular a support that a convoyed move without a route "attacks" is not cut by it.
- `dislodged`, `by_convoy`, the units, the dislodged units and the standoffs are built from the decisions as for any board. No unit is lost or counted twice.
- `paradox` stays `true`. The outcomes of a flagged board are now **specified**: they are the results above (approved by the maintainer; this is an addition to the contract, not a break).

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
| 6.F.26 | Wales to the Channel; Spain to Brest; Clyde to Wales | the French fleet in the Channel (Wales); the French army in Brest (Spain, by convoy) | Brest to London | the Channel | the Italian and Russian convoys stay `:given` |
| 6.F.27 | Aegean to Ionian | the Italian fleet in the Ionian (Aegean) | London to Belgium; Tunis to Greece | the North Sea (not dislodged); the Ionian | Skagerrak bounces |
| 6.F.28 | Finland to Bothnia; Prussia to the Baltic; Skagerrak to the North Sea; Norway to the Norwegian Sea; Wales to the Channel; Spain to the Mid-Atlantic | the six attacked convoy fleets: Bothnia, the Baltic, the North Sea, the Channel (German), the Norwegian Sea, the Mid-Atlantic (English) | the six convoyed armies | the six attacked fleets | the fleets in the North Atlantic Ocean and the Barents Sea keep `:given` |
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

- [ ] **AC-2.1** Given a board whose residue holds a loop with a convoyed move whose route is open When adjudicated Then `paradox` is `true` and each core fleet's convoy order is `:disrupted`, `dislodged` only when a move dislodged it
- [ ] **AC-2.2** Given a fleet that carries a core move but that no move of the loop attacks (6.F.28: the fleets in the North Atlantic Ocean and the Barents Sea) Then its convoy order stays `:given`
- [ ] **AC-2.3** Given two separate loops on one board (6.F.27) Then both are resolved, in one adjudication
- [ ] **AC-2.4** Given a board that holds a paradox next to independent orders Then the independent orders are adjudicated as if the paradox were absent, and every unit is in the next position once
- [ ] **AC-2.5** Given every board Then `TA.adjudicate` raises nothing and every outcome is a valid `TA::Outcome`, one for each order and one for each implied hold
- [ ] **AC-2.6** Given a board with `paradox: false` Then the rule is never applied: its outcomes are those of #15 (shown by the 126 fixtures of #15 and the five cases of AC-1.3, all unchanged)

### Story 3: The independent check

**As** a maintainer
**I want** the rule checked by something apart from the resolver
**So that** a rare combination can't give a wrong result in a game

**Acceptance criteria:**

- [ ] **AC-3.1** The reference of spec 015 (`spec/support/reference.rb`) gets a way to resolve a flagged board by this rule: it finds the core by its own method, written in the spec support from "Which fleets: the loop" and not copied from the resolver, replaces the core fleets' convoy orders by holds, and returns the results. The method of finding the core is stated in a comment in the reference
- [ ] **AC-3.2** Given the twelve DATC fixtures Then the reference's resolution equals each fixture's `after:` and results, so the fixtures, the reference and the resolver agree, each written separately
- [ ] **AC-3.3** Given every seeded small random board that the reference flags (at most 12 moves) Then the resolver's outcomes and position equal the reference's resolution. At least 20 such boards exist, counted by the spec. A board where they differ stops the work and is reported to the coordinator, not changed to fit
- [ ] **AC-3.4** Given every flagged small board Then the board with the core fleets as holds has exactly one consistent result under the reference, and it is the one the resolver gives (so the rule settled the paradox, not just moved it)
- [ ] **AC-3.5** Given the large random boards (13 to 34 units) that are flagged Then the adjudication finishes and the result is valid (every unit once, no unit dislodged by its own power); and the existing checks of spec 015 for unflagged boards stay as they are
- [ ] **AC-3.6** Given the sweep of spec 015 (10 500 seeded boards, 1 157 of them flagged) Then it is run again with the rule on and the counts are recorded in the spec's changelog (review): how many flagged boards the rule resolved, and that none reached the empty-core branch

### Story 4: The records

**As** the next person to read the repository
**I want** each choice written where the contract says
**So that** nothing is decided silently

**Acceptance criteria:**

- [ ] **AC-4.1** `docs/ruleset.md`: the row for 4.A.2 that says "outcomes unspecified until #39" is replaced by the rule, written in our own words, with the cases it settles (the twelve), the five that stay clear, why the other rules were not taken, and that the flag stays `true`. The first 4.A.2 row (no rule when there is no paradox) keeps its list of five cases, and its "for #39" sentence becomes a statement of what was done. The 5.B.9 row that points to the convoy paradox stays true
- [ ] **AC-4.2** `docs/interface.md`: "Convoy paradoxes" no longer says outcomes are unspecified; it states the rule's results; `:disrupted` says it is also given to a convoying fleet that the paradox rule turned into a hold, dislodged or not; "DATC scope" no longer lists the pending cases, and says every case of 6.F and 6.G except 6.F.7's retreat step is required; the `paradox_pos` example shows its results. The version in which it arrives is stated (0.3.0)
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
- [ ] **AC-5.4** The two interface examples and every other example of the contract still pass; the `paradox_pos` example now asserts the results
- [ ] **AC-5.5** A position of 34 units, with convoys and a paradox in it, adjudicates in under a second
- [ ] **AC-5.6** No seeded random board reaches the empty-core branch of "How it fits the passes" (a spec counts how often it is reached, and the count is 0)

## Open Questions

1. **How the loop is found.** The definition above is by what waits on what. Any method that gives the same loops is allowed, and the reference of AC-3.1 uses its own. If the two cannot be made to agree without widening the rule, stop and ask. **Recommendation:** the plan chooses the method with this in mind, keeping the resolver's method simple and the reference's method brute force.
2. **Size.** The rule is small (a core step and its helper in the resolver), but there are twelve new fixtures with `after:`, a reference method and a re-run sweep. **Proposal:** one pull request, unless the plan shows more than about 1 200 added lines apart from fixtures; then split at Gate B between the rule with the twelve fixtures and the reference and sweep.
## Notes for the plan

- The route is the only place the rule acts: `Resolver#route` takes the carrying fleets of a move; the core step removes the core fleets from them. Nothing in strengths, supports or circular movement changes.
- `convoy_result` becomes: `:unmatched` when no matching move goes by convoy; `:disrupted` when the fleet is dislodged or was turned into a hold; else `:given`.
- A support that matches a unit that stays already matches a convoying fleet, so a fleet turned into a hold needs no new support rule (6.F.18, 6.F.27).
- The reference must not call the resolver and must not copy its method; it may reuse the facts of spec 015's reference (`facts`, `demanded`, `consistent?`), which are already independent of the resolver.
- Fixtures are written by hand from the DATC position and the table above, in our own words, with no DATC text.
