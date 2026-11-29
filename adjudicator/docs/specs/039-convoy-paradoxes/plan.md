# Plan 039: Resolve convoy paradoxes

**Spec:** `spec.md` v1.2.0 (Approved). **Issue:** #39. **Branch:** `adjudicator/39-convoy-paradoxes`.

Test first, with RSpec. Run `bundle exec rspec` from `adjudicator/` (baseline before any change: 2721 examples, 0 failures, 13 pending, about 44 s; the twelve skipped examples go, so the end state has 1 pending). The gem's CI runs only `bundle exec rspec`; there is no linter to run. Never run two test processes at once in the worktree.

## Goal

Make `TA.adjudicate` resolve a convoy paradox by Szykman's rule (fleet-holds, loop only) and give the twelve pending DATC cases fixed results, with the flag still set and the five cases that must stay clear untouched.

## Pre-implementation gates

- **Simplicity.** One component changes: `Resolver`. It gains one set (`@turned`), a read trace, a graph step (`turn_core`) and three small helpers. No new class, no new file in `lib/`, no dependency (the gem has none; `tsort` leaves the default gems in Ruby 4.1 (the repository is on 4.0.10, which already warns), so the loop finder is hand-written, about 20 lines).
- **Anti-abstraction.** No wrapper around `Resolver`. The two readers (`rounds`, `safety_net`) exist only because AC-3.6 and AC-5.6 need to count them; `Resolver` stays `private_constant`.
- **Integration first.** The contract is fixed by the twelve fixtures (Phase 1), written and failing before any resolver code.

## Deviation to settle at Gate B (spec wording, v1.2.1)

Three wording points the plan needs, each already within the spec's intent. They are edited into `spec.md` at the start of Phase 2 once approved (the precedent is spec 015 v1.2.1):

1. **"Reads no other loop" is transitive, and only counts loops that hold a route decision.** A loop is in the core when nothing it reads, directly or through other decisions, lies in a different loop that holds a route decision. A route-less loop (a plain cycle that circular movement leaves) does not delay a paradox. This keeps the core non-empty whenever any loop holds a route decision, so the safety net stays unreachable.
2. **AC-3.1, AC-3.3 and AC-3.4: how the reference checks the rule.** A reference that finds the core itself by a separate method is not worth its risk. The core is defined over what the ranges have already decided (a move decided by strengths is not an open decision), and the reference has no ranges. Brute force over the successes of the moves is cheap (routes follow from which moves succeed), but "which decisions are open" is a matter of how precise the resolver's ranges are, so a numeric finder would disagree for reasons that are not bugs, and a hand-written copy of the resolver's reads would not be independent. So the reference checks **what the rule must achieve**, with the fleets the resolver turned (read from the resolver's `turned_provinces`):
   - with those fleets carrying nothing, the board has **exactly one** consistent result under the reference, and it is the one the resolver gives (results, `dislodged`, `:disrupted` for each turned fleet, and the dislodged units of the position);
   - each turned fleet carries a convoyed move and is attacked by a move (structure);
   - **necessary condition for "loop only"** (catches turning too many fleets): the reference builds the spec's read graph **from the orders alone**, treating every move's success and every convoyed move's route as open (about 35 lines, written from the spec's three read-edges). Every loop of the resolver is a cycle of that larger graph, so for each turned fleet some convoyed move it carries has its route and the success of a move into the fleet on one cycle of it;
   - the original board has none or more than one (the flag, as in #15).
   The twelve hand-derived fixtures, which are independent of both, pin which fleets are the core in the canonical shapes. **Recommendation:** this version. The alternative (a reference that finds the core itself, comparing with the resolver on every board) is a bigger piece with a real risk of disagreeing for reasons that are not bugs; if Gate B prefers it, Phase 3 grows by about 150 lines and the stop-and-ask rule of AC-3.3 applies on every disagreement.
3. **AC-3.5.** The shuffled-orders check of spec 015 (AC-8.6) is extended to flagged boards: same outcomes, not just the same flag (AC-1.2 asks it of the twelve; the random boards get it too).

## File structure

| File | Change |
|---|---|
| `lib/trucebearer/adjudicator/resolver.rb` | read trace, `@turned`, `turn_core`, loop helpers, `convoy_result`, comments |
| `lib/trucebearer/adjudicator.rb` | comment on `adjudicate` (no longer "flagged, not resolved") |
| `spec/support/datc.rb` | loader accepts `paradox: true` with `after:`; constants `ADJUDICATED` (138) and `PARADOX_CASES` (12) |
| `spec/datc/*.yml` (12 files) | the twelve fixtures get `result:`, `dislodged:` and `after:` |
| `spec/datc/datc_loader_spec.rb`, `datc_adjudicate_spec.rb`, `datc_check_spec.rb`, `datc_reference_spec.rb` | runners follow the constants; the pending block goes |
| `spec/support/reference.rb` | `turned:` keyword threaded through `facts`, `consistent?`, `solutions`, `results`; `:disrupted` for a turned fleet |
| `spec/trucebearer/adjudicator/adjudicate_paradox_spec.rb` (new) | the rule's own behavior (AC-2.x, AC-5.5, AC-5.6, AC-3.6 counts) |
| `spec/trucebearer/adjudicator/adjudicate_convoy_random_spec.rb` | flagged boards checked by the reference; shuffles; `carrier_dislodged` counted from `dislodged` |
| `spec/trucebearer/adjudicator/adjudicate_examples_spec.rb`, `adjudicate_convoys_spec.rb` | the `paradox_pos` example asserts results; comment updated |
| `docs/ruleset.md`, `docs/interface.md`, `CHANGELOG.md`, `README.md` | records (Phase 4) |
| `docs/specs/039-convoy-paradoxes/spec.md` | v1.2.1 wording; later the sweep counts |

Nothing outside `adjudicator/` changes (AC-4.6). Size, for Open Question 2: about 450 added lines of code and specs apart from fixtures and docs (resolver about 110, reference about 90, specs about 250), so one pull request.

## Phase 1: The contract: loader, runners and the twelve fixtures

**Implements:** AC-1.1 to AC-1.4, AC-5.1 to AC-5.3. **Satisfies:** the spec's "Fixture format".

### 1.1 Loader spec first (red)

In `spec/datc/datc_loader_spec.rb`, replace the example at line 116 (it asserts that `paradox` with `after` is refused) with:

```ruby
  it "reads a paradox mark with an after, and refuses one without an after or with any value but true (AC-5.1 of spec 039)" do
    paradox_case = with_after(good, "result" => "held").merge("paradox" => true)   # a case with an after:
    expect(parse(paradox_case).paradox).to be(true)
    expect(parse(good).paradox).to be(false)
    [good.merge("paradox" => true), paradox_case.merge("paradox" => false),
     paradox_case.merge("paradox" => "yes"), paradox_case.merge("paradox" => nil)].each do |data|
      expect { parse(data) }.to raise_error(Datc::FormatError, /paradox/)
    end
  end
```

(`good` is a case with no `after:`, as in that file; `good` and `parse` are the helpers already there, and `with_after` is the helper (or inline merge) the current example at line 116 uses to add an `after:` and a `result:` to every order. Step 1.1 starts by reading lines 100 to 135 and adapting to the helper names found there; the assertions above are the contract.)

### 1.2 `spec/support/datc.rb`

- Header comment: a case with `paradox: true` holds a convoy paradox that Szykman's rule resolves (spec 039): it has `after:`, `check:` and `result:` like any adjudicated case, and the flag must be set.
- In `parse`, remove the line that refuses `paradox` with `after`; add

```ruby
    fail!(name, "a case with \"paradox\" needs an \"after\", since its result is fixed") if paradox && !data.key?("after")
```

- Constants:

```ruby
  PARADOX_CASES = ([14, 15, 16, 17, 18, 22, 23, 24, 26, 27, 28].map { |n| "6.F.#{n}" } + %w[6.G.11]).sort.freeze
  ADJUDICATED = (
    (1..12).map { |n| "6.A.#{n}" } +
    [1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 15, 16, 17, 18, 19].map { |n| "6.B.#{n}" } +
    (1..9).map { |n| "6.C.#{n}" } + (1..35).map { |n| "6.D.#{n}" } + (1..15).map { |n| "6.E.#{n}" } +
    (1..30).map { |n| "6.F.#{n}" } + (1..20).map { |n| "6.G.#{n}" }
  ).sort.freeze
```

`PARADOX_PENDING` is removed. `ADJUDICATED` now has 138 entries, so `6.F` is complete (30) and `6.G` is complete (20).

### 1.3 The twelve fixtures

Each of the twelve files keeps its `case`, `summary`, `paradox: true`, `position` and every `order` and `check`, and gains per order `result:` and `dislodged:` (only where true) and a top-level `after:`. They are derived by hand from the table in `spec.md` ("DATC cases"), by one procedure:

1. Each order's `result:` is the table's: a move listed under "Succeeds" is `succeeded`; one under "`:no_route`" is `no_route`; any other move is `bounced`; a convoy order of a core fleet is `disrupted`; a support or convoy not mentioned is `given`.
2. `dislodged: true` on the order of each unit the table lists as dislodged.
3. `after.units` is the position's units with each succeeding move's unit at its destination (a fleet destination has no coast in these cases), minus the dislodged units.
4. `after.dislodged` lists each dislodged unit at its starting province, with `from:` the attacker's province and `by_convoy: true` only for the Spain army in 6.F.26.
5. `after.standoffs` is empty in all twelve (every contested province is occupied).

Worked example, 6.F.14 (the others follow the same steps):

```yaml
case: "6.F.14"
summary: "The simplest paradox: the army's target backs the attack on the fleet that carries it"
paradox: true
position:
  units:
    - {power: england, type: fleet, at: lon}
    - {power: england, type: fleet, at: wal}
    - {power: france, type: army, at: bre}
    - {power: france, type: fleet, at: eng}
orders:
  - order: {type: support_move, power: england, at: lon, from: wal, to: eng}
    check: {legal: true}
    result: given
  - order: {type: move, power: england, at: wal, destination: eng}
    check: {legal: true}
    result: succeeded
  - order: {type: move, power: france, at: bre, destination: lon}
    check: {legal: true}
    result: no_route
  - order: {type: convoy, power: france, at: eng, from: bre, to: lon}
    check: {legal: true}
    result: disrupted
    dislodged: true
after:
  units:
    - {power: england, type: fleet, at: lon}
    - {power: england, type: fleet, at: eng}
    - {power: france, type: army, at: bre}
  dislodged:
    - {power: france, type: fleet, at: eng, from: wal}
```

The twelve outcomes of the table, as the files must say (a convoy order named here is `disrupted`; everything else not named is `given`/`bounced` as above):

| Case | `succeeded` | dislodged units (from) | `no_route` | `disrupted` |
|---|---|---|---|---|
| 6.F.14 | wal-eng | eng (wal) | bre-lon | eng |
| 6.F.15 | wal-eng, naf-wal | eng (wal) | bre-lon | eng |
| 6.F.16 | none | none | bre-lon | eng |
| 6.F.17 | none | none | bre-lon | eng |
| 6.F.18 | none | none | lon-bel | nth |
| 6.F.22 | edi-nth, pic-eng | nth (edi), eng (pic) | bre-lon, nwy-bel | eng, nth |
| 6.F.23 | none | none | bre-lon, nwy-bel | eng, nth |
| 6.F.24 | edi-nth | nth (edi) | bre-lon, nwy-bel | eng, nth |
| 6.F.26 | wal-eng, spa-bre, cly-wal | eng (wal), bre (spa, by convoy) | bre-lon | eng |
| 6.F.27 | aeg-ion | ion (aeg) | lon-bel, tun-gre | nth, ion |
| 6.F.28 | fin-bot, pru-bal, ska-nth, nwy-nwg, wal-eng, spa-mao | bot (fin), bal (pru), nth (ska), eng (wal), nwg (nwy), mao (spa) | the six convoyed armies | bot, bal, nth, eng, nwg, mao |
| 6.G.11 | nth-ska | ska (nth) | swe-nwy | ska |

Notes the table needs: in 6.F.26 the dislodged Brest army still has `result: no_route` on its own move and `dislodged: true`; in 6.F.28 the fleets in the North Atlantic Ocean and the Barents Sea stay `given`; in 6.F.28 the Saint Petersburg fleet is the unit `stp/sc` (its support order says `at: stp`, as in the existing file). A fleet that moves to a sea has no coast.

### 1.4 Runners

- `datc_adjudicate_spec.rb`: header comment; the "has an after" example expects `Datc::ADJUDICATED.size == 138`, `cases.map(&:id).sort == Datc::ADJUDICATED`, `Datc.load_all.reject(&:after)` empty and `Datc.load_all.select(&:paradox).map(&:id) == Datc::PARADOX_CASES`; the "with no paradox" example becomes `expect(adjudication.paradox).to be(kase.paradox)` (title: "gives the position after the moves and the flag of the case"); the shuffle example's `paradox` stays part of its baseline; delete the whole second block (`Datc.load_all.select(&:paradox).each ... skip "paradox resolution: #39"`), which covered the pending cases.
- `datc_check_spec.rb`: `encoded = Datc::ADJUDICATED` (138, which already holds the twelve); header comments.
- `datc_reference_spec.rb`: the paradox branch keeps `expect([0, 2]).to include(solutions.size)` (the original board has none or two results). Phase 3 adds the check of the rule.

### Verify Phase 1

`bundle exec rspec spec/datc` must fail (red) exactly in the twelve fixtures' adjudication examples (results, position and flag differ from today's behavior) and in nothing else; the loader spec passes. Record the failure count in the commit message. Commit: "Fix the results of the twelve convoy paradox cases in fixtures". (A red commit on the branch is deliberate; the pull request's head is green.)

## Phase 2: The rule in the resolver

**Implements:** AC-2.1 to AC-2.6, AC-5.5, AC-5.6. **Satisfies:** "The rule", "Which fleets: the loop", "How it fits the passes", "The results". Tests: Phase 1's twelve fixtures turn green; the rule's own spec is written first (2.1).

### 2.1 The rule's spec first (red)

New `spec/trucebearer/adjudicator/adjudicate_paradox_spec.rb`. It builds boards from the DATC fixtures (`Datc.load_all`) so it needs no new positions:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/datc"
require_relative "../../support/reference"

# Szykman's rule for convoy paradoxes (docs/specs/039-convoy-paradoxes/spec.md).
RSpec.describe "TA.adjudicate: convoy paradoxes" do
  def kase(id) = Datc.load_all.find { |candidate| candidate.id == id }
  def run(kase_or_pair)
    position, orders = kase_or_pair.is_a?(Datc::Case) ? [kase_or_pair.position, kase_or_pair.entries.map(&:order)] : kase_or_pair
    TA.adjudicate(position, orders)
  end

  def resolver_for(position, orders)
    entries = Reference.entries(position, orders)
    TA.const_get(:Resolver).new(position, entries.map(&:order))
  end

  def result_at(adjudication, province)
    adjudication.outcomes.find { |outcome| outcome.order.at == province }
  end

  it "sets the flag, turns the fleet into a hold and gives it :disrupted, dislodged or not (AC-2.1)" do
    survives = run(kase("6.F.16"))
    expect(survives.paradox).to be(true)
    expect([result_at(survives, :eng).result, result_at(survives, :eng).dislodged]).to eq([:disrupted, false])
    dislodged = run(kase("6.F.14"))
    expect([result_at(dislodged, :eng).result, result_at(dislodged, :eng).dislodged]).to eq([:disrupted, true])
  end

  it "keeps the convoy order of a fleet that carries a core move but that no move of the loop attacks (AC-2.2)" do
    result = run(kase("6.F.28"))
    expect(%i[nao bar].map { |province| result_at(result, province).result }).to eq(%i[given given])
    expect(%i[bot bal nth eng nwg mao].map { |province| result_at(result, province).result }).to all(eq(:disrupted))
  end

  it "resolves two separate loops in one adjudication (AC-2.3)" do
    result = run(kase("6.F.27"))
    expect([result_at(result, :nth).result, result_at(result, :nth).dislodged]).to eq([:disrupted, false])
    expect([result_at(result, :ion).result, result_at(result, :ion).dislodged]).to eq([:disrupted, true])
  end

  it "leaves a convoy that is not part of the loop alone (AC-1.5)" do
    result = run(kase("6.F.15"))
    expect(result_at(result, :naf).result).to eq(:succeeded)
    expect(%i[iri mao].map { |province| result_at(result, province).result }).to eq(%i[given given])
  end

  it "gives a paradox the same outcomes as when a disjoint region is adjudicated alone (AC-2.4)" do
    base = kase("6.F.14")
    far = [Board.unit(:austria, :army, "vie"), Board.unit(:austria, :army, "bud"), Board.unit(:russia, :army, "gal"),
           Board.unit(:turkey, :army, "bul")]
    far_orders = [O::Move.new(power: :austria, at: :vie, destination: L.new(province: :tri)),
                  O::SupportMove.new(power: :austria, at: :bud, from: :vie, to: :tri),
                  O::Move.new(power: :russia, at: :gal, destination: L.new(province: :bud)),
                  O::Hold.new(power: :turkey, at: :bul)]
    together = run([Board.position(*base.position.units, *far), base.entries.map(&:order) + far_orders])
    paradox_part = run(base)
    apart = run([Board.position(*far), far_orders])
    key = ->(adjudication, provinces) { adjudication.outcomes.select { |o| provinces.include?(o.order.at) }.map { |o| [o.order, o.result, o.dislodged] } }
    expect(together.paradox).to be(true)
    after = together.position
    expect((after.units + after.dislodged_units.map(&:unit)).map { |unit| [unit.power, unit.type] }.tally)
      .to eq((base.position.units + far).map { |unit| [unit.power, unit.type] }.tally)   # every unit once
    expect(key.call(together, base.position.units.map { _1.location.province })).to eq(key.call(paradox_part, base.position.units.map { _1.location.province }))
    expect(key.call(together, far.map { _1.location.province })).to eq(key.call(apart, far.map { _1.location.province }))
  end

  it "adjudicates a position of 34 units with a paradox and convoys in under a second (AC-5.5)" do
    base = kase("6.F.28")
    extra = [[:italy, :army, "rom"], [:italy, :army, "ven"], [:italy, :fleet, "nap"], [:austria, :army, "vie"],
             [:austria, :army, "bud"], [:austria, :fleet, "tri"], [:turkey, :army, "con"], [:turkey, :fleet, "ank"]]
    units = base.position.units + extra.map { |power, type, at| Board.unit(power, type, at) }
    expect(units.size).to eq(34)
    holds = extra.map { |power, _, at| O::Hold.new(power: power, at: at.to_sym) }
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = run([Board.position(*units), base.entries.map(&:order) + holds])
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 1.0
    expect(result.paradox).to be(true)
  end

  it "reaches the empty-core branch on no seeded board (AC-5.6) and counts the rounds (AC-3.6)" do
    rounds = Hash.new(0)
    boards = Array.new(500) { |i| RandomConvoyBoards.board(Random.new(15_000 + i)) } +
             Array.new(150) { |i| Random.new(34_000 + i).then { |rng| RandomConvoyBoards.board(rng, size: rng.rand(13..34)) } }
    boards.each_with_index do |(position, orders), index|
      resolver = resolver_for(position, orders)
      expect(resolver.safety_net).to be(false), "board #{index}"
      rounds[resolver.rounds] += 1
    end
    puts "rounds of the paradox rule on the seeded boards: #{rounds.sort.to_h}" if ENV["TRUCEBEARER_VERBOSE"]   # recorded in the spec's changelog (Phase 5); no bound is asserted
    expect(rounds.values.sum).to eq(boards.size)
  end
end
```

(Step 2.1 adds `require_relative "../../support/random_convoy_boards"` and checks `Board.unit`, `Board.position` take the arguments used above, as in `spec/support/board.rb`; the far region's province names are checked against the classic map with `TA::Map.classic` while writing. No bound on the number of rounds is asserted: the spec asks for the counts to be recorded, and a legitimate board that needs a fourth round would otherwise fail the suite without breaking a rule.)

Run it: red (no `safety_net`, no `rounds`, results differ). Commit with Phase 1's red state noted.

### 2.2 `resolver.rb`

**(a) Requires, readers, state.** In the class header add

```ruby
      # How many times the core step turned fleets into holds, and whether the safety net below
      # (an empty core) was reached. Both are for the specs (docs/specs/039-convoy-paradoxes/spec.md,
      # AC-3.6 and AC-5.6).
      attr_reader :rounds, :safety_net

      # The provinces of the fleets turned into holds, sorted; for the specs.
      def turned_provinces = @turned.map(&:province).sort
```

and in `initialize`, before `resolve`: `@turned = Set.new`, `@rounds = 0`, `@safety_net = false`, `@reading = nil`.

**(b) The read trace.** Every place the strengths and cuts read another move's decision goes through one method, so the reads of a move's verdict can be listed:

```ruby
      # The decision of another move. While a verdict is being traced, the read is recorded: the
      # loop of the paradox rule is found among what each open decision reads.
      def state_of(move)
        @reading&.add([:move, move])
        @state[move]
      end
```

Replace `@state[...]` by `state_of(...)` in exactly these methods: `hold` (`@state[entry]`), `attack_with_route` (`@state[other]`), `prevent_with_route` (its one `@state[@at[move.destination]]`, in the `case`), and `cut?` (`@state[move]` in `states`). Leave `@state` alone in `dislodged_state`, `waits_on`, `result`, `succeeded?`, `attacker_of` and the passes: those are not part of a verdict.

**(c) Route without the turned fleets, recorded as a read.**

```ruby
      def route(move)
        return :sure unless convoy?(move)

        status = untraced { route_status(move) }
        @reading&.add([:route, move]) if status == :open
        status
      end

      # The fleets turned into holds by the paradox rule carry nothing (spec 039). Which moves go
      # by convoy, and which convoy orders match, are fixed by the orders and do not change.
      def route_status(move)
        fleets = @carriers.fetch(move).reject { |fleet| @turned.include?(fleet) }
        safe = fleets.select { |fleet| dislodged_state(fleet) == false }.to_set(&:province)
        return :sure if Reach.linked?(safe, move.province, move.destination)

        possible = fleets.reject { |fleet| dislodged_state(fleet) == true }.to_set(&:province)
        Reach.linked?(possible, move.province, move.destination) ? :open : :lost
      end

      def untraced
        saved = @reading
        @reading = nil
        yield
      ensure
        @reading = saved
      end
```

(`route_status` is the old body of `route`; only the first line differs.)

**(d) `convoy_result`.**

```ruby
      def convoy_result(entry)
        matched = @by_convoy.any? { |move| move.province == entry.order.from && move.destination == entry.order.to }
        return :unmatched unless matched

        dislodged_state(entry) || @turned.include?(entry) ? :disrupted : :given
      end
```

**(e) The passes.**

```ruby
      def resolve
        until @moves.none? { |move| @state[move].nil? }
          next if decide_pass
          next if circle_pass

          # Nothing more is decided and no circle is left: the orders hold a convoy paradox.
          @paradox = true
          next if turn_core

          fail_residue
        end
      end

      # Only reached if the core holds no fleet that is not already a hold, which the argument of
      # spec 015 and the seeded boards say does not happen. The moves still undecided fail, so
      # the engine never raises.
      def fail_residue
        @safety_net = true
        @moves.each { |move| @state[move] = false if @state[move].nil? }
      end
```

**(f) The core step.** Szykman's rule, in the spec's terms (open decisions are `[:move, m]` for a residue move and `[:route, m]` for a convoyed move whose route is open):

```ruby
      # The paradox rule (docs/specs/039-convoy-paradoxes/spec.md, "The rule"): turn the fleets
      # of the loops into holds, all at once. True when it turned at least one more fleet.
      def turn_core
        graph = open_decisions
        loops = graph_loops(graph)
        fleets = core_loops(graph, loops).flat_map { |loop| core_fleets(loop) }.uniq.reject { |fleet| @turned.include?(fleet) }
        return false if fleets.empty?

        @turned.merge(fleets)
        @rounds += 1
        true
      end

      # {open decision => the open decisions it reads}.
      def open_decisions
        undecided = @moves.select { |move| @state[move].nil? }
        routes = @moves.select { |move| convoy?(move) && route(move) == :open }
        graph = (undecided.map { |move| [:move, move] } + routes.map { |move| [:route, move] }).to_h { |node| [node, []] }
        undecided.each { |move| graph[[:move, move]] = reads_of(move).select { |node| graph.key?(node) } }
        routes.each do |move|
          carriers = @carriers.fetch(move).reject { |fleet| @turned.include?(fleet) }
          into = carriers.flat_map { |fleet| @into[fleet.province] || [] }
          graph[[:route, move]] = into.uniq.map { |attacker| [:move, attacker] }.select { |node| graph.key?(node) }
        end
        graph
      end

      # What the verdict of a move reads: the decisions of other moves and open routes.
      def reads_of(move)
        @reading = Set.new
        verdict(move)
        @reading
      ensure
        @reading = nil
      end

      # The loops: sets of decisions that read one another all the way round (a strongly
      # connected group of more than one, or a decision that reads itself).
      def graph_loops(graph)
        reach = graph.keys.to_h { |node| [node, reachable(graph, [node])] }
        groups = graph.keys.group_by { |node| graph.keys.select { |other| reach[node].include?(other) && reach[other].include?(node) } }
        groups.keys.select { |group| group.size > 1 || graph[group.first].include?(group.first) }
      end

      # Every decision reachable from the start decisions, themselves included.
      def reachable(graph, start)
        seen = Set.new(start)
        stack = start.dup
        until stack.empty?
          graph.fetch(stack.pop).each { |node| stack << node if seen.add?(node) }
        end
        seen
      end

      # The loops that hold a route decision and that read, directly or through other decisions,
      # no other loop that holds one (a loop that waits on another is dealt with in a later round).
      def core_loops(graph, loops)
        holders = loops.select { |loop| loop.any? { |kind, _| kind == :route } }
        holders.reject do |loop|
          (reachable(graph, loop) - loop).any? { |node| holders.any? { |other| !other.equal?(loop) && other.include?(node) } }
        end
      end

      # The fleets that carry a convoyed move whose route is in the loop and that a move of the
      # loop goes into.
      def core_fleets(loop)
        attackers = loop.filter_map { |kind, move| move if kind == :move }
        loop.filter_map { |kind, move| move if kind == :route }.flat_map do |move|
          @carriers.fetch(move).select { |fleet| attackers.any? { |attacker| attacker.destination == fleet.province } }
        end
      end
```

`Resolver` is `Data`-free except `Entry`; `Entry` instances are `Data` and compare by value, so `uniq`, `include?` and `Set` work on them. Two entries are never equal (each holds a different unit province).

**(g) Comments.** Rewrite the class header comment (lines 14 to 18) to say that, when nothing more can be decided, circular movement decides the circles, then the paradox rule turns the fleets of the loops into holds and decision goes on, and that whatever is still undecided after that (it does not happen) fails. In `lib/trucebearer/adjudicator.rb`, the `adjudicate` comment's last sentence becomes: "A convoy paradox is flagged, and resolved by Szykman's rule (docs/ruleset.md, 4.A.2)."

### 2.3 Spec wording v1.2.1

Edit `spec.md` as in "Deviation to settle at Gate B" (after approval), add a changelog row, commit with the code.

### Verify Phase 2

1. `bundle exec rspec spec/datc spec/trucebearer/adjudicator/adjudicate_paradox_spec.rb` is green (the twelve fixtures, AC-1.x, AC-2.x, AC-5.5, AC-5.6).
2. The five clear cases still pass (they are in the same runner), which shows AC-1.3 and AC-2.6.
   Then run the **whole** suite once, `bundle exec rspec`: the random-board specs of #15 (AC-2.6) must be green before Phase 3 changes them.
3. Before continuing, trace 6.F.14 once on paper against the code above: the first pass decides Brest-London false (attack at most 1 against hold 1) and leaves Wales-Channel open; the graph is `[:move, wal-eng] reads [:route, bre-lon]` and `[:route, bre-lon] reads [:move, wal-eng]`; the core fleet is the Channel fleet; after turning it Brest-London's route is lost and Wales-Channel is decided true (attack 2 against 1). The same trace for 6.F.17 (loop of three decisions: the moves `bel-eng` and `bre-lon`, and the route of `bre-lon`) and 6.G.11 (loop `nth-ska`, `swe-nwy`, core fleet Skagerrak) is the first debugging step if either fails.

Commit: "Resolve convoy paradoxes with Szykman's rule in the resolver".

## Phase 3: The independent check

**Implements:** AC-3.1 to AC-3.5 (as worded in v1.2.1), AC-5.3, AC-5.4.

### 3.1 `spec/support/reference.rb`

Thread an optional `turned:` (an array of provinces) through the functions that derive a route, without changing any default:

```ruby
  def facts(entries, success, turned: [])
    ...
      seas = entries.select { |fleet| carries?(fleet, move) && !dislodged[fleet] && !turned.include?(fleet.province) }.map(&:province)
    ...
  end
  def consistent?(entries, success, turned: [])
    facts = facts(entries, success, turned: turned)
    facts[:moves].all? { |move| success[move] == demanded(move, facts, entries) }
  end
  def solutions(entries, turned: [])
    ...select { |success| consistent?(entries, success, turned: turned) }
    ...consistent?(entries, success.merge(circle.to_h { |move| [move, true] }), turned: turned)
  end
  def results(entries, success, turned: [])
    facts = facts(entries, success, turned: turned)
    ...
        when O::Convoy
          if facts[:convoyed].any? { |move| carries?(entry, move) }
            facts[:dislodged][entry] || turned.include?(entry.province) ? :disrupted : :given
```

`Reference.convoy?` stays computed from the original orders (it does not look at `turned`), so a move never changes from convoy to land (the spec's "exact" point). With the default `turned: []` every existing call behaves as before; the existing reference runs of #15 are the proof.

### 3.2 `datc_reference_spec.rb`

For each paradox fixture, in addition to "none or more than one":

```ruby
        it "has exactly one consistent result once the fleets of the rule carry nothing, and it is the fixture's (AC-3.2)" do
          resolver = TA.const_get(:Resolver).new(kase.position, entries.map(&:order))
          turned = resolver.turned_provinces
          expect(turned).not_to be_empty
          once = Reference.solutions(entries, turned: turned)
          expect(once.size).to eq(1)
          wanted = Reference.results(entries, once.first, turned: turned)
          kase.entries.each do |fixture|
            next unless fixture.expected.legal

            entry = entries.find { |candidate| candidate.order == fixture.order }
            expect(wanted.fetch(entry)).to eq([fixture.result, fixture.dislodged]), "order at #{fixture.order.at}"
          end
          recorded = kase.after.dislodged_units.to_h { |lost| [lost.unit.location.province, [lost.attacker_from, lost.by_convoy]] }
          expect(Reference.attackers(entries, once.first)).to eq(recorded)
        end
```

This ties the fixtures (hand-derived), the reference and the resolver together on the twelve cases, apart from each other.

### 3.3 `adjudicate_convoy_random_spec.rb`

- In the example "sets the flag exactly when ...", for a flagged small board (`adjudication.paradox`): take `turned` from `resolver_for` (the helper of 2.1, copied into this spec), require each turned fleet to carry a convoyed move and to be attacked by a move, require `once = Reference.solutions(entries, turned: turned)` to have size 1, require the outcomes (`result`, `dislodged`) of every entry to equal `Reference.results(entries, once.first, turned: turned)`, and require `Reference.attackers(entries, once.first)` to equal the position's dislodged units (`{province => [attacker_from, by_convoy]}`), as `datc_reference_spec.rb` does. Add the cycle condition of 3.4 for each turned fleet. For an unflagged board, as before.
- "holds each hard shape": count `carrier_dislodged` from `o.order.is_a?(O::Convoy) && o.dislodged` (a fleet can now be `:disrupted` without being dislodged); add `counts[:turned] += 1` for flagged small boards and require at least 20 (AC-3.3).
- "sets the flag only where a move goes by convoy" stays.
- The shuffle example: drop `unless adjudication.paradox` so flagged boards must give the same outcomes and position under shuffles (AC-1.2, v1.2.1).

Edit the comment in `adjudicate_convoys_spec.rb` (line 164) to say the paradox's outcomes are now specified and checked by the DATC fixtures; and in `adjudicate_examples_spec.rb` ("flags the convoy paradox of the paradox_pos example") add `expect(result.outcomes.map(&:result)).to eq(%i[succeeded given no_route disrupted])` and `expect(result.outcomes.last.dislodged).to be(true)`.

### 3.4 The necessary condition from the orders alone

In `reference.rb`, add `Reference.read_graph(entries)`, written from the spec's three read-edges and treating every move and every convoyed move's route as open:

```ruby
  # {decision => the decisions it reads}, for every move's success [:move, entry] and every convoyed
  # move's route [:route, entry], from the orders alone (spec 039, "Which fleets: the loop").
  def read_graph(entries)
    at = entries.to_h { |entry| [entry.province, entry] }
    moves = entries.select(&:move?)
    into = moves.group_by(&:destination)
    convoyed = moves.select { |move| convoy?(move, entries) }
    supporters = lambda do |move|
      entries.select { |s| s.order.is_a?(O::SupportMove) && s.order.from == move.province && s.order.to == move.destination }
    end
    hold_supporters = ->(province) { entries.select { |s| s.order.is_a?(O::SupportHold) && s.order.target == province } }
    graph = {}
    moves.each do |move|
      reads = []
      reads << [:route, move] if convoyed.include?(move)
      occupant = at[move.destination]
      reads << [:move, occupant] if occupant&.move?
      rivals = (into[move.destination] || []) - [move]
      helpers = supporters.call(move) + hold_supporters.call(move.destination)
      helpers += supporters.call(occupant) if occupant&.move?
      rivals.each do |rival|
        helpers += supporters.call(rival)
        reads << [:route, rival] if convoyed.include?(rival)
        rival_target = at[rival.destination]
        reads << [:move, rival_target] if rival_target&.move?
      end
      helpers.uniq.each do |support|
        (into[support.province] || []).each do |attacker|
          reads << [:move, attacker]
          reads << [:route, attacker] if convoyed.include?(attacker)
        end
      end
      graph[[:move, move]] = reads.uniq
    end
    convoyed.each do |move|
      fleets = entries.select { |fleet| carries?(fleet, move) }
      graph[[:route, move]] = fleets.flat_map { |fleet| into[fleet.province] || [] }.uniq.map { |attacker| [:move, attacker] }
    end
    graph
  end

  # Is each of these decisions reachable from the other?
  def on_one_cycle?(graph, a, b)
    reach = lambda do |from|
      seen = [from]
      stack = [from]
      until stack.empty?
        (graph[stack.pop] || []).each do |node|
          next if seen.include?(node)

          seen << node
          stack << node
        end
      end
      seen
    end
    reach.call(a).include?(b) && reach.call(b).include?(a)
  end
```

`Entry` values are `Data`, so they compare by value as hash keys. The spec for it (in `adjudicate_convoy_random_spec.rb`, and in the `datc_reference_spec.rb` example of 3.2, as one more `expect` after `expect(turned).not_to be_empty`): for every turned fleet, some convoyed move `M` it carries and some move `B` into its province satisfy `on_one_cycle?(graph, [:route, M], [:move, B])`.

### Verify Phase 3

`bundle exec rspec spec/datc spec/trucebearer/adjudicator` is green. If a flagged random board fails the unique-result check or the reference's results differ from the resolver's, **stop and ask** (it means the rule, as written, does not settle that board; do not change the rule to fit). Commit: "Check the paradox rule against the reference and the random boards".

## Phase 4: Records

**Implements:** AC-4.1 to AC-4.5.

- `docs/ruleset.md`: replace the row "What does the engine do with orders that hold a convoy paradox?" (4.A.2) with:

> | 4.A.2 | What does the engine do with orders that hold a convoy paradox? | It sets `paradox` and settles the paradox with Szykman's rule in its fleet-holds form, applied to the loop only. A loop is a set of undecided decisions that depend on one another round and round, where a convoyed move's route counts as a decision of its own; the fleets of the loops that carry a convoyed move and are attacked by a move of the loop are treated as if they had been ordered to hold, so the armies they carried lose that route and fail, and everything else is adjudicated as usual. Only loops that wait on no other loop are settled in a round; the rest are settled in later rounds. A fleet turned into a hold gets the convoy result `disrupted` whether or not it was dislodged. The flag stays `true`, and every outcome of such a board is specified | The DATC prefers this rule, and every adjudicator written since the DATC uses it. It settles all twelve paradox cases with the results the DATC states: 6.F.14 to 6.F.18, 6.F.22 to 6.F.24, 6.F.26 to 6.F.28 and 6.G.11 (6.G.11 with no fall back to land, see 4.A.3). Not taken: the printed rulebook's reversal rule, which settles only the simple cases and lets the convoyed army dislodge a shielding unit in 6.F.17; the 1982 rule, which would change 6.F.19, 6.F.20, 6.F.21, 6.F.29 and, by our reading, 6.F.25; and the all-hold rule, which already differs at 6.F.14. The maintainer chose this rule for #39 |

  Edit the first 4.A.2 row's last sentence ("For #39: ... A paradox rule added in #39 must keep all five clear") to the past tense: "The paradox rule of #39 (the next row) is only reached when the flag is set, so these five are unchanged." Edit the 5.B.9 row "What if moves are still undecided when no rule applies?": "They are a convoy paradox: the rule of 4.A.2 settles them. Only if that rule finds nothing to settle (it does not happen, which seeded random boards check) do the moves still undecided fail".
- `docs/interface.md`: line 833 `:disrupted`: "this convoying fleet was dislodged, or the paradox rule of a convoy paradox set it aside (`dislodged` tells which). Other fleets on the same route are not marked." Term "Working convoy route": add "(and, when the orders hold a convoy paradox, none that the paradox rule below set aside)". Section "Convoy paradoxes": replace the second and third paragraphs with the rule in the spec's words (flag unchanged, fleets of the loop treated as holds, results specified, 0.3.0), mark "Arrives in 0.3.0"; in the example, replace the comment lines with `result.outcomes.map(&:result) # => [:succeeded, :given, :no_route, :disrupted]` and `result.outcomes.last.dislodged # => true`. "DATC scope": remove the bullet about the paradox cases and the closing sentence about the five; say every case of 6.F and 6.G except the retreat step of 6.F.7 is required.
- `docs/interface.md` "Releases" table (lines 20 to 33): add a row "Convoy paradoxes: outcomes specified | 0.3.0" (no paradox row exists there today).
- `README.md` status line (it describes 0.2.0, so it stays true): "...Convoy paradoxes are flagged but not settled; settling them (Szykman's rule), retreats and adjustments come in 0.3." The line already says almost this; only the clause about paradoxes names the rule.
- `CHANGELOG.md` under "Unreleased": **Added** "Convoy paradoxes are settled by Szykman's rule (fleet-holds, loop only): the outcomes and the next position of a flagged board are specified, and the twelve paradox cases of 6.F and 6.G are fixtures with results (138 adjudicated fixtures in all). (#39)"; **Changed** "`:disrupted` also means a convoying fleet that the paradox rule set aside, dislodged or not; read `dislodged` to tell a dislodged fleet. (#39)".
- Check comments: `grep -rn "#39" lib spec` shows only comments that say what the code does now; fix any "unspecified until #39" left.

Verify: `grep -rn "unspecified until" lib spec docs/interface.md docs/ruleset.md README.md` is empty (the old specs 005, 015 and this spec keep their history); `git diff --name-only main...HEAD` lists only paths under `adjudicator/` (AC-4.6). Commit: "Record the convoy paradox rule in the ruleset, the interface and the changelog".

## Phase 5: The sweep, the Issue and the pull request

**Implements:** AC-3.6, AC-4.4.

1. Run once, outside the suite, the sweep of spec 015 (10 500 seeded boards: the 500 and 10 000 on five other seeds) with a throwaway script in the scratchpad (not committed) that builds each board as `adjudicate_convoy_random_spec.rb` does, builds the resolver as in 2.1, and prints: boards flagged, boards that needed 1, 2, 3 rounds, boards that reached the safety net, boards where the unique-result check of 3.3 failed. If the safety net is reached or a check fails: stop and ask. Record the counts in the spec changelog (v1.2.2) as AC-3.6 asks.
2. `bundle exec rspec`: green; counts in the report.
3. Implementation review by an Opus subagent (read-only), findings recorded in the pull request.
4. `sdd-superpowers:session-wrap`; commit only memory a fresh session could not rediscover, inside `adjudicator/`.
5. Open the Interface-change Issue (template `.github/ISSUE_TEMPLATE/interface-change.md`, label `web`) for `:disrupted`, limited to that change (the coordinator's instruction; #36 opens its own for retreats), then push with the https command the coordinator gave, merging `main` first (fetched over https) if it moved.
6. Draft pull request following `.github/pull_request_template.md`, "Closes #39", Gate/CI as in the brief.

## Self-review

- **Spec coverage:** AC-1.1 to 1.4 (Phase 1 and its runner), 1.5 (2.1), 2.1 to 2.6 (2.1, Phase 1 five cases), 3.1 to 3.6 (Phase 3 and 5; AC-3.1 and 3.3 as reworded in v1.2.1), 4.1 to 4.6 (Phase 4, Phase 5 step 5), 5.1 to 5.6 (1.1, 1.2, 1.4, 3.2, 2.1). No gaps; AC-3.1's separate core finder is the one deviation, put to Gate B.
- **Placeholders:** none; the twelve fixtures are written by the stated procedure from the table, the worked example is complete, and the table fixes every value.
- **Type consistency:** `turned_provinces`, `rounds`, `safety_net`, `state_of`, `route_status`, `untraced`, `turn_core`, `open_decisions`, `reads_of`, `graph_loops`, `reachable`, `core_loops`, `core_fleets` are each defined once and used with the same names; the reference's `turned:` keyword takes provinces everywhere, and the resolver's `@turned` holds entries (converted by `turned_provinces`).
- **Risks:** (R1) the graph is built from the verdict's reads, so a read missed by a `state_of` replacement would drop an edge; step 2.2(b) names the four methods and the twelve fixtures cover each shape. (R2) Hash-keyed graph nodes use `Entry` values (`Data`); equality by value is what we want. (R3) The performance of `graph_loops` is O(n^2) in the number of open decisions, at most about 60; the 34-unit spec checks it.
