# How the engine decides

This page describes the algorithm behind `TA.adjudicate`, `TA.check`, `TA.legal_orders` and `TA.retreat_options`: what is built, and why. It is for a person changing the engine. What callers may rely on is in [`interface.md`](interface.md), and each choice the DATC leaves open is in [`ruleset.md`](ruleset.md). Everything here is internal and may change in any release, as long as those two documents still hold. Whether Kruijswijk's approach stays the engine's method is a decision recorded in the repository's `docs/architecture.md`, not here.

The method is the decision-based resolution of Kruijswijk's "The Math of Adjudication", written for this gem from the paper's ideas and not from any other engine's code. Section numbers below are DATC v3.4's.

## One board question, one place

The engine asks the same few questions of a board in many places, so each is answered once and shared:

- **`Reach`** (`reach.rb`) answers where a unit can step, which coasts of a province a fleet can enter from the coast it stands on, whether a convoy chain joins two coastal provinces, and whether a fleet belongs to a minimal chain. It is worked out once from the map when the file loads, so the map data stays the only place adjacency is written.
- **`Check.reason_for`** decides whether an order is legal. `TA.check`, `TA.legal_orders` and `TA.adjudicate` all call it, so a rule of checking is never written a second time and the three can't disagree. An order that gives a reason is void.
- **`Retreats.options`** is the only place the retreat rule lives. Checking judges a retreat with it, the legal orders are a `Disband` and one `Retreat` per option, and adjudication resolves with the same call.
- **`Adjustments`** holds the counts, the capture of centers after a fall, and the legal builds. Adjudicating an adjustment phase judges each order alone with `Check.reason_for`, then carries the legal ones out in the order given while the power's allowance lasts; the later legal ones are `:ignored`, and a build or a disband never uses a place that an earlier carried-out order used.

## Which orders a unit follows

Orders are sorted out one unit at a time before anything is decided:

1. Three things raise `TA::InvalidInput`, tried in this order: an argument of the wrong class, a position in the wrong phase, and one power giving two orders that name the same province in `at` (4.D.3), whether or not a unit stands there. Nothing else raises, and a rule failure never does.
2. An order is **void** when `Check.reason_for` gives a reason: it failed checking, its power doesn't own the unit, or no unit stands there.
3. A unit **follows** its owner's legal order, or an **implied hold** when its owner gave none. Orders from two powers for one unit never raise: the owner's order stands and the other is void.

## The movement conditions

Every decision (does this move succeed, is this support cut, is this unit dislodged) is true or false, and never changes once made. These are the DATC's section 5 equations in the gem's words.

- **Moves.** A unit moves when it follows a `Move` or a `MoveViaConvoy`, whether or not the move works. A unit that follows anything else stays, and so does one whose move fails.
- **Matching.** A support to hold matches a unit that doesn't move. A support to move matches a move with the same origin and destination province, ignoring coasts and whether the move is plain or via convoy. An unmatched support adds nothing.
- **Head-to-head.** Two units moving into each other's provinces, neither by convoy, fight head to head. A move loses its battle when the opposing move succeeds. A move that fails while the other also fails, or that a third unit stopped, has not lost.
- **Strengths**, for a move into province P:
  - *Attack strength* is 0 when the move has no route. When the unit in P leaves by a successful move (and isn't this move's head-to-head opponent), it is 1 plus all given supports. When the unit in P stays, or is the opponent, it is 0 if that unit has the mover's own power (no self-dislodgement) and otherwise 1 plus the given supports that come from powers other than that unit's owner (a power can't help dislodge its own unit). When P is empty it is 1 plus all given supports.
  - *Prevent strength* is 0 when the move has no route or has lost its head-to-head battle, and otherwise 1 plus all its given supports, whatever their power.
  - *Defend strength*, used only against the unit it faces head to head, is 1 plus all its given supports.
  - A province's *hold strength* is 0 when it is empty or its unit's move succeeds, 1 when its unit's move fails, and otherwise 1 plus the given supports to hold.
- **A move succeeds** when its attack strength beats the hold strength of P (in a head-to-head battle, the opponent's defend strength) and beats the prevent strength of every other move into P.
- **A support is cut** when a unit of another power moves into the supporter's province with a route, unless the supported move goes to the province that unit comes from. It is also cut when the supporter is dislodged, even by that unit. A cut support is not given.
- **A unit is dislodged** when it stays and another unit's move into its province succeeds. That unit is its attacker. A dislodged unit is listed in `dislodged_units` and not in `units`.
- **Circular movement.** Units moving in a circle of three or more, each into the province the next leaves, all succeed when nothing else stops one of them, and none of them is a paradox (5.B.9, 6.C.1 to 6.C.3). A circle of two plain moves is a head-to-head battle and is decided by strength. A swap in which one army goes by convoy is circular movement, because a convoyed move is never a head-to-head battle.

## How the conditions are resolved

Every decision starts unresolved. Each strength is kept as a range, from the least to the most it can still turn out to be given what is already decided, and a decision is made as soon as its range settles it, whatever else is unresolved. That repeats until nothing more can be decided. If moves remain, they depend on one another in circles: circular movement decides the circles whose routes are all sure, and the loop runs again. Whatever remains after that is the **residue**, and it is a convoy paradox (below). When nothing is undecided, every outcome, the next position and the standoffs are read from the decisions. The result never depends on the order of the orders.

**Standoffs.** `standoffs` lists every province that, after the moves, holds no unit and that at least two moves into it entered on equal terms: each had a route, neither lost a head-to-head battle, and they shared the greatest prevent strength. A province that was entered, one whose own unit stays, and one whose attackers were stopped by a stronger unit or a lost head-to-head battle are not standoffs. The retreat phase needs this (6.H.6, 6.H.9, 6.H.17), and the DATC has no definition in these words, so `ruleset.md` records it.

## Convoys

Which moves go by convoy is fixed by the orders alone, before anything is decided, and never changes: a move to a province the army can't reach by land, a `MoveViaConvoy`, or a plain `Move` to a province it can reach by land when a fleet of the army's own power gives a matching `Convoy` order that passes checking. A move that goes by convoy never falls back to land (6.G.8, 6.G.11, 6.G.20).

- **The route.** The fleets that carry a move are the fleets whose followed order is a `Convoy` that matches it, of any power; the fleet that showed the intent need not be among those on the route (6.G.6). A route is a convoy chain made only of carrying fleets. The move has a route when some route has no dislodged fleet, so only breaking every route takes the route away (4.A.1).
- **Sure, lost, open.** While some fleets' dislodgement is undecided, a route is *sure* (some route has only fleets that surely aren't dislodged), *lost* (every route has a fleet that surely is, or there is no route) or *open*. An open route widens the ranges of the strengths that depend on it.
- **What a route changes.** A move that goes by convoy is never a head-to-head battle, whichever way the unit it faces goes (so two units may swap by convoy, 6.G.1, 6.G.5, 6.G.9, 6.G.12). Its attack and prevent strengths are 0 without a route, and it cuts a support only with a route. It attacks from the army's own province, not from the sea (4.A.4, 6.G.13, 6.F.30), so a unit it dislodges has that province as `attacker_from` and `by_convoy` true (4.A.5).
- **Results.** A move whose route is lost is `:no_route`. A convoy order is `:unmatched` when no matching move goes by convoy, otherwise `:disrupted` when its own fleet is dislodged (or set aside by the paradox rule), otherwise `:given`. It never depends on whether the army got across. Other fleets of the same route are not marked.
- **Circles with convoys.** A circle in which every move has a sure route is circular movement. A circle with a lost route fails (6.C.5), and one whose move a third unit stopped fails too (6.C.7). A circle with an open route is not circular movement and stays in the residue.

## Convoy paradoxes

When the ranges and circular movement decide nothing more and moves are still undecided, the orders hold a convoy paradox, and `paradox` is set. The argument: what is left holds at least one loop, a move whose success turns on a route that turns on a fleet's dislodgement that turns, through a cut support, on the same move. Round such a loop each decision takes the value of the next or its opposite, so an even number of reversals gives two consistent results and an odd number gives none, and a loop never gives exactly one. That matches the definition of a paradox in `interface.md` ("none or more than one"). The argument is not machine-checked: the independent reference in the specs counts the consistent results of every small random board and the flag must agree with it (see [`testing.md`](testing.md)).

The rule that settles it is Szykman's, in its fleet-holds form (`ruleset.md`, 4.A.2): **each convoying fleet of the loop is treated as if it had been ordered to hold.** The army it carried then has no route through it, and its move fails if every route goes through such fleets. A convoy order never changes how strong its fleet is (a convoying fleet already counts as a unit that stays), so the only effect is on routes. Which moves go by convoy and which convoy orders match which moves stay as the original orders fixed them, which is what keeps 6.G.11 from falling back to land.

**Which fleets: the loop.** Only the loop's fleets are turned, so an unrelated convoy next to a paradox is untouched (6.F.15, 6.F.26). The loop is found among the *open decisions*: the success of each residue move, and the route of each convoyed move whose route is still open, *whether or not the move itself is already decided* (a convoyed army that can't win still cuts a support while it has a route, as in 6.F.14). One open decision *reads* another when the other appears in the formula that decides it, which keeps two independent implementations building the same graph:

1. a move's success reads another residue move's success when learning it could change a strength, a cut (by dislodging a supporter) or the unit in the first move's destination;
2. a move's success reads a convoyed move's route when that route could change it: the convoyed move is the move itself, a rival into the same destination, or a move into the province of a supporter the first move counts;
3. a convoyed move's route reads a residue move's success when that move goes into the province of a fleet that carries the convoyed move.

A **loop** is a set of open decisions that read one another all the way round (a group of more than one, each reachable from each, or a decision that reads itself). A decision that only reads a loop is not in it. The **core** is the loops that contain a route decision and read no other loop that holds one. The **core fleets** of a loop are the fleets that carry a convoyed move whose route is in the loop and that a move of the loop goes into; a fleet that carries a core move but that no move of the loop attacks keeps its convoy order (the unattacked fleets of the ring in 6.F.28).

**The rounds.** Find the core, turn all its core fleets into holds at once (so second-order, tied and ring paradoxes, 6.F.22 to 6.F.24 and 6.F.28, and two separate loops, 6.F.27, take one step), and go back to deciding. A turned fleet carries no move from then on. If a residue appears again, repeat. Each round turns at least one fleet that wasn't a hold, and there are finitely many fleets, so it ends. If a round finds no fleet to turn, which the sweep says never happens, the moves still undecided fail so the engine never raises.

**Results of a flagged board.** A move with a lost route is `:no_route`. The convoy order of a core fleet is `:disrupted` whether or not the fleet was dislodged, and its `dislodged` flag is true only when a move dislodged it; a fleet of the same route that isn't a core fleet keeps `:given`, or `:disrupted` when a move dislodged it. A support is `:cut` or `:given` as the decisions say, so a support attacked by a convoyed move with no route is not cut by it. `paradox` stays true. For a board with `paradox` false the rule is never reached, which keeps 6.F.19, 6.F.20, 6.F.21, 6.F.25 and 6.F.29 as they are. The rule was chosen over the printed rulebook's rule (no answer for the betrayal, second-order and ring cases), the 1982 rule (it changes the five cases just named) and the all-hold rule (it fails the whole loop and never dislodges the fleet, so it differs already at 6.F.14).

## Legal orders

A unit has 11,482 order values to choose from (a hold, a move to each of 81 locations, a move via convoy and a support to hold for each of 75 provinces, and a support to move and a convoy for each of 75 × 75 pairs), so `TA.legal_orders` can't try them all on every call. Filtering every candidate through `TA.check` takes 1.1 s for the starting position, and writing each rule again as a generator would let the two drift. So the generator **narrows, then checks**: it builds only candidates that could possibly be legal and keeps those `Check.reason_for` accepts. It may drop a candidate only by these four necessary conditions, each of which `Check` applies anyway:

1. A move goes only to a location the unit reaches in one step, or, for an army on a coastal province, to any coastal province (a chain is then possible), since every convoy chain joins two coastal provinces.
2. A move via convoy is for an army, and only to a province it reaches by land.
3. A support to hold is only for a province that holds a unit; a support to move is only from a province that holds a unit and to a province the supporter reaches in one step.
4. A convoy is only for a fleet in a sea province, from a province that holds an army, to a coastal province.

Nothing is listed without a call to `Check.reason_for`, so the list agrees with checking by construction in one direction. A narrowing that is too tight would silently drop a legal order, which is what the agreement spec exists to catch (see [`testing.md`](testing.md)). Adding or changing a narrowing is a change to this page, and that spec has to keep passing. The generator adds nothing to the rules: it only chooses which orders are worth asking `Check` about.
