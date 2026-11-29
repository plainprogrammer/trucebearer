# Implementation Plan: Adjudicate retreat phases

**Spec:** adjudicator/docs/specs/036-retreats/spec.md (v1.1.1, Approved)
**Decisions:** none in `docs/adr/`. The recorded decisions are `docs/architecture.md`, the contract in `adjudicator/docs/interface.md`, and D1 to D10 of the spec, approved at Gate A.
**Created:** 2026-11-29

## Global Constraints

- **Read `spec.md` in full before starting any phase.** Where a phase cites an AC or FR, the spec's wording is what the code must satisfy.
- Change files in `adjudicator/` only. The spec and this plan ship in the same pull request. The one thing done outside `adjudicator/` is opening the "Interface change" Issue (Phase 7 Step 4).
- **Never edit `lib/trucebearer/adjudicator/resolver.rb`**, or any movement logic beyond the named edits to `check.rb` and `adjudicate.rb`: the #39 worker edits the resolver and `docs/ruleset.md` in parallel. Keep to new files where possible, and expect to merge `main` when #39 lands.
- Never give anything a name that contains or echoes the game's trademarked name or its three-letter prefix: files, classes, methods, specs, comments, fixtures, commit messages.
- No copied rules text and no DATC prose. Fixtures and specs cite case numbers only, and say what happens in our own words. Never quote `docs/reference/datc-v3.4.html`.
- No new dependency; standard library only. The gem has **no linter** (no `.rubocop.yml`, none in the `Gemfile`), and CI runs `bundle exec rspec` alone, so rspec is the only check. The pull request says so.
- **Test first.** Each phase writes its specs, runs them, and sees them fail for the right reason before it writes any code. Phase 1 Step 1 commits the first spec alone, red, as the first code commit.
- Run every command from `adjudicator/`. Spec files begin with `# frozen_string_literal: true`, `require "trucebearer/adjudicator"` and the support requires they use. `.rspec` already loads `spec_helper`. Code files begin with `# frozen_string_literal: true`.
- `TA`, `L` and `O` stand for `Trucebearer::Adjudicator`, `TA::Location` and `TA::Order`, as in `interface.md` and `spec/support/board.rb`.
- Commit messages are plain imperative sentences, one commit per phase (plus the red first commit), each ending with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. One git operation per shell call. A phase is committed only when its own specs pass and the whole suite is green, except the red first commit. Push only at the end (over https, as Phase 7 Step 4 says), so CI never sees a red commit.
- Never run two rspec processes at once in this worktree.
- **Where an existing spec must change, the plan names it.** The expected list is: `outcome_spec.rb:39-43` (ten results, and the `interface.md` line it compares with; Phase 1), `legal_orders_spec.rb:221-231` (the public surface pin: `retreat_options` and the two new private constants; Phases 1 and 4), `check_reasons_spec.rb`, `check_result_spec.rb:40-47` and `adjudicate_input_spec.rb:96` (twenty reasons; Phase 2), and `adjudicate_input_spec.rb:14` and `:32` plus `adjudicate_examples_spec.rb:50-55` (a retreat position no longer raises; Phase 4). Any other existing spec that fails is a bug in the change: stop and fix the code, not the spec.

## Goal

A dislodged unit has retreat options, legal orders and checkable orders, and a retreat phase can be resolved: `TA.retreat_options`, `TA.check`, `TA.legal_orders` and `TA.adjudicate` work on a retreat-phase position exactly as `spec.md` and the new `## Retreats` section of `interface.md` say. Every DATC 6.H case (and the retreat step of 6.F.7) is a fixture that runs from the movement phase and passes. Random retreat phases agree with an independent reference. Every example in the contract runs as a spec.

---

## Pre-implementation gates

- **Simplicity (≤3 components):** two new library files. `retreats.rb` (`Retreats`, internal): the one place the retreat rule lives (the destination reasons, the options, and the legal-order list). `adjudicate_retreat.rb` (`AdjudicateRetreat`, internal): resolving the phase. The order classes `Retreat` and `Disband` go into the existing `order.rb` (two lines). `Check`, `LegalOrders`, `Adjudicate`, `Outcome` and `CheckResult` get small edits; `Reach` is reused as it stands.
- **Anti-abstraction:** plain modules of functions, `private_constant` like `Check` and `Reach`. The new orders are the existing `Data` classes built by `Order.define`. The coast rule is extracted from `Check.move` into one function (`Check.coast_reason`) that both moves and retreats call; nothing else is wrapped.
- **Integration-first:** the contract is `docs/interface.md`. The first spec is its first retreat example (Phase 1, Step 1). The examples spec (Phase 7) runs every example under `## Retreats`.

## Decisions the plan settles (spec left them open)

| Decision | Choice | Spec |
|---|---|---|
| Where the rule lives | `Retreats.destination_reason(position, entry, destination)` decides every retreat. `Retreats.options` filters the unit's one-step candidates through it, `Retreats.reason` (the check) calls it, and `Retreats.legal_orders` is a `Disband` plus a `Retreat` for each option. So checking, options and the list can't disagree | D8, FR-2, FR-3 |
| Candidates | A unit's one-step places from `Reach::ARMY_STEPS` and `Reach::FLEET_STEPS` (a necessary condition: rule step 2), sorted by province then coast by `to_s`, each a `TA::Location`. Nothing else narrows them; `destination_reason` decides each | FR-2 |
| Dispatch | `Check.reason_for` hands `Retreat` and `Disband` orders to `Retreats.reason`, which returns `:wrong_phase` first unless the position is a retreat phase. A movement order still gets `:wrong_phase` unless the position is a movement phase. `LegalOrders.call` hands a retreat position to `Retreats.legal_orders`. `Adjudicate.call` builds a retreat position with `AdjudicateRetreat.build` | D1 |
| Order classes accepted | `Check::ORDERS` lists all eight. `Check.call`, `Adjudicate.call` and `Outcome` say "eight order classes" in their messages | D10 |
| Unit lookup | A dislodged unit is found by its `at` province among `position.dislodged_units` (in `Check`), or by `unit == entry.unit` (in `retreat_options` and `legal_orders`, where the caller passes a `TA::Unit`) | AC-2.6 |
| Result symbols | `Outcome::RESULTS` gets `:disbanded` last; `ALLOWED` gets `Retreat => %i[void bounced succeeded]` and `Disband => %i[void disbanded]` | D3 |
| New reasons | `CheckResult::REASONS` gets `:attacker_province, :occupied, :standoff` last, in the order of the interface table | D4 |
| Implied outcomes | `Outcome.check_combination!` accepts an implied `Hold` with `:held` or an implied `Disband` with `:disbanded`, and refuses `dislodged: true` on a `Retreat` or `Disband`. `Adjudication.check_list!` needs no change (it already sorts implied outcomes by province of `order.at`); a spec pins that | AC-8.2, AC-8.5 |
| Conflicts | `AdjudicateRetreat` groups the *legal* `Retreat` orders by `destination.province`; a group of two or more is bounced, a group of one succeeds | D7 |
| Fixtures | `spec/datc/retreat/<id>.yml` (a subfolder, so the movement loader's non-recursive `Dir[]` never sees them), read by a new `spec/support/datc_retreat.rb` that reuses `Datc`'s builders and doesn't edit `spec/support/datc.rb` | AC-6.1 |
| Sample retreat positions | `spec/support/retreat_boards.rb` builds retreat positions from seeded `RandomBoards` and `RandomConvoyBoards`, with random retreat orders, for the agreement spec (Story 4) and the reference spec (Story 7) | AC-4.1, AC-7.1 |
| Reference | `spec/support/retreat_reference.rb` decides a retreat phase from the rule using only `Map#adjacent?` and the position, never `TA.check`, `Retreats` or `TA.retreat_options` | AC-7.1 |
| Spec time | The random specs are sized to add under 10 s in all; the plan measures and the pull request states it | NFR |

## Files

| File | Change | Responsibility |
|---|---|---|
| `lib/trucebearer/adjudicator/order.rb` | edit | Add `Retreat` and `Disband`; update comments |
| `lib/trucebearer/adjudicator/outcome.rb` | edit | `:disbanded`, the two new classes' results, the implied-outcome and dislodged rules |
| `lib/trucebearer/adjudicator/check_result.rb` | edit | Three new reasons |
| `lib/trucebearer/adjudicator/retreats.rb` | create | Internal: the retreat rule, options, legal orders |
| `lib/trucebearer/adjudicator/check.rb` | edit | Eight orders; hand retreat orders to `Retreats`; extract `coast_reason` |
| `lib/trucebearer/adjudicator/legal_orders.rb` | edit | Hand a retreat position to `Retreats` |
| `lib/trucebearer/adjudicator/adjudicate_retreat.rb` | create | Internal: resolve a retreat phase |
| `lib/trucebearer/adjudicator/adjudicate.rb` | edit | Eight orders, retreat phase dispatch, error message |
| `lib/trucebearer/adjudicator.rb` | edit | Require the new files; define `TA.retreat_options`; update comments |
| `spec/support/retreating.rb` | create | Builders for hand-made retreat positions and orders |
| `spec/support/retreat_boards.rb` | create | Seeded retreat positions with random orders |
| `spec/support/retreat_reference.rb` | create | The independent reference |
| `spec/support/datc_retreat.rb` | create | The retreat fixture loader |
| `spec/datc/retreat/*.yml` | create | 18 fixtures: `6.H.1` to `6.H.17` and `6.F.7` |
| `spec/datc/datc_retreat_spec.rb`, `datc_retreat_loader_spec.rb` | create | Story 6 |
| `spec/trucebearer/adjudicator/retreat_options_spec.rb` | create | Stories 1, 2 |
| `spec/trucebearer/adjudicator/check_retreat_spec.rb` | create | Story 3 |
| `spec/trucebearer/adjudicator/legal_orders_retreat_spec.rb` | create | Story 4 |
| `spec/trucebearer/adjudicator/adjudicate_retreat_spec.rb` | create | Story 5 |
| `spec/trucebearer/adjudicator/retreat_random_spec.rb` | create | Story 7 |
| `spec/trucebearer/adjudicator/retreat_values_spec.rb` | create | Story 8 (orders, outcomes, adjudication) |
| `spec/trucebearer/adjudicator/retreat_examples_spec.rb` | create | AC-9.1 |
| `spec/trucebearer/adjudicator/outcome_spec.rb`, `legal_orders_spec.rb`, `check_reasons_spec.rb`, `check_result_spec.rb`, `adjudicate_input_spec.rb`, `adjudicate_examples_spec.rb`, `interface_examples_spec.rb` | edit | The named existing expectations (see Global Constraints) |
| `docs/interface.md`, `docs/ruleset.md`, `CHANGELOG.md` | edit | Story 9 |
| `docs/specs/036-retreats/{spec,plan}.md` | create | This feature's spec and plan |

---

## Phase 1: The first spec, the value objects and the options

**Implements:** FR-1, FR-2, FR-5 (orders and outcomes). **Satisfies:** AC-1.1, AC-2.1 to AC-2.7, AC-8.1, AC-8.2.

**Goal:** `Order::Retreat` and `Order::Disband` exist; `TA.retreat_options` gives the right locations for every rule of the retreat.

### Step 1: The first spec, red, committed alone

Create `spec/support/retreating.rb` (builders reused by every later retreat spec) and the first spec.

```ruby
# frozen_string_literal: true

require_relative "board"
require_relative "adjudicating"

# Builders for the retreat specs: a retreat-phase position made by hand, and its orders.
module Retreating
  module_function

  # A dislodged unit: dislodged_unit(:italy, :army, "mar", :gas) is Italy's army in Marseilles,
  # dislodged by an attack from Gascony.
  def dislodged_unit(power, type, at, from, by_convoy: false)
    TA::DislodgedUnit.new(unit: Board.unit(power, type, at), attacker_from: from, by_convoy: by_convoy)
  end

  # A fall 1901 retreat position holding only these units.
  def retreat_position(units:, dislodged:, standoffs: [])
    TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: units, ownership: {},
                     dislodged_units: dislodged, standoffs: standoffs)
  end

  def rt(power, at, to) = O::Retreat.new(power: power, at: at, destination: Board.loc(to))
  def db(power, at) = O::Disband.new(power: power, at: at)
  def locations(*texts) = texts.map { |text| Board.loc(text) }
end

RSpec.configure { |config| config.include Retreating }
```

`spec/trucebearer/adjudicator/retreat_options_spec.rb`, holding only the contract's first retreat example (AC-1.1), built from the movement phase of DATC 6.H.11 through `TA.adjudicate`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# TA.retreat_options: where a dislodged unit may retreat (Stories 1 and 2 of spec 036).
# The first example of docs/interface.md `## Retreats` is the first spec of the feature.
RSpec.describe "TA.retreat_options" do
  # The movement phase of 6.H.11: France's army in Gascony takes Marseilles by convoy.
  let(:after_movement) do
    units = [u(:france, :army, "gas"), u(:france, :army, "bur"), u(:france, :fleet, "mao"),
             u(:france, :fleet, "wes"), u(:france, :fleet, "gol"), u(:italy, :army, "mar")]
    orders = [mvc(:france, :gas, :mar), sm(:france, :bur, :gas, :mar), cv(:france, :mao, :gas, :mar),
              cv(:france, :wes, :gas, :mar), cv(:france, :gol, :gas, :mar)]
    run(units, orders).position
  end

  it "offers the origin of a convoyed attack, with the other open neighbors (AC-1.1)" do
    expect(TA.retreat_options(after_movement, u(:italy, :army, "mar"))).to eq(locations("gas", "pie", "spa"))
  end
end
```

Run `bundle exec rspec spec/trucebearer/adjudicator/retreat_options_spec.rb`. Expected: 1 example, 1 failure, `NoMethodError: undefined method 'retreat_options' for module Trucebearer::Adjudicator`. That is the right reason. Commit `spec/support/retreating.rb` and the spec alone: "Add the first retreat options spec, red".

### Step 2: The value objects, red then green

Create `spec/trucebearer/adjudicator/retreat_values_spec.rb` (Story 8) and see it fail:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# The value objects the retreat phase adds or widens (Story 8 of spec 036).
RSpec.describe "retreat value objects" do
  let(:retreat) { O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas)) }
  let(:disband) { O::Disband.new(power: :italy, at: :mar) }

  describe "Order::Retreat and Order::Disband (AC-8.1)" do
    it "gives the hash forms of the contract" do
      expect(retreat.to_h).to eq("format" => 1, "type" => "retreat", "power" => "italy", "at" => "mar",
                                 "destination" => { "province" => "gas", "coast" => nil })
      expect(disband.to_h).to eq("format" => 1, "type" => "disband", "power" => "italy", "at" => "mar")
    end

    it "round trips through JSON and TA::Order.from_h" do
      [retreat, disband].each do |order|
        expect(O.from_h(JSON.parse(JSON.generate(order.to_h)))).to eq(order)
        expect(order.class.from_h(order.to_h)).to eq(order)
      end
    end

    it "keeps a coast on a fleet's destination and refuses malformed input" do
      fleet = O::Retreat.new(power: :france, at: :mao, destination: L.new(province: :spa, coast: :nc))
      expect(O.from_h(fleet.to_h)).to eq(fleet)
      expect { O.from_h(retreat.to_h.merge("at" => { "province" => "spa", "coast" => "nc" })) }.to raise_error(TA::InvalidInput, /"at"/)
      expect { O.from_h(retreat.to_h.reject { |key, _| key == "format" }) }.to raise_error(TA::InvalidInput, /"format"/)
      expect { O.from_h(disband.to_h.merge("extra" => 1)) }.to raise_error(TA::InvalidInput, /"extra"/)
      expect { O::Retreat.from_h(disband.to_h) }.to raise_error(TA::InvalidInput)
      expect { O::Disband.from_h(retreat.to_h) }.to raise_error(TA::InvalidInput)
      expect { O::Retreat.new(power: :italy, at: :mar, destination: :gas) }.to raise_error(TA::InvalidInput, /destination/)
    end

    it "survives Marshal frozen and equal" do
      [retreat, disband].each do |order|
        loaded = Marshal.load(Marshal.dump(order))
        expect(loaded).to eq(order)
        expect(loaded).to be_frozen
      end
    end
  end

  describe "TA::Outcome (AC-8.2)" do
    def outcome(order, result, submitted: true, dislodged: false)
      TA::Outcome.new(order: order, result: result, submitted: submitted, dislodged: dislodged)
    end

    it "gives a Retreat the results void, bounced and succeeded, and a Disband void and disbanded" do
      %i[void bounced succeeded].each { |result| expect(outcome(retreat, result).result).to eq(result) }
      %i[void disbanded].each { |result| expect(outcome(disband, result).result).to eq(result) }
      expect { outcome(retreat, :disbanded) }.to raise_error(TA::InvalidInput, /Retreat/)
      expect { outcome(disband, :succeeded) }.to raise_error(TA::InvalidInput, /Disband/)
      expect { outcome(O::Hold.new(power: :italy, at: :mar), :disbanded) }.to raise_error(TA::InvalidInput, /Hold/)
    end

    it "refuses dislodged: true on a retreat or disband outcome" do
      expect { outcome(retreat, :succeeded, dislodged: true) }.to raise_error(TA::InvalidInput, /dislodged/)
      expect { outcome(disband, :disbanded, dislodged: true) }.to raise_error(TA::InvalidInput, /dislodged/)
    end

    it "allows an implied outcome only as a held Hold or a disbanded Disband" do
      expect(outcome(disband, :disbanded, submitted: false).submitted).to be(false)
      expect(outcome(O::Hold.new(power: :italy, at: :mar), :held, submitted: false).submitted).to be(false)
      expect { outcome(disband, :void, submitted: false) }.to raise_error(TA::InvalidInput, /implied/)
      expect { outcome(retreat, :succeeded, submitted: false) }.to raise_error(TA::InvalidInput, /implied/)
    end

    it "round trips, with the new order and result" do
      built = outcome(retreat, :bounced)
      expect(TA::Outcome.from_h(JSON.parse(JSON.generate(built.to_h)))).to eq(built)
      expect(Marshal.load(Marshal.dump(built))).to eq(built)
    end
  end

  describe "TA::Adjudication (AC-8.5)" do
    let(:position) { retreat_position(units: [], dislodged: []) }

    def build(outcomes) = TA::Adjudication.new(outcomes: outcomes, paradox: false, position: position)

    def implied(at) = TA::Outcome.new(order: db(:italy, at), result: :disbanded, submitted: false, dislodged: false)

    it "accepts implied disbands after the submitted outcomes, in ascending province order" do
      submitted = TA::Outcome.new(order: rt(:italy, :mar, "gas"), result: :succeeded, submitted: true, dislodged: false)
      expect(build([submitted, implied(:ber), implied(:vie)]).outcomes.size).to eq(3)
      expect { build([implied(:vie), implied(:ber)]) }.to raise_error(TA::InvalidInput, /ascending/)
      expect { build([implied(:ber), submitted]) }.to raise_error(TA::InvalidInput, /after an implied/)
      expect { build([submitted, submitted]) }.to raise_error(TA::InvalidInput, /same power and province/)
    end
  end
end
```

Run it: expected failures are `NameError: uninitialized constant ...::Order::Retreat` for every example. Then the code:

`lib/trucebearer/adjudicator/order.rb`: change the header comment to "The eight orders: six movement orders and the two retreat-phase orders", and add, below `Convoy`:

```ruby
      Retreat = define("retreat", :destination)
      Disband = define("disband")
```

(`validate!` and `field_from` already treat `:destination` as a location field, so nothing else changes.)

`lib/trucebearer/adjudicator/outcome.rb`: in `initialize` change the message to `"\"order\" must be one of the eight order classes, got #{order.inspect}"`; replace `check_combination!`'s implied-hold lines and add the dislodged rule:

```ruby
      def self.check_combination!(order, result, submitted, dislodged)
        unless Outcome::ALLOWED.fetch(order.class).include?(result)
          raise InvalidInput, "an order of class #{order.class.name.split("::").last} cannot have the result #{result.inspect}"
        end
        raise InvalidInput, "a void order cannot be dislodged" if result == :void && dislodged
        if dislodged && (order.is_a?(Order::Retreat) || order.is_a?(Order::Disband))
          raise InvalidInput, "the outcome of a retreat or disband order is never dislodged, got #{order.inspect}"
        end
        if !submitted && !((order.is_a?(Order::Hold) && result == :held) || (order.is_a?(Order::Disband) && result == :disbanded))
          raise InvalidInput, "an implied hold is a Hold with the result :held, and an implied disband a Disband with the result :disbanded, got #{order.inspect} with #{result.inspect}"
        end
        return unless result == :succeeded && dislodged

        raise InvalidInput, "a unit whose move succeeded cannot be dislodged"
      end
```

and at the bottom:

```ruby
    Outcome::RESULTS = %i[void held no_route bounced succeeded unmatched cut given disrupted disbanded].freeze
    ...
      Order::Convoy => %i[void unmatched disrupted given],
      Order::Retreat => %i[void bounced succeeded],
      Order::Disband => %i[void disbanded]
```

Two existing expectations change in this step, and no others: `outcome_spec.rb:39-43` ("lists the nine results"): the title says "ten" and the `eq` list gains `disbanded`; and the line of `docs/interface.md` that example reads (`- `result`: one of ...`, near line 480) gains `` `:disbanded` `` at the end of its list, because that example compares the two. No other spec pins the old messages (`grep -rn "six order\|implied hold is" spec` finds none).

Run `bundle exec rspec spec/trucebearer/adjudicator/retreat_values_spec.rb spec/trucebearer/adjudicator/outcome_spec.rb` (green) and the whole suite (green). Commit: "Add the retreat orders and their outcome results".

### Step 3: The retreat rule and the options, red then green

Add to `retreat_options_spec.rb` the rest of Stories 1 and 2. Hand-made positions use `Retreating`:

```ruby
  # A position with Italy's army in Marseilles dislodged from Gascony (no convoy).
  let(:base_units) { [u(:france, :army, "mar"), u(:france, :army, "bur")] }

  def options(position, unit) = TA.retreat_options(position, unit)

  it "gives locations with no coast for an army (AC-2.1)" do
    position = retreat_position(units: base_units, dislodged: [dislodged_unit(:italy, :army, "mar", :gas)])
    expect(options(position, u(:italy, :army, "mar"))).to eq(locations("pie", "spa"))
  end

  it "gives one location for each coast a fleet reaches, none without a coast (AC-2.1)" do
    position = retreat_position(units: [u(:france, :fleet, "mao")], dislodged: [dislodged_unit(:england, :fleet, "por", :mao)])
    expect(options(position, u(:england, :fleet, "por"))).to eq(locations("spa/nc", "spa/sc"))
  end

  it "closes the province the attack came from, with both coasts, unless it was by convoy (AC-2.2)" do
    from_bul = retreat_position(units: [u(:russia, :fleet, "con"), u(:russia, :fleet, "bla")],
                                dislodged: [dislodged_unit(:turkey, :fleet, "con", :bul)])
    expect(options(from_bul, u(:turkey, :fleet, "con"))).to eq(locations("aeg", "ank", "smy"))   # 6.H.15
    ankara = retreat_position(units: [u(:russia, :fleet, "ank"), u(:russia, :fleet, "con")],
                              dislodged: [dislodged_unit(:turkey, :fleet, "ank", :bla)])
    expect(options(ankara, u(:turkey, :fleet, "ank"))).to eq(locations("arm"))                      # 6.H.5
  end

  it "closes a standoff province, with both coasts (AC-2.3)" do
    position = retreat_position(units: [u(:france, :fleet, "gas"), u(:france, :fleet, "mao"), u(:italy, :fleet, "tun"), u(:italy, :fleet, "wes")],
                                dislodged: [dislodged_unit(:france, :fleet, "mar", :gol)], standoffs: [:spa])
    expect(options(position, u(:france, :fleet, "mar"))).to eq(locations("pie"))
  end

  it "closes a province where a unit stands (AC-2.4)" do
    position = retreat_position(units: [u(:germany, :army, "ber"), u(:germany, :army, "sil")],
                                dislodged: [dislodged_unit(:russia, :army, "pru", :war)])
    expect(options(position, u(:russia, :army, "pru"))).to eq(locations("lvn"))
  end

  it "opens a province that the dislodged unit's own attack left empty (AC-2.4, 6.H.9)" do
    position = retreat_position(units: [u(:england, :fleet, "kie"), u(:england, :fleet, "den"), u(:germany, :army, "pru"), u(:germany, :army, "sil")],
                                dislodged: [dislodged_unit(:germany, :fleet, "kie", :hel)])
    expect(options(position, u(:germany, :fleet, "kie"))).to eq(locations("bal", "ber", "hol"))
  end

  it "offers a fleet only the places it reaches from its own coast (AC-2.5)" do
    position = retreat_position(units: [u(:russia, :fleet, "bla")], dislodged: [dislodged_unit(:turkey, :fleet, "bul/ec", :con)])
    expect(options(position, u(:turkey, :fleet, "bul/ec"))).to eq(locations("rum"))
  end

  it "is empty for anything that isn't a dislodged unit of a retreat position (AC-2.6)" do
    position = retreat_position(units: base_units + [u(:italy, :fleet, "gol")], dislodged: [dislodged_unit(:italy, :army, "mar", :gas)])
    movement = Board.position(u(:italy, :army, "mar"))
    expect(options(movement, u(:italy, :army, "mar"))).to eq([])
    expect(options(position, u(:france, :army, "bur"))).to eq([])                  # on the board, not dislodged
    expect(options(position, u(:italy, :army, "vie"))).to eq([])                   # not on the board
    expect(options(position, u(:italy, :fleet, "mar"))).to eq([])                  # another type
    fleet = retreat_position(units: [], dislodged: [dislodged_unit(:russia, :fleet, "stp/sc", :fin)])
    expect(options(fleet, u(:russia, :fleet, "stp/nc"))).to eq([])                 # the other coast
    adjustment = TA::Position.from_h(position.to_h.merge("phase" => "adjustment"))
    expect(options(adjustment, u(:italy, :army, "mar"))).to eq([])
  end

  it "raises for an argument of the wrong class, and names it (AC-2.7)" do
    position = retreat_position(units: [], dislodged: [])
    expect { TA.retreat_options(nil, u(:italy, :army, "mar")) }.to raise_error(TA::InvalidInput, /nil/)
    [nil, :mar, { "power" => "italy" }, rt(:italy, :mar, "gas")].each do |bad|
      expect { TA.retreat_options(position, bad) }.to raise_error(TA::InvalidInput, /#{Regexp.escape(bad.inspect)}/)
    end
  end
```

(Each expected list above was derived by hand from `data/maps/classic.yml`'s adjacency: Marseilles' land neighbors are `bur gas pie spa`; a fleet in Portugal reaches `mao`, `spa/nc`, `spa/sc`; Constantinople's fleet reaches `aeg ank bla bul/ec bul/sc smy`; Ankara's `arm bla con`; Marseilles' fleet reaches `gol pie spa/sc`; Prussia's army `ber lvn sil war`; Bulgaria east coast's fleet `bla con rum`.) Check each line against the data when writing; a wrong hand-derived list is a bug in the spec, not the code.

Run: all new examples fail (`NoMethodError`). Then create `lib/trucebearer/adjudicator/retreats.rb`:

```ruby
# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: the retreat rule (docs/interface.md `## Retreats`, spec 036). One place decides
    # whether a dislodged unit may go to a location: `destination_reason`. The options, the
    # check of a Retreat order and the list of legal orders all use it, so they can't disagree.
    module Retreats
      module_function

      # TA.retreat_options: the locations a dislodged unit may retreat to, sorted.
      def options(position, unit)
        Shape.instance_of!(position, Position, "position")
        Shape.instance_of!(unit, Unit, "unit")
        entry = dislodged_entry(position, unit)
        return [] unless entry

        candidates(unit).select { |destination| destination_reason(position, entry, destination).nil? }
      end

      # The legal orders of a dislodged unit: the disband the unit follows when nobody orders it,
      # then one retreat for each option.
      def legal_orders(position, unit)
        return [] unless dislodged_entry(position, unit)

        at = unit.location.province
        [Order::Disband.new(power: unit.power, at: at)] +
          options(position, unit).map { |destination| Order::Retreat.new(power: unit.power, at: at, destination: destination) }
      end

      # The rule of docs/interface.md, tried in its order.
      def destination_reason(position, entry, destination)
        unit = entry.unit
        province = destination.province
        return :own_province if province == unit.location.province

        coasts = Reach.step_coasts(unit, province)
        return :not_reachable if coasts.empty?

        coast = Check.coast_reason(unit, destination, coasts)
        return coast if coast
        return :attacker_province if province == entry.attacker_from && !entry.by_convoy
        return :occupied if position.units.any? { |other| other.location.province == province }

        :standoff if position.standoffs.include?(province)
      end

      # The dislodged-unit entry that holds this exact unit, in a retreat-phase position.
      def dislodged_entry(position, unit)
        return nil unless position.phase == :retreat

        position.dislodged_units.find { |entry| entry.unit == unit }
      end

      # Where a unit could go in one step, as locations sorted by province and then coast.
      def candidates(unit)
        location = unit.location
        places =
          if unit.type == :army
            Reach::ARMY_STEPS.fetch(location.province).map { |province| [province, nil] }
          else
            Reach::FLEET_STEPS.fetch([location.province, location.coast])
          end
        places.sort_by { |province, coast| [province.to_s, coast.to_s] }
              .map { |province, coast| Location.new(province: province, coast: coast) }
      end
    end
    private_constant :Retreats
  end
end
```

Edit `lib/trucebearer/adjudicator/check.rb`: extract the coast rule out of `move` into a function both callers use (nothing else changes in this phase):

```ruby
      def move(position, unit, order)
        destination = order.destination
        return :own_province if destination.province == order.at

        coasts = Reach.step_coasts(unit, destination.province)
        by_chain = unit.type == :army && Reach.chain?(position, order.at, destination.province)
        return :not_reachable if coasts.empty? && !by_chain

        coast_reason(unit, destination, coasts)
      end

      # The coast conditions of a move or a retreat, tried in order: an army names no coast, and a
      # fleet going to a split-coast province names a coast it can reach (strict, 4.B.2 and 4.B.6).
      def coast_reason(unit, destination, coasts)
        if unit.type == :army
          destination.coast ? :coast_not_allowed : nil
        elsif Map.classic.coasts(destination.province).empty?
          nil
        elsif destination.coast.nil?
          :coast_required
        elsif !coasts.include?(destination.coast)
          :coast_unreachable
        end
      end
```

Edit `adjudicator.rb`: add `require_relative "adjudicator/retreats"` after `check`, and:

```ruby
    # Lists where a dislodged unit may retreat to (docs/interface.md, "Retreats"): the locations,
    # sorted by province and then coast. Empty when the position isn't in the retreat phase or the
    # unit isn't one of its dislodged units. Raises InvalidInput only for an argument of the wrong class.
    def self.retreat_options(position, unit) = Retreats.options(position, unit)
```

Edit the public-surface pin in `spec/trucebearer/adjudicator/legal_orders_spec.rb` (`describe "the public surface (AC-7.5)"`, lines 221 to 231), which is how AC-8.4 is proved: the title says it adds `legal_orders` and `retreat_options`; `expect(TA.singleton_methods(false)).to contain_exactly(:check, :legal_orders, :adjudicate, :retreat_options)`; the `TA.constants` list stays as it is; and one line is added, `expect { TA::Retreats }.to raise_error(NameError, /private constant/)`. (Phase 4 adds the same line for `TA::AdjudicateRetreat`.)

Run `bundle exec rspec spec/trucebearer/adjudicator/retreat_options_spec.rb` (green, the first spec included), then the whole suite (green). The existing check specs must pass unchanged (AC-3.8): that proves the `coast_reason` extraction. Commit: "Add the retreat options".

---

## Phase 2: Checking a retreat order

**Implements:** FR-3 (check), FR-5 (reasons). **Satisfies:** AC-3.1 to AC-3.8, AC-8.3.

**Goal:** `TA.check` judges `Retreat` and `Disband` orders by the retreat rule, and every movement order keeps the answer it had.

### Step 1: The spec, red

`spec/trucebearer/adjudicator/check_retreat_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# TA.check for retreat-phase orders (Story 3 of spec 036).
RSpec.describe "TA.check for retreat orders" do
  # Italy's army in Marseilles dislodged from Gascony; French armies in Marseilles (the attacker)
  # and Burgundy; Piedmont left empty by a standoff.
  let(:position) do
    retreat_position(units: [u(:france, :army, "mar"), u(:france, :army, "bur")],
                     dislodged: [dislodged_unit(:italy, :army, "mar", :gas)], standoffs: [:pie])
  end
  # A fleet dislodged in the Gulf of Lyon, which touches only the south coast of Spain.
  let(:fleet_position) do
    retreat_position(units: [u(:france, :fleet, "wes")], dislodged: [dislodged_unit(:italy, :fleet, "gol", :tys)])
  end

  def verdict(position, order) = Board.verdict(position, order)

  it "accepts a legal retreat and a disband (AC-3.1)" do
    expect(verdict(position, rt(:italy, :mar, "spa"))).to eq([])
    expect(verdict(position, db(:italy, :mar))).to eq([])
    expect(TA.check(position, rt(:italy, :mar, "spa"))).to eq(TA::CheckResult.new(legal: true, reasons: []))
  end

  {
    "own_province" => [:position, -> { rt(:italy, :mar, "mar") }, :own_province],
    "not_reachable" => [:position, -> { rt(:italy, :mar, "par") }, :not_reachable],
    "coast_not_allowed" => [:position, -> { rt(:italy, :mar, "spa/nc") }, :coast_not_allowed],
    "attacker_province" => [:position, -> { rt(:italy, :mar, "gas") }, :attacker_province],
    "occupied" => [:position, -> { rt(:italy, :mar, "bur") }, :occupied],
    "standoff" => [:position, -> { rt(:italy, :mar, "pie") }, :standoff],
    "no_such_unit" => [:position, -> { rt(:italy, :par, "bur") }, :no_such_unit],
    "foreign_unit" => [:position, -> { rt(:france, :mar, "spa") }, :foreign_unit],
    "coast_required" => [:fleet_position, -> { rt(:italy, :gol, "spa") }, :coast_required],
    "coast_unreachable" => [:fleet_position, -> { rt(:italy, :gol, "spa/nc") }, :coast_unreachable]
  }.each do |name, (which, build, reason)|
    it "gives #{name} (AC-3.2)" do
      expect(verdict(public_send(which), instance_exec(&build))).to eq([reason])
    end
  end

  it "gives wrong_phase for a retreat order in a movement position (AC-3.2, AC-3.4)" do
    movement = Board.position(u(:italy, :army, "mar"))
    expect(verdict(movement, rt(:italy, :mar, "spa"))).to eq([:wrong_phase])
    expect(verdict(movement, db(:italy, :mar))).to eq([:wrong_phase])
  end

  it "gives wrong_phase for every class in an adjustment position (AC-3.6)" do
    adjustment = TA::Position.from_h(position.to_h.merge("phase" => "adjustment"))
    [rt(:italy, :mar, "spa"), db(:italy, :mar), O::Hold.new(power: :italy, at: :mar)].each do |order|
      expect(verdict(adjustment, order)).to eq([:wrong_phase])
    end
  end

  it "gives wrong_phase for each of the six movement orders in a retreat position (AC-3.4)" do
    movement_orders = [O::Hold.new(power: :italy, at: :mar),
                       O::Move.new(power: :italy, at: :mar, destination: L.new(province: :spa)),
                       O::MoveViaConvoy.new(power: :italy, at: :mar, to: :gas),
                       O::SupportHold.new(power: :france, at: :bur, target: :mar),
                       O::SupportMove.new(power: :france, at: :bur, from: :mar, to: :gas),
                       O::Convoy.new(power: :italy, at: :gol, from: :mar, to: :spa)]
    movement_orders.each { |order| expect(verdict(position, order)).to eq([:wrong_phase]) }
  end

  it "gives the first reason in the table when several fail (AC-3.3)" do
    expect(verdict(position, rt(:france, :mar, "mar"))).to eq([:foreign_unit])    # not the owner, and the unit's own province
    expect(verdict(position, rt(:italy, :mar, "mar"))).to eq([:own_province])     # own province, though not reachable either
    expect(verdict(position, rt(:italy, :par, "mar"))).to eq([:no_such_unit])     # no dislodged unit there, and not reachable
    expect(verdict(fleet_position, rt(:italy, :gol, "spa/nc"))).to eq([:coast_unreachable])   # coast problem before any other
  end

  it "gives no_such_unit for a unit that wasn't dislodged (AC-3.5)" do
    expect(verdict(position, rt(:france, :bur, "par"))).to eq([:no_such_unit])
  end

  it "accepts the three new reasons in a check result, and every earlier one (AC-8.3)" do
    %i[attacker_province occupied standoff].each do |reason|
      expect(TA::CheckResult.new(legal: false, reasons: [reason]).reasons).to eq([reason])
    end
    expect(TA::CheckResult::REASONS).to include(:wrong_phase, :not_on_chain)
  end

  it "raises for an order that isn't one of the eight classes, or a position that isn't one (AC-3.7)" do
    [nil, :hold, { "type" => "hold" }].each do |bad|
      expect { TA.check(position, bad) }.to raise_error(TA::InvalidInput, /#{Regexp.escape(bad.inspect)}/)
    end
    expect { TA.check(nil, rt(:italy, :mar, "spa")) }.to raise_error(TA::InvalidInput, /nil/)
  end
end
```

Run `bundle exec rspec spec/trucebearer/adjudicator/check_retreat_spec.rb`. Expected: failures on every retreat-order example (the `Check` module answers `:wrong_phase` for any order in a retreat position, and `TA.check` raises for a `Retreat` since it isn't one of the six classes: `must be one of the six order classes`), and the `CheckResult` example (`InvalidInput`, the reasons aren't known). That is the right reason. Do not commit yet.

### Step 2: The code

`lib/trucebearer/adjudicator/check_result.rb`: append `attacker_province occupied standoff` to `REASONS`, on its own line after `not_fleet_at_sea bad_endpoints not_on_chain`.

`lib/trucebearer/adjudicator/retreats.rb`: add, at the top of `module Retreats` (above `module_function`) the list of its classes, and, below `options`, the check:

```ruby
      ORDERS = [Order::Retreat, Order::Disband].freeze

      module_function

      def order?(order) = ORDERS.any? { |klass| order.is_a?(klass) }

      # The first failing condition's reason for a Retreat or Disband, or nil when it is legal.
      def reason(position, order)
        return :wrong_phase unless position.phase == :retreat

        entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
        return :no_such_unit unless entry
        return :foreign_unit unless entry.unit.power == order.power
        return nil if order.is_a?(Order::Disband)

        destination_reason(position, entry, order.destination)
      end
```

(`ORDERS` goes above the existing `module_function` line; `order?` and `reason` are module functions like the rest.)

`lib/trucebearer/adjudicator/check.rb`: the order list, the error message and the hand-over:

```ruby
      ORDERS = [Order::Hold, Order::Move, Order::MoveViaConvoy, Order::SupportHold, Order::SupportMove,
                Order::Convoy, Order::Retreat, Order::Disband].freeze

      def call(position, order)
        Shape.instance_of!(position, Position, "position")
        unless ORDERS.any? { |klass| order.is_a?(klass) }
          raise InvalidInput, "\"order\" must be one of the eight order classes, got #{order.inspect}"
        end

        reason = reason_for(position, order)
        reason ? CheckResult.new(legal: false, reasons: [reason]) : CheckResult.new(legal: true, reasons: [])
      end

      # The first failing condition's reason, or nil when the order is legal. A retreat-phase order
      # is judged by Retreats; a movement order needs a movement phase, as before.
      def reason_for(position, order)
        return Retreats.reason(position, order) if Retreats.order?(order)
        return :wrong_phase unless position.phase == :movement

        unit = unit_at(position, order.at)
        ...
```

Everything after `unit = unit_at(position, order.at)` stays as it is. Update the module's header comment to mention retreat orders. `Adjudicate` reads `Check::ORDERS` and still says "six" in its message and now accepts eight: that is Phase 4's edit.

### Step 3: The interface table and the reasons spec

In `docs/interface.md`, under `### Rejection reasons`, add after the `Convoy` row of the table:

```
| Retreat | `:own_province`, `:not_reachable`, `:coast_not_allowed`, `:coast_required`, `:coast_unreachable`, `:attacker_province`, `:occupied`, `:standoff` |
| Disband | none further |
```

Edit `spec/trucebearer/adjudicator/check_reasons_spec.rb`: change `eq(17)` to `eq(20)`; change the two titles that say "17 reasons" to "20"; add the retreat position and three examples to the `examples` hash:

```ruby
    retreat = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, ownership: {},
                               units: [u(:france, :army, "mar"), u(:france, :army, "bur")],
                               dislodged_units: [TA::DislodgedUnit.new(unit: u(:italy, :army, "mar"), attacker_from: :gas, by_convoy: false)],
                               standoffs: [:pie])
    ...
      attacker_province: [retreat, O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas))],
      occupied: [retreat, O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :bur))],
      standoff: [retreat, O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :pie))]
```

and one more expectation in "reads the rows of the document": `expect(ReasonsTable.row("Retreat")).to eq(%i[own_province not_reachable coast_not_allowed coast_required coast_unreachable attacker_province occupied standoff])`. Do not change any other line of this spec.

Two more existing specs pin the list of reasons and change in this step, and no others: `spec/trucebearer/adjudicator/check_result_spec.rb:40-47` (it pins `REASONS.size` to 17 and the exact list: make it 20, with `attacker_province occupied standoff` at the end of the list), and `spec/trucebearer/adjudicator/adjudicate_input_spec.rb:96` (`cases.keys` must equal `REASONS - [:wrong_phase]`: it becomes `REASONS - %i[wrong_phase attacker_province occupied standoff]`, since a movement position can't give those three).

Run `bundle exec rspec spec/trucebearer/adjudicator/check_retreat_spec.rb spec/trucebearer/adjudicator/check_reasons_spec.rb` (green), then the whole suite (green: every earlier check spec passes unchanged, AC-3.8). Show once that the check spec can fail for the right reason: swap `:own_province` and `:not_reachable` in `Retreats.destination_reason`, see `own_province` fail, revert. Commit: "Check retreat orders against the retreat rule" (say in the message that the spec was seen red, and that the swap was seen to fail it).

---

## Phase 3: Legal orders and the agreement spec

**Implements:** FR-3 (legal orders). **Satisfies:** AC-1.2, AC-1.3, AC-4.1 to AC-4.5.

### Step 1: The random retreat positions

`spec/support/retreat_boards.rb`. `RetreatBoards.boards(adjudicated: 100, built: 80, seed:)` gives 100 retreat positions made by adjudicating random movement boards (convoys included), so they are the real thing (AC-7.1), and 80 built directly, so that retreats that share a province, fleets on split coasts and orders no step reaches turn up often. A third of the built boards put two fleets next to different coasts of one split-coast province and send both there (the coast rule of D7, which no adjudicated board reaches often), and another third add a fleet on a split coast to the cluster (the adjudicated boards seldom dislodge one, and none of the 100 sampled held a convoyed attack, so the by-convoy flag is set at random on the built ones; the by-convoy rule itself is proved by the 6.H.11 and 6.H.12 fixtures). The legal-form places a unit can step to are worked out here from `Map#adjacent?`, never from `Reach` or `Retreats`.

```ruby
# frozen_string_literal: true

require_relative "random_boards"
require_relative "random_convoy_boards"
require_relative "retreating"

# Seeded retreat-phase positions with random orders, for the agreement and reference specs
# (Stories 4 and 7 of spec 036).
module RetreatBoards
  MAP = TA::Map.classic
  POWERS = MAP.powers.map(&:id).freeze
  SEAS = MAP.provinces.select { |province| province.type == :sea }.map(&:id).freeze
  LAND = MAP.provinces.reject { |province| province.type == :sea }.map(&:id).freeze
  # [province, [[sea, coast], [sea, coast]]]: two seas whose fleets reach different coasts of it.
  CLASHES = [[:bul, [[:bla, :ec], [:aeg, :sc]]],
             [:spa, [[:gas, :nc], [:wes, :sc]]],
             [:stp, [[:bar, :nc], [:bot, :sc]]]].freeze
  PLACES = {}

  module_function

  # `count` pairs of [position, orders], each position holding at least one dislodged unit.
  def boards(adjudicated:, built:, seed:)
    rng = Random.new(seed)
    adjudicated(rng, adjudicated) + Array.new(built) { |index| built(rng, index) }
  end

  def positions(**counts) = boards(**counts).map(&:first)

  # Where a unit can step to in one step, as locations of a legal shape: an army names no coast, and a
  # fleet names the coast of a split-coast province.
  def places(unit)
    PLACES[unit] ||= Board.locations.select do |to|
      next false if unit.type == :army && to.coast
      next false if unit.type == :fleet && to.coast.nil? != MAP.coasts(to.province).empty?

      MAP.adjacent?(unit.type, unit.location, to)
    end
  end

  # Retreat positions made by adjudicating random movement boards. Boards with a paradox, or with no
  # dislodged unit, are skipped.
  def adjudicated(rng, count)
    found = []
    attempts = 0
    while found.size < count && attempts < 4_000
      attempts += 1
      movement, moves = if attempts.odd?
                          RandomBoards.board(rng, RandomBoards::SHAPES.sample(random: rng))
                        else
                          RandomConvoyBoards.board(rng)
                        end
      result = TA.adjudicate(movement, moves)
      next if result.paradox || result.position.dislodged_units.empty?

      found << [result.position, orders_for(rng, result.position)]
    end
    raise "found only #{found.size} adjudicated retreat positions" if found.size < count

    found
  end

  # A retreat position built directly: one to four dislodged units next to each other (or, for every
  # third board, the two fleets of a coast clash), their attackers, a few other units and standoffs.
  def built(rng, index)
    clash = CLASHES.sample(random: rng) if (index % 3).zero?
    fallen = clash ? clash.last.map { |sea, _| make_unit(rng, :fleet, sea.to_s) } : cluster(rng, split: (index % 3) == 1)
    entries = fallen.map do |unit|
      TA::DislodgedUnit.new(unit: unit, attacker_from: places(unit).map(&:province).sample(random: rng),
                            by_convoy: rng.rand < 0.3)
    end
    taken = entries.map { |entry| entry.unit.location.province }
    attackers = entries.map(&:attacker_from).uniq - taken
    extra = (LAND + SEAS - taken - attackers).sample(rng.rand(0..5), random: rng)
    units = (attackers + extra).map { |province| occupant(rng, province) }
    free = LAND + SEAS - taken - units.map { |unit| unit.location.province }
    position = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: units, ownership: {},
                                dislodged_units: entries, standoffs: free.sample(rng.rand(0..2), random: rng))
    [position, clash ? clash_orders(clash, position) : orders_for(rng, position)]
  end

  def make_unit(rng, type, at) = Board.unit(POWERS.sample(random: rng), type, at)

  # One to four units standing in or next to one province, so their retreats can meet.
  def cluster(rng, split: false)
    center = LAND.sample(random: rng)
    near = LAND.select { |province| MAP.adjacent?(:army, L.new(province: center), L.new(province: province)) }
    units = ([center] + near).sample(rng.rand(1..4), random: rng).map { |province| occupant(rng, province) }
    return units unless split

    # Every third built board also drops a fleet on a split coast.
    taken = units.map { |unit| unit.location.province }
    province = (%i[bul spa stp] - taken).sample(random: rng)
    units + [make_unit(rng, :fleet, "#{province}/#{MAP.coasts(province).sample(random: rng)}")]
  end

  # A unit that can stand in the province: an army inland, a fleet at sea, either on a coast.
  def occupant(rng, province)
    type = case MAP.province(province).type
           when :sea then :fleet
           when :inland then :army
           else rng.rand < 0.5 ? :fleet : :army
           end
    coast = MAP.coasts(province).sample(random: rng) if type == :fleet
    make_unit(rng, type, coast ? "#{province}/#{coast}" : province.to_s)
  end

  # Both fleets of a coast clash retreat to their own coast of the one province.
  def clash_orders(clash, position)
    province, pairs = clash
    coasts = pairs.to_h
    position.dislodged_units.map do |entry|
      O::Retreat.new(power: entry.unit.power, at: entry.unit.location.province,
                     destination: L.new(province: province, coast: coasts.fetch(entry.unit.location.province)))
    end
  end

  # One order per dislodged unit, chosen at random: none, a disband, a retreat to a place the unit
  # steps to (legal or not), a retreat to a province another unit retreats to, an order of another
  # power, a movement order; plus a movement order for one unit that wasn't dislodged.
  def orders_for(rng, position)
    chosen = []
    position.dislodged_units.each do |entry|
      unit = entry.unit
      at = unit.location.province
      case rng.rand(9)
      when 0 then next
      when 1 then chosen << O::Disband.new(power: unit.power, at: at)
      when 2, 3, 4 then chosen << O::Retreat.new(power: unit.power, at: at, destination: place_for(rng, unit))
      when 5, 6
        chosen << O::Retreat.new(power: unit.power, at: at, destination: shared_place(rng, unit, chosen) || place_for(rng, unit))
      when 7
        chosen << O::Retreat.new(power: (POWERS - [unit.power]).sample(random: rng), at: at, destination: place_for(rng, unit))
      else chosen << O::Hold.new(power: unit.power, at: at)
      end
    end
    dislodged_at = position.dislodged_units.map { |entry| entry.unit.location.province }
    idle = position.units.reject { |unit| dislodged_at.include?(unit.location.province) }.sample(random: rng)
    chosen << O::Hold.new(power: idle.power, at: idle.location.province) if idle && rng.rand < 0.4
    chosen
  end

  # A place the unit steps to; a province no unit can reach when it has none, so the order is illegal.
  def place_for(rng, unit) = places(unit).sample(random: rng) || L.new(province: :vie)

  # A place in a province that another chosen retreat names, when this unit steps there too.
  def shared_place(rng, unit, chosen)
    chosen.grep(O::Retreat).filter_map do |order|
      places(unit).select { |place| place.province == order.destination.province }.sample(random: rng)
    end.sample(random: rng)
  end
end
```

(`RandomBoards::SHAPES`, `RandomBoards.board(rng, shape)` and `RandomConvoyBoards.board(rng)` are the existing generators; `PLACES` is a plain memo table and is not frozen. If a generated board raises while being built, fix the generator, never the gem.)

### Step 2: The spec, red

`spec/trucebearer/adjudicator/legal_orders_retreat_spec.rb`:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"
require_relative "../../support/retreat_boards"

# TA.legal_orders in a retreat position, and its agreement with TA.check (Story 4 of spec 036).
RSpec.describe "TA.legal_orders for dislodged units" do
  let(:marseilles) do
    retreat_position(units: [u(:france, :army, "mar"), u(:france, :army, "bur")],
                     dislodged: [dislodged_unit(:italy, :army, "mar", :gas, by_convoy: true)])
  end
  let(:army) { u(:italy, :army, "mar") }

  it "lists the disband first, then one retreat for each option (AC-1.2, AC-4.2, AC-4.5)" do
    listed = TA.legal_orders(marseilles, army)
    expect(listed.first).to eq(db(:italy, :mar))
    expect(listed.drop(1)).to all(be_a(O::Retreat))
    expect(listed.drop(1).map(&:destination)).to eq(TA.retreat_options(marseilles, army))
    expect(TA.retreat_options(marseilles, army)).to eq(locations("gas", "pie", "spa"))
    expect(listed.uniq.size).to eq(listed.size)
    expect(listed.map(&:power).uniq).to eq([:italy])
    expect(listed.map(&:at).uniq).to eq([:mar])
  end

  it "lists the disband alone for a unit with no option (AC-1.3)" do
    portugal = retreat_position(units: [u(:france, :fleet, "mao")], dislodged: [dislodged_unit(:england, :fleet, "por", :spa)])
    fleet = u(:england, :fleet, "por")
    expect(TA.retreat_options(portugal, fleet)).to eq([])
    expect(TA.legal_orders(portugal, fleet)).to eq([db(:england, :por)])
  end

  it "is empty where it was empty before (AC-4.4)" do
    expect(TA.legal_orders(marseilles, u(:france, :army, "bur"))).to eq([])
    expect(TA.legal_orders(Board.position(army), army)).to include(O::Hold.new(power: :italy, at: :mar))   # movement phase as before
    adjustment = TA::Position.from_h(marseilles.to_h.merge("phase" => "adjustment"))
    expect(TA.legal_orders(adjustment, army)).to eq([])
  end

  it "gives the same list on every call and from a rebuilt position, and changes nothing (AC-4.3)" do
    before = marseilles.to_h
    first = TA.legal_orders(marseilles, army)
    expect(TA.legal_orders(marseilles, army)).to eq(first)
    expect(TA.legal_orders(TA::Position.from_h(JSON.parse(JSON.generate(before))), army)).to eq(first)
    expect(marseilles.to_h).to eq(before)
  end

  describe "agreement with TA.check (AC-4.1)" do
    samples = RetreatBoards.positions(adjudicated: 100, built: 80, seed: 36)

    it "lists exactly the retreat and disband orders that pass TA.check, for every dislodged unit" do
      expect(samples.size).to eq(180)
      expect(samples.count { |position| position.dislodged_units.any?(&:by_convoy) }).to be >= 10
      expect(samples.count { |position| position.dislodged_units.any? { |entry| entry.unit.location.coast } }).to be >= 10
      checked = 0
      samples.each_with_index do |position, index|
        position.dislodged_units.each do |entry|
          unit = entry.unit
          at = unit.location.province
          listed = TA.legal_orders(position, unit)
          space = [O::Disband.new(power: unit.power, at: at)] +
                  Board.locations.map { |to| O::Retreat.new(power: unit.power, at: at, destination: to) }
          passing = space.select { |order| TA.check(position, order).legal }
          expect(listed.map(&:to_h).sort_by(&:to_s)).to eq(passing.map(&:to_h).sort_by(&:to_s)), "board #{index}, #{at}"
          expect(listed.all? { |order| TA.check(position, order).legal }).to be(true)
          checked += 1
        end
      end
      expect(checked).to be >= 180
    end
  end
end
```

Run: expected failures: the retreat-position examples fail (`LegalOrders.call` returns `[]` for any non-movement position), the agreement example fails the same way.

### Step 3: The code

`lib/trucebearer/adjudicator/legal_orders.rb`, `call`:

```ruby
      def call(position, unit)
        Shape.instance_of!(position, Position, "position")
        Shape.instance_of!(unit, Unit, "unit")
        return Retreats.legal_orders(position, unit) if position.phase == :retreat
        return [] unless position.phase == :movement && position.units.include?(unit)

        candidates(position, unit).select { |order| Check.reason_for(position, order).nil? }
      end
```

Update the module's header comment ("and, in a retreat position, hands the unit to `Retreats`"). Run the new spec (green) and the whole suite (green). Time the new spec and note it. Commit: "List the legal orders of a dislodged unit".

---

## Phase 4: Resolving a retreat phase

**Implements:** FR-4. **Satisfies:** AC-5.1 to AC-5.11.

### Step 1: The spec, red

`spec/trucebearer/adjudicator/adjudicate_retreat_spec.rb` (Story 5). Italy's, Austria's and Germany's armies are dislodged; the options below were derived by hand from the map: Vienna `gal tyr`, Munich `ber bur kie ruh tyr`, Venice `apu pie rom tus tyr`.

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreating"

# TA.adjudicate for the retreat phase (Story 5 of spec 036).
RSpec.describe "TA.adjudicate for a retreat phase" do
  # Austria's army in Vienna dislodged from Bohemia, Germany's army in Munich dislodged from Silesia
  # and Italy's army in Venice dislodged from Trieste. Germany holds Bohemia and Silesia, Austria
  # Trieste and Russia Budapest.
  let(:position) do
    retreat_position(
      units: [u(:germany, :army, "boh"), u(:germany, :army, "sil"), u(:austria, :army, "tri"), u(:russia, :army, "bud")],
      dislodged: [dislodged_unit(:austria, :army, "vie", :boh), dislodged_unit(:germany, :army, "mun", :sil),
                  dislodged_unit(:italy, :army, "ven", :tri)]
    )
  end

  # [class, at, result, submitted] for each outcome, and where the units stand.
  def kinds(result) = result.outcomes.map { |o| [o.order.class.name.split("::").last, o.order.at, o.result, o.submitted] }
  def provinces(result) = result.position.units.map { |unit| unit.location.province }

  it "places a unit whose retreat nobody else shares (AC-5.1)" do
    result = TA.adjudicate(position, [rt(:austria, :vie, "gal")])
    expect(result.outcomes.first).to eq(TA::Outcome.new(order: rt(:austria, :vie, "gal"), result: :succeeded, submitted: true, dislodged: false))
    expect(result.position.units).to include(u(:austria, :army, "gal"))
    apart = TA.adjudicate(position, [rt(:austria, :vie, "gal"), rt(:germany, :mun, "kie"), rt(:italy, :ven, "apu")])
    expect(apart.outcomes.map(&:result)).to all(eq(:succeeded))
  end

  it "places a fleet on the coast it names (AC-5.1)" do
    fleet = retreat_position(units: [], dislodged: [dislodged_unit(:france, :fleet, "por", :mao)])
    result = TA.adjudicate(fleet, [rt(:france, :por, "spa/sc")])
    expect(result.position.units).to eq([u(:france, :fleet, "spa/sc")])
  end

  it "bounces every legal retreat to one province, whatever the coasts (AC-5.2)" do
    two = TA.adjudicate(position, [rt(:austria, :vie, "tyr"), rt(:germany, :mun, "tyr")])
    expect(two.outcomes.first(2).map(&:result)).to eq(%i[bounced bounced])
    expect(provinces(two)).to match_array(%i[boh sil tri bud])
    three = TA.adjudicate(position, [rt(:austria, :vie, "tyr"), rt(:germany, :mun, "tyr"), rt(:italy, :ven, "tyr")])
    expect(three.outcomes.map(&:result)).to eq(%i[bounced bounced bounced])
    expect(provinces(three)).to match_array(%i[boh sil tri bud])
    seas = retreat_position(units: [], dislodged: [dislodged_unit(:russia, :fleet, "bla", :ank), dislodged_unit(:turkey, :fleet, "aeg", :ion)])
    split = TA.adjudicate(seas, [rt(:russia, :bla, "bul/ec"), rt(:turkey, :aeg, "bul/sc")])
    expect(split.outcomes.map(&:result)).to eq(%i[bounced bounced])
    expect(split.position.units).to eq([])
  end

  it "disbands a unit with no order, one whose order is illegal, and one that asked to (AC-5.3)" do
    result = TA.adjudicate(position, [rt(:austria, :vie, "boh"), db(:italy, :ven)])
    expect(kinds(result)).to eq([["Retreat", :vie, :void, true], ["Disband", :ven, :disbanded, true],
                                 ["Disband", :mun, :disbanded, false], ["Disband", :vie, :disbanded, false]])
    expect(provinces(result)).to match_array(%i[boh sil tri bud])
  end

  it "voids movement orders in a retreat phase and leaves the other units where they stood (AC-5.4)" do
    result = TA.adjudicate(position, [O::Hold.new(power: :germany, at: :boh), O::Hold.new(power: :austria, at: :vie)])
    expect(kinds(result).first(2)).to eq([["Hold", :boh, :void, true], ["Hold", :vie, :void, true]])
    expect(provinces(result)).to include(:boh)
    expect(kinds(result).drop(2).map { |row| row.values_at(0, 2, 3) }.uniq).to eq([["Disband", :disbanded, false]])
  end

  it "voids an order from a power that doesn't own the unit, and keeps the owner's (AC-5.5)" do
    result = TA.adjudicate(position, [rt(:france, :vie, "gal"), rt(:austria, :vie, "tyr")])
    expect(kinds(result).first(2)).to eq([["Retreat", :vie, :void, true], ["Retreat", :vie, :succeeded, true]])
  end

  it "doesn't make a retreat illegal because another unit retreats to the same province (AC-5.6)" do
    orders = [rt(:austria, :vie, "tyr"), rt(:germany, :mun, "tyr")]
    expect(orders.map { |order| TA.check(position, order).legal }).to eq([true, true])
    expect(TA.adjudicate(position, orders).outcomes.first(2).map(&:result)).to eq(%i[bounced bounced])
  end

  it "builds a settled position and sets no paradox (AC-5.7)" do
    owned = TA::Position.from_h(position.to_h.merge("ownership" => { "bud" => "austria" }))
    result = TA.adjudicate(owned, [rt(:austria, :vie, "gal")])
    after = result.position
    expect([after.season, after.year, after.phase]).to eq([:fall, 1901, :retreat])
    expect(after.dislodged_units).to eq([])
    expect(after.standoffs).to eq([])
    expect(after.ownership).to eq(owned.ownership)
    expect(after.units).to include(*owned.units)
    expect(result.paradox).to be(false)
    expect(TA::Adjudication.from_h(JSON.parse(JSON.generate(result.to_h)))).to eq(result)
  end

  it "resolves a settled position to itself, with no outcomes (AC-5.8)" do
    [[], [:gal]].each do |standoffs|
      settled = retreat_position(units: [u(:germany, :army, "boh")], dislodged: [], standoffs: standoffs)
      result = TA.adjudicate(settled, [])
      expect(result.outcomes).to eq([])
      expect(result.position).to eq(retreat_position(units: [u(:germany, :army, "boh")], dislodged: []))
    end
  end

  it "raises for the inputs it refuses (AC-5.9)" do
    adjustment = TA::Position.from_h(position.to_h.merge("phase" => "adjustment"))
    expect { TA.adjudicate(position, [db(:austria, :vie), db(:austria, :vie)]) }.to raise_error(TA::InvalidInput, /austria.*vie/)
    expect { TA.adjudicate(position, [rt(:austria, :vie, "gal"), db(:austria, :vie)]) }.to raise_error(TA::InvalidInput, /austria.*vie/)
    expect { TA.adjudicate(position, [O::Hold.new(power: :austria, at: :vie), rt(:austria, :vie, "gal")]) }.to raise_error(TA::InvalidInput, /austria.*vie/)
    expect { TA.adjudicate(position, [:retreat]) }.to raise_error(TA::InvalidInput, /:retreat/)
    expect { TA.adjudicate(position, nil) }.to raise_error(TA::InvalidInput, /orders/)
    expect { TA.adjudicate(nil, []) }.to raise_error(TA::InvalidInput, /position/)
    expect { TA.adjudicate(adjustment, []) }.to raise_error(TA::InvalidInput, /adjustment/)
  end

  it "voids a retreat order given in a movement phase and changes nothing else (AC-5.10)" do
    start = TA::Map.classic.starting_position
    orders = [O::Move.new(power: :england, at: :lon, destination: L.new(province: :nth))]
    stray = [rt(:england, :wal, "yor"), db(:france, :par)]
    plain = TA.adjudicate(start, orders)
    with = TA.adjudicate(start, orders + stray)
    expect(with.outcomes.select { |o| stray.include?(o.order) }.map(&:result)).to eq(%i[void void])
    expect(with.outcomes.reject { |o| stray.include?(o.order) }).to eq(plain.outcomes)
    expect(with.position).to eq(plain.position)
  end

  it "lets a legal retreat succeed beside an illegal one to the same province, in either order (AC-5.11)" do
    kiel = retreat_position(
      units: [u(:germany, :army, "kie"), u(:germany, :army, "mun"), u(:russia, :army, "pru"), u(:russia, :army, "sil")],
      dislodged: [dislodged_unit(:england, :army, "kie", :ber), dislodged_unit(:germany, :army, "pru", :war)]
    )
    illegal = rt(:england, :kie, "ber")   # the province the attack came from
    legal = rt(:germany, :pru, "ber")
    [[illegal, legal], [legal, illegal]].each do |orders|
      result = TA.adjudicate(kiel, orders)
      expect(result.outcomes.first(2).to_h { |o| [o.order.at, o.result] }).to eq(kie: :void, pru: :succeeded)
      expect(result.position.units).to include(u(:germany, :army, "ber"))
    end
  end
end
```

Run `bundle exec rspec spec/trucebearer/adjudicator/adjudicate_retreat_spec.rb`. Expected: every example that adjudicates a retreat position fails with `TA::InvalidInput: adjudication needs a position in the movement phase, got :retreat`; the AC-5.9 example fails on its first line for the same reason. The AC-5.10 example already passes (from Phase 2 on, `Check::ORDERS` holds eight classes and `Check.reason_for` voids a retreat order in a movement position), and stays as a guard. That is the right reason.

### Step 2: The code

`lib/trucebearer/adjudicator/adjudicate_retreat.rb`:

```ruby
# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: resolves a retreat phase (docs/interface.md `## Retreats`, spec 036). Called by
    # Adjudicate once the input is checked. A legal Retreat succeeds unless another legal Retreat
    # names the same destination province, in which case all of them bounce and their units are
    # disbanded; a dislodged unit with no legal order is disbanded by an implied Disband.
    module AdjudicateRetreat
      module_function

      def build(position, orders)
        reasons = orders.map { |order| Check.reason_for(position, order) }
        legal = orders.zip(reasons).filter_map { |order, reason| order unless reason }
        contested = legal.grep(Order::Retreat).group_by { |order| order.destination.province }
                         .values.select { |group| group.size > 1 }.flatten
        followed = legal.to_h { |order| [order.at, order] }

        outcomes = submitted_outcomes(orders, reasons, contested) + implied_outcomes(position, followed)
        Adjudication.new(outcomes: outcomes, paradox: false,
                         position: next_position(position, legal.grep(Order::Retreat) - contested))
      end

      def submitted_outcomes(orders, reasons, contested)
        orders.zip(reasons).map do |order, reason|
          Outcome.new(order: order, result: result_of(order, reason, contested), submitted: true, dislodged: false)
        end
      end

      def result_of(order, reason, contested)
        return :void if reason
        return :disbanded if order.is_a?(Order::Disband)

        contested.include?(order) ? :bounced : :succeeded
      end

      # One implied Disband for each dislodged unit with no legal order, by province (the
      # position keeps its dislodged units in that order).
      def implied_outcomes(position, followed)
        position.dislodged_units.reject { |entry| followed.key?(entry.unit.location.province) }.map do |entry|
          disband = Order::Disband.new(power: entry.unit.power, at: entry.unit.location.province)
          Outcome.new(order: disband, result: :disbanded, submitted: false, dislodged: false)
        end
      end

      # The units that weren't dislodged, plus each retreater at its destination; nothing is pending.
      def next_position(position, placed)
        moved = placed.map do |order|
          entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
          Unit.new(power: order.power, type: entry.unit.type, location: order.destination)
        end
        Position.new(map: position.map, season: position.season, year: position.year, phase: :retreat,
                     units: position.units + moved, ownership: position.ownership,
                     dislodged_units: [], standoffs: [])
      end
    end
    private_constant :AdjudicateRetreat
  end
end
```

`lib/trucebearer/adjudicator/adjudicate.rb`: change `call` to

```ruby
      def call(position, orders)
        Shape.instance_of!(position, Position, "position")
        Shape.array!(orders, "orders").each do |order|
          next if Check::ORDERS.any? { |klass| order.is_a?(klass) }

          raise InvalidInput, "\"orders\" must hold only the eight order classes, got #{order.inspect}"
        end
        unless %i[movement retreat].include?(position.phase)
          raise InvalidInput, "adjudication needs a position in the movement or retreat phase, got #{position.phase.inspect}"
        end

        repeated = orders.map { |order| [order.power, order.at] }.tally.find { |_, count| count > 1 }
        raise InvalidInput, "#{repeated.first[0]} gave two orders for the province #{repeated.first[1]}" if repeated

        position.phase == :retreat ? AdjudicateRetreat.build(position, orders) : build(position, orders)
      end
```

Add `require_relative "adjudicator/adjudicate_retreat"` before `adjudicate` in `adjudicator.rb`, and update the doc comment on `TA.adjudicate` ("movement or retreat phase"). Edit the existing specs that pinned "a retreat position raises", and no others:

- `spec/trucebearer/adjudicator/adjudicate_examples_spec.rb:50-55`: the title says "and for an adjustment position"; after `retreat = TA.adjudicate(start, []).position` the example expects `TA.adjudicate(retreat, [])` to give `outcomes == []` and a position with no dislodged units, and expects `TA.adjudicate(TA::Position.from_h(retreat.to_h.merge("phase" => "adjustment")), [])` to raise `TA::InvalidInput`.
- `spec/trucebearer/adjudicator/adjudicate_input_spec.rb:14` ("raises for a position that isn't in the movement phase"): delete the `retreat` expectation on line 14 and keep the `adjustment` one on line 15; the title says "movement or retreat phase". Line 32 (`TA.adjudicate(retreat, twice)` raising `/retreat/`): use `adjustment` and `/adjustment/`; a retreat position with two orders for one province now raises the duplicate message, which the new `adjudicate_retreat_spec.rb` pins. Line 34 (`[nil, nil]`) is unchanged.
- `spec/trucebearer/adjudicator/legal_orders_spec.rb`, in the public-surface example edited in Phase 1: add `expect { TA::AdjudicateRetreat }.to raise_error(NameError, /private constant/)`.

Run the new spec (green), then the whole suite. Commit: "Resolve the retreat phase".

---

## Phase 5: The DATC fixtures

**Implements:** FR-4. **Satisfies:** AC-6.1 to AC-6.5.

### Step 1: The loader and its spec, red

`spec/support/datc_retreat.rb`: reads `spec/datc/retreat/*.yml`, reusing `Datc`'s builders (`Datc.build_unit`, `Datc.build_order`, `Datc.build_check`, `Datc.keys!`, `Datc.fail!`); it does not edit `spec/support/datc.rb`.

```ruby
# frozen_string_literal: true

require "yaml"
require_relative "datc"

# Reads the hand-written retreat fixtures in spec/datc/retreat/ (one YAML file per case, named by
# its DATC section number). A fixture starts from the movement phase, so the retreat position is
# produced by TA.adjudicate and checked against what the fixture says.
#
#   case, summary        the section number and a sentence in our own words
#   position.units       the movement position: {power, type, at}
#   orders               the movement orders: [{order: {...}}]
#   dislodged            the retreat position's dislodged units: {power, type, at, from, by_convoy,
#                        options: ["gas", "spa/nc"]}; options are what TA.retreat_options must give
#   standoffs            the provinces left empty by a standoff (default none)
#   retreats             the retreat orders: [{order, check: {legal, reason}, result}]
#   after.units          every unit once the retreat phase is resolved
module DatcRetreat
  Case = Data.define(:id, :position, :orders, :dislodged, :standoffs, :retreats, :after)
  Dislodged = Data.define(:entry, :options)
  Retreat = Data.define(:order, :expected, :result)

  DIR = File.expand_path("../datc/retreat", __dir__)
  IDS = ((1..17).map { |n| "6.H.#{n}" } + ["6.F.7"]).sort.freeze
  TOP_KEYS = %w[case summary position orders dislodged standoffs retreats after].freeze
  TOP_REQUIRED = %w[case summary position orders dislodged after].freeze
  RESULTS = %w[void bounced succeeded disbanded].freeze

  module_function

  def files = Dir[File.join(DIR, "*.yml")].sort

  def load_all = files.map { |path| load_file(path) }

  def load_file(path)
    parse(YAML.safe_load_file(path, permitted_classes: [], aliases: false), File.basename(path, ".yml"))
  end

  def parse(data, name)
    mapping!(data, name, "the file")
    Datc.keys!(data, TOP_KEYS, TOP_REQUIRED, name, "the top level")
    Datc.fail!(name, "\"case\" is #{data["case"].inspect}, which doesn't match the file name") unless data["case"] == name
    position = movement_position(data["position"], name)
    orders = Array(data["orders"]).map do |entry|
      mapping!(entry, name, "an order entry")
      Datc.keys!(entry, %w[order], %w[order], name, "an order entry")
      Datc.build_order(entry["order"], name)
    end
    dislodged = Array(data["dislodged"]).map { |entry| build_dislodged(entry, name) }
                                         .sort_by { |item| item.entry.unit.location.province }
    retreats = Array(data["retreats"]).map { |entry| build_retreat(entry, name) }
    mapping!(data["after"], name, "\"after\"")
    Datc.keys!(data["after"], %w[units], %w[units], name, "\"after\"")
    after = Array(data["after"]["units"]).map { |unit| Datc.build_unit(unit, name) }
    Case.new(id: name, position: position, orders: orders, dislodged: dislodged,
             standoffs: Array(data["standoffs"]).map(&:to_sym).sort, retreats: retreats, after: after)
  end

  def mapping!(value, name, what)
    Datc.fail!(name, "#{what} must be a mapping, got #{value.inspect}") unless value.is_a?(Hash)
  end

  def movement_position(data, name)
    Datc.fail!(name, "\"position\" must be a mapping") unless data.is_a?(Hash)
    Datc.keys!(data, %w[units], %w[units], name, "\"position\"")
    Board.position(*Array(data["units"]).map { |unit| Datc.build_unit(unit, name) })
  rescue TA::InvalidInput => e
    Datc.fail!(name, "bad position: #{e.message}")
  end

  def build_dislodged(entry, name)
    mapping!(entry, name, "a dislodged unit")
    Datc.keys!(entry, %w[power type at from by_convoy options], %w[power type at from options], name, "a dislodged unit")
    unit = Datc.build_unit(entry.slice("power", "type", "at"), name)
    convoy = entry.fetch("by_convoy", false)
    Datc.fail!(name, "\"by_convoy\" must be true or false, got #{convoy.inspect}") unless [true, false].include?(convoy)
    Dislodged.new(entry: TA::DislodgedUnit.new(unit: unit, attacker_from: entry["from"].to_sym, by_convoy: convoy),
                  options: Array(entry["options"]).map { |text| Board.loc(text) })
  rescue TA::InvalidInput => e
    Datc.fail!(name, "bad dislodged unit #{entry.inspect}: #{e.message}")
  end

  def build_retreat(entry, name)
    mapping!(entry, name, "a retreat entry")
    Datc.keys!(entry, %w[order check result], %w[order check result], name, "a retreat entry")
    Datc.fail!(name, "unknown result #{entry["result"].inspect}") unless RESULTS.include?(entry["result"])
    Retreat.new(order: Datc.build_order(entry["order"], name), expected: Datc.build_check(entry["check"], name),
                result: entry["result"].to_sym)
  end

  # What resolving the retreats must give, from the fixture alone: the submitted orders as
  # written, then an implied disband for each dislodged unit that has no legal order.
  def expected_outcomes(kase)
    submitted = kase.retreats.map do |item|
      TA::Outcome.new(order: item.order, result: item.result, submitted: true, dislodged: false)
    end
    legal = kase.retreats.select { |item| item.expected.legal }.map(&:order)
    implied = kase.dislodged.reject do |item|
      unit = item.entry.unit
      legal.any? { |order| order.at == unit.location.province && order.power == unit.power }
    end
    submitted + implied.map do |item|
      unit = item.entry.unit
      TA::Outcome.new(order: O::Disband.new(power: unit.power, at: unit.location.province), result: :disbanded,
                      submitted: false, dislodged: false)
    end
  end

  # The position once the retreat phase is resolved.
  def expected_position(kase)
    TA::Position.from_h(kase.position.to_h.merge("phase" => "retreat", "units" => kase.after.map(&:to_h),
                                                 "dislodged_units" => [], "standoffs" => []))
  end
end
```

`spec/datc/datc_retreat_loader_spec.rb` proves `AC-6.4`: loads a good sample, then a bad sample per rule (an unknown key, a missing `dislodged`, a name that doesn't match the file, an unknown result, an unknown reason, and a non-mapping `after`, `orders` entry, dislodged entry and retreat entry) through `DatcRetreat.parse`, each raising `Datc::FormatError` naming the case; and that `DatcRetreat.files.map` base names equal `DatcRetreat::IDS` (18 files).

`spec/datc/datc_retreat_spec.rb`: for each fixture,

```ruby
RSpec.describe "DATC retreat fixtures" do
  cases = DatcRetreat.load_all

  it "holds exactly the 18 cases" do
    expect(cases.map(&:id)).to eq(DatcRetreat::IDS)
  end

  cases.each do |kase|
    describe kase.id do
      let(:movement) { TA.adjudicate(kase.position, kase.orders) }
      let(:retreat_position) { movement.position }

      it "ends the movement phase in the retreat position the fixture says (AC-6.2)" do
        expect(movement.paradox).to be(false)
        expect(retreat_position.dislodged_units).to eq(kase.dislodged.map(&:entry))
        expect(retreat_position.standoffs).to eq(kase.standoffs)
      end

      it "gives each dislodged unit the options the fixture says" do
        kase.dislodged.each do |item|
          expect(TA.retreat_options(retreat_position, item.entry.unit)).to eq(item.options), item.entry.unit.inspect
        end
      end

      kase.retreats.each_with_index do |item, index|
        it "checks retreat order #{index + 1} (#{item.order.class.name.split("::").last} at #{item.order.at})" do
          expect(TA.check(retreat_position, item.order)).to eq(item.expected)
        end
      end

      it "resolves the retreats with the outcomes and units the fixture says" do
        result = TA.adjudicate(retreat_position, kase.retreats.map(&:order))
        expect(result.outcomes).to eq(DatcRetreat.expected_outcomes(kase))
        expect(result.position).to eq(DatcRetreat.expected_position(kase))
        expect(result.paradox).to be(false)
      end

      it "lists exactly the retreat and disband orders that pass TA.check, for each dislodged unit (AC-4.1)" do
        retreat_position.dislodged_units.each do |entry|
          unit = entry.unit
          at = unit.location.province
          space = [O::Disband.new(power: unit.power, at: at)] +
                  Board.locations.map { |to| O::Retreat.new(power: unit.power, at: at, destination: to) }
          passing = space.select { |order| TA.check(retreat_position, order).legal }
          expect(TA.legal_orders(retreat_position, unit)).to match_array(passing)
        end
      end

      it "gives the same result for the orders given in any order" do
        orders = kase.retreats.map(&:order)
        baseline = TA.adjudicate(retreat_position, orders)
        arrangements = orders.size <= 4 ? orders.permutation.to_a : Array.new(6) { |seed| orders.shuffle(random: Random.new(seed)) }
        arrangements.each do |arranged|
          other = TA.adjudicate(retreat_position, arranged)
          expect([other.outcomes.to_h { |o| [o.order, [o.result, o.submitted]] }, other.position])
            .to eq([baseline.outcomes.to_h { |o| [o.order, [o.result, o.submitted]] }, baseline.position])
        end
      end
    end
  end
end
```

Run `bundle exec rspec spec/datc/datc_retreat_loader_spec.rb spec/datc/datc_retreat_spec.rb`. Expected failures: the loader spec needs no gem change and passes once `DatcRetreat` exists (write the loader spec first and see `NameError`); the fixture spec fails with "holds exactly the 18 cases" because the folder is empty. That is red.

### Step 2: The 18 fixtures

Each fixture is written by hand from the case's position and expected result, in our own words, and named by its section number. The summary line says in a sentence what the case checks; nothing is quoted. Two are shown in full; the table gives the rest. The movement orders listed are the case's orders (a support or a convoy that the movement phase leaves unmatched is still listed). `from`/`by_convoy`, standoffs and options were worked out by hand from `data/maps/classic.yml` and checked against an independent reference run kept outside the repository.

`spec/datc/retreat/6.H.11.yml`:

```yaml
case: "6.H.11"
summary: A unit dislodged by an army that crossed by convoy may retreat to where that army started
position:
  units:
    - {power: france, type: army, at: gas}
    - {power: france, type: army, at: bur}
    - {power: france, type: fleet, at: mao}
    - {power: france, type: fleet, at: wes}
    - {power: france, type: fleet, at: gol}
    - {power: italy, type: army, at: mar}
orders:
  - order: {type: move_via_convoy, power: france, at: gas, to: mar}
  - order: {type: support_move, power: france, at: bur, from: gas, to: mar}
  - order: {type: convoy, power: france, at: mao, from: gas, to: mar}
  - order: {type: convoy, power: france, at: wes, from: gas, to: mar}
  - order: {type: convoy, power: france, at: gol, from: gas, to: mar}
dislodged:
  - {power: italy, type: army, at: mar, from: gas, by_convoy: true, options: [gas, pie, spa]}
retreats:
  - order: {type: retreat, power: italy, at: mar, destination: gas}
    check: {legal: true}
    result: succeeded
after:
  units:
    - {power: france, type: army, at: bur}
    - {power: france, type: fleet, at: gol}
    - {power: france, type: fleet, at: mao}
    - {power: france, type: army, at: mar}
    - {power: france, type: fleet, at: wes}
    - {power: italy, type: army, at: gas}
```

`spec/datc/retreat/6.H.16.yml` (no option, no order):

```yaml
case: "6.H.16"
summary: A unit with no square to go to is disbanded with no order, and the attacker's other coast stays closed
position:
  units:
    - {power: england, type: fleet, at: por}
    - {power: france, type: fleet, at: spa/sc}
    - {power: france, type: fleet, at: mao}
orders:
  - order: {type: move, power: france, at: spa, destination: por}
  - order: {type: support_move, power: france, at: mao, from: spa, to: por}
dislodged:
  - {power: england, type: fleet, at: por, from: spa, options: []}
after:
  units:
    - {power: france, type: fleet, at: mao}
    - {power: france, type: fleet, at: por}
```

(In both files an order's `at` names a province only. The fixture writes the move of the fleet on Spain's south coast as `at: spa`, and the unit list names the coast. The movement `destination` is a location, so a coast is written `spa/sc`; the 6.H.15 retreat names `bul/sc` the same way.)

The other 16 fixtures, each holding exactly the units and orders of its case. `D` is the dislodged units (`at ← from`, options), `S` the standoffs, `R` the retreat orders with their check and result, `A` what changes in the final units (`after.units` lists every unit; the table gives the units of the retreat position and the change).

| Case | D (options) | S | R (check → result) | Final change |
|---|---|---|---|---|
| 6.H.1 | `tri ← tyr` (`adr`, `alb`); `gre ← ion` (`alb`, `bul/sc`) | none | Austria retreat `tri → alb` (legal → bounced); Austria support-move at `ser` from `tri` to `alb` (`wrong_phase` → void); Turkey retreat `gre → alb` (legal → bounced) | both fleets disbanded |
| 6.H.2 | `edi ← lvp` (`cly`, `nth`, `nwg`); `hol ← ruh` (`bel`, `hel`, `nth`); `nwy ← fin` (`bar`, `nth`, `nwg`, `ska`, `stp/nc`) | none | England retreat `nwy → nth` (legal → bounced); Russia retreat `edi → nth` (legal → bounced); Russia support-move at `hol` from `edi` to `nth` (`wrong_phase` → void) | all three disbanded; implied disband for `hol` |
| 6.H.3 | `hol ← ruh` (`bel`) | none | England retreat `hol → yor` (`not_reachable` → void); England convoy at `nth` from `hol` to `yor` (`wrong_phase` → void) | army disbanded |
| 6.H.4 | `hol ← ruh` (`bel`) | none | England retreat `hol → bel` (legal → succeeded); England move at `nth` to `nwg` (`wrong_phase` → void) | army at `bel` |
| 6.H.5 | `ank ← bla` (`arm`) | none | Turkey retreat `ank → bla` (`attacker_province` → void) | fleet disbanded |
| 6.H.6 | `vie ← tri` (`gal`, `tyr`) | `boh` | Italy retreat `vie → boh` (`standoff` → void) | army disbanded |
| 6.H.7 | `boh ← sil` (`gal`, `tyr`); `vie ← tri` (`gal`, `tyr`) | none | Italy retreat `boh → tyr` (legal → bounced); Italy retreat `vie → tyr` (legal → bounced) | both disbanded |
| 6.H.8 | as 6.H.2 | none | England `nwy → nth`, Russia `edi → nth`, Russia `hol → nth` (each legal → bounced) | all three disbanded |
| 6.H.9 | `kie ← hel` (`bal`, `ber`, `hol`); `pru ← ber` (`lvn`, `war`) | none | Germany retreat `kie → ber` (legal → succeeded); Russia disband at `pru` (legal → disbanded) | fleet at `ber`; Russian army gone |
| 6.H.10 | `kie ← ber` (`den`, `hol`, `ruh`); `pru ← war` (`ber`, `lvn`) | none | England retreat `kie → ber` (`attacker_province` → void); Germany retreat `pru → ber` (legal → succeeded) | German army at `ber`; English army disbanded (implied) |
| 6.H.12 | `eng ← bre` (`bel`, `lon`, `pic`, `wal`); `lvp ← edi, by_convoy` (`edi`, `wal`, `yor`) | none | England retreat `lvp → edi` (legal → succeeded); England disband at `eng` (legal → disbanded) | English army at `edi`; fleet gone |
| 6.H.13 | `pic ← par` (`bel`, `bur`) | none | England retreat `pic → lon` (`not_reachable` → void) | army disbanded |
| 6.H.14 | `bur ← mar` (`bel`, `gas`, `par`, `ruh`); `pic ← par` (`bel`) | none | France retreat `bur → bel` (legal → bounced); England retreat `pic → bel` (legal → bounced) | both disbanded |
| 6.H.15 | `con ← bul` (`aeg`, `ank`, `smy`) | none | Turkey retreat `con → bul/sc` (`attacker_province` → void) | fleet disbanded |
| 6.H.17 | `wes ← tys` (`gol`, `naf`) | `spa` | France retreat `wes → spa/sc` (`standoff` → void) | fleet disbanded |
| 6.F.7 | `nth ← ska` (`bel`, `den`, `edi`, `eng`, `hol`, `nwg`, `nwy`, `yor`) | none | England retreat `nth → hol` (legal → succeeded) | English fleet at `hol` |

Movement units and orders of each fixture (the same ones the movement phase of each case lists; `—` marks an implied hold, which is not listed):

- 6.H.1: Austria F `tri`, A `ser`; Turkey F `gre`; Italy A `ven`, A `tyr`, F `ion`, F `aeg`. Orders: Italy support-move `ven` from `tyr` to `tri`; move `tyr → tri`; move `ion → gre`; support-move `aeg` from `ion` to `gre`.
- 6.H.2 and 6.H.8: England A `lvp`, F `yor`, F `nwy`; Germany A `kie`, A `ruh`; Russia F `edi`, A `swe`, A `fin`, F `hol`. Orders: England move `lvp → edi`; support-move `yor` from `lvp` to `edi`; Germany support-move `kie` from `ruh` to `hol`; move `ruh → hol`; Russia support-move `swe` from `fin` to `nwy`; move `fin → nwy`.
- 6.H.3 and 6.H.4: England F `nth`, A `hol`; Germany F `kie`, A `ruh`. Orders: Germany support-move `kie` from `ruh` to `hol`; move `ruh → hol`.
- 6.H.5: Russia F `con`, F `bla`; Turkey F `ank`. Orders: support-move `con` from `bla` to `ank`; move `bla → ank`.
- 6.H.6: Austria A `bud`, A `tri`; Germany A `mun`, A `sil`; Italy A `vie`. Orders: Austria support-move `bud` from `tri` to `vie`; move `tri → vie`; Germany move `mun → boh`; move `sil → boh`.
- 6.H.7: as 6.H.6, plus Italy A `boh`; Germany support-move `mun` from `sil` to `boh`; move `sil → boh` (no `mun → boh`).
- 6.H.9: England F `hel`, F `den`; Germany A `ber`, F `kie`, A `sil`; Russia A `pru`. Orders: England move `hel → kie`; support-move `den` from `hel` to `kie`; Germany move `ber → pru`; support-move `sil` from `ber` to `pru`; Russia move `pru → ber`.
- 6.H.10: England A `kie`; Germany A `ber`, A `mun`, A `pru`; Russia A `war`, A `sil`. Orders: Germany move `ber → kie`; support-move `mun` from `ber` to `kie`; Russia move `war → pru`; support-move `sil` from `war` to `pru`.
- 6.H.12: England A `lvp`, F `iri`, F `eng`, F `nth`; France F `bre`, F `mao`; Russia A `edi`, F `nwg`, F `nao`, A `cly`. Orders: England move-via-convoy `lvp → edi`; convoys at `iri`, `eng`, `nth` from `lvp` to `edi`; France move `bre → eng`; support-move `mao` from `bre` to `eng`; Russia move-via-convoy `edi → lvp`; convoys at `nwg`, `nao` from `edi` to `lvp`; support-move `cly` from `edi` to `lvp`.
- 6.H.13: England A `pic`, F `eng`; France A `par`, A `bre`. Orders: England convoy at `eng` from `pic` to `lon`; France move `par → pic`; support-move `bre` from `par` to `pic`.
- 6.H.14: England A `pic`, F `eng`; France A `par`, A `bre`, A `bur`; Germany A `mun`, A `mar`. Orders: England support-move `eng` from `pic` to `bel`; France move `par → pic`; support-move `bre` from `par` to `pic`; Germany support-move `mun` from `mar` to `bur`; move `mar → bur`.
- 6.H.15: Turkey F `con`; Russia F `bul/ec`, F `bla`. Orders: Russia move `bul/ec → con`; support-move `bla` from `bul` to `con`.
- 6.H.17: France F `mao`, F `gas`, F `wes`; Italy F `tun`, F `tys`. Orders: France move `mao → spa/nc`; move `gas → spa/nc`; Italy support-move `tun` from `tys` to `wes`; move `tys → wes`.
- 6.F.7: England F `nth`, A `lon`; Germany F `hel`, F `ska`. Orders: England convoy `nth` from `lon` to `hol`; move `lon → hol`; Germany support-move `hel` from `ska` to `nth`; move `ska → nth`.

The units after movement (which `after.units` lists with the retreat change applied) are read from the prototype run at write time and checked by eye against the case: for example, 6.H.1's units after movement are Austria A `ser`, Italy A `tri`, A `ven`, F `gre`, F `aeg`. Where the engine's movement phase disagrees with the case's described movement result, the fixture stays as the case says and the disagreement is a bug in a Phase before this one: stop and report it, since the resolver belongs to #39's worker.

Run `bundle exec rspec spec/datc/datc_retreat_spec.rb spec/datc/datc_retreat_loader_spec.rb`: green, and the whole suite green. Commit: "Encode the DATC retreat cases as fixtures".

---

## Phase 6: Random boards against a reference

**Implements:** FR-4. **Satisfies:** AC-7.1, AC-7.2.

### Step 1: The reference and the spec, red

`spec/support/retreat_reference.rb` decides a retreat phase from the rule alone. It uses `Map#adjacent?` and the position, never `TA.check`, `Retreats`, `TA.retreat_options` or `Reach`:

```ruby
# frozen_string_literal: true

require_relative "board"

# A slow, independent reference for a retreat phase (Story 7 of spec 036). It writes the rule of
# docs/interface.md `## Retreats` again from the map's adjacency and the position, and shares no
# code with the gem's retreat logic.
module RetreatReference
  MAP = TA::Map.classic

  module_function

  # May this order stand? An order is legal when its class belongs to a retreat phase, its power
  # owns a dislodged unit at `at`, and (for a retreat) the destination follows the rule.
  def legal?(position, order)
    return false unless position.phase == :retreat && [O::Retreat, O::Disband].include?(order.class)

    entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
    return false unless entry && entry.unit.power == order.power
    return true if order.is_a?(O::Disband)

    open?(position, entry, order.destination)
  end

  def open?(position, entry, to)
    unit = entry.unit
    from = unit.location
    return false if to.province == from.province
    return false if unit.type == :army && to.coast
    return false if unit.type == :fleet && to.coast.nil? != MAP.coasts(to.province).empty?
    return false unless MAP.adjacent?(unit.type, from, to)
    return false if to.province == entry.attacker_from && !entry.by_convoy
    return false if position.units.any? { |other| other.location.province == to.province }

    !position.standoffs.include?(to.province)
  end

  # The results of the submitted orders, then the implied disbands, and the units that stand
  # afterwards. Returns [[class, at, result, submitted], ...] and a list of unit hashes.
  def run(position, orders)
    legal = orders.select { |order| legal?(position, order) }
    claims = legal.grep(O::Retreat).group_by { |order| order.destination.province }
    placed = claims.values.select { |group| group.size == 1 }.flatten
    rows = orders.map do |order|
      result = if !legal.include?(order) then :void
               elsif order.is_a?(O::Disband) then :disbanded
               elsif placed.include?(order) then :succeeded
               else :bounced
               end
      [order.class, order.at, result, true]
    end
    rows += position.dislodged_units.reject { |entry| legal.any? { |order| order.at == entry.unit.location.province } }
                     .map { |entry| [O::Disband, entry.unit.location.province, :disbanded, false] }
    units = position.units.map(&:to_h) + placed.map do |order|
      entry = position.dislodged_units.find { |candidate| candidate.unit.location.province == order.at }
      TA::Unit.new(power: order.power, type: entry.unit.type, location: order.destination).to_h
    end
    [rows, units.sort_by { |unit| unit["location"]["province"] }]
  end
end
```

`spec/trucebearer/adjudicator/retreat_random_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/retreat_boards"
require_relative "../../support/retreat_reference"

# Random retreat phases against an independent reference (Story 7 of spec 036).
RSpec.describe "TA.adjudicate on random retreat phases" do
  boards = RetreatBoards.boards(adjudicated: 100, built: 80, seed: 361)
  rows = boards.map { |position, orders| RetreatReference.run(position, orders).first }

  def coast_clash?(orders)
    orders.grep(O::Retreat).group_by { |order| order.destination.province }.values
          .any? { |group| group.size > 1 && group.map { |order| order.destination.coast }.uniq.size > 1 }
  end

  it "covers bounces, void orders, convoyed attacks, split coasts and coast clashes (AC-7.1)" do
    expect(boards.size).to eq(180)
    expect(boards.count { |position, _| position.dislodged_units.any?(&:by_convoy) }).to be >= 10
    expect(boards.count { |position, _| position.dislodged_units.any? { |entry| entry.unit.location.coast } }).to be >= 10
    expect(rows.count { |list| list.any? { |row| row[2] == :bounced } }).to be >= 15
    expect(rows.count { |list| list.any? { |row| row[2] == :void && row[3] } }).to be >= 30
    expect(rows.count { |list| list.any? { |row| row[2] == :succeeded } }).to be >= 30
    expect(boards.each_with_index.count { |(_, orders), index| coast_clash?(orders) && rows[index].count { |row| row[2] == :bounced } >= 2 }).to be >= 5
  end

  it "gives the outcomes and the units the reference gives (AC-7.1, AC-7.2)" do
    boards.each_with_index do |(position, orders), index|
      result = TA.adjudicate(position, orders)
      reference_rows, units = RetreatReference.run(position, orders)
      actual = result.outcomes.map { |outcome| [outcome.order.class, outcome.order.at, outcome.result, outcome.submitted] }
      expect(actual).to eq(reference_rows), "board #{index}"
      expect(result.position.units.map(&:to_h)).to eq(units), "board #{index}"
      expect(result.position.units.map { |unit| unit.location.province }.tally.values.max).to eq(1), "board #{index}"
      expect(result.paradox).to be(false)
    end
  end
end
```

The thresholds are the spec's coverage floor, fixed by the plan. The plan review ran this corpus (seed 361): 46 boards with a convoyed attack, 29 with a fleet on a split coast, 23 with a bounce, 134 with a void order, 49 with a success and 19 coast clashes with two bounces, and no disagreement with the reference. If the seeded corpus falls short of one, change the seed or the counts in `RetreatBoards` until it meets them; never lower a threshold.

Run: green at once if Phases 1 to 4 are right (the reference is independent, so a disagreement is a real bug, in the code or the reference: find which by reading the failing board's position, not by editing either to match). To prove the spec can fail, change the reference's `claims` grouping to group by `order.destination` (the location) instead of its province, run, see the coast-clash boards fail, and revert; record that in the commit message.

Time the file (it ran in about 2 seconds on the plan review's machine). If it takes over 8 seconds, reduce `built:` (keeping every threshold and keeping `adjudicated:` at 100, which AC-7.1 asks for). Commit: "Check random retreat phases against a reference".

---

## Phase 7: The record

**Implements:** FR-6. **Satisfies:** AC-9.1 to AC-9.6, AC-8.4 (the surface pins were edited in Phases 1 and 4).

### Step 1: The examples spec, red

`spec/trucebearer/adjudicator/retreat_examples_spec.rb` runs every Ruby example of the new `## Retreats` section, built as the document builds it (the document is written in Step 2 from these same lines). It uses `vienna` and its adjudication from "The next position" as the base.

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Every Ruby example in docs/interface.md under "## Retreats" (AC-9.1), built as the document builds it.
RSpec.describe "docs/interface.md examples: retreats" do
  let(:vienna) do
    TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, ownership: {},
                     dislodged_units: [], standoffs: [],
                     units: [TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie)),
                             TA::Unit.new(power: :germany, type: :army, location: L.new(province: :boh)),
                             TA::Unit.new(power: :germany, type: :army, location: L.new(province: :tyr))])
  end
  let(:retreat) do
    TA.adjudicate(vienna, [O::Hold.new(power: :austria, at: :vie),
                           O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
                           O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)]).position
  end
  let(:austrian_army) { TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie)) }
  let(:convoyed) do
    TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :retreat, ownership: {}, standoffs: [],
                     units: [TA::Unit.new(power: :france, type: :army, location: L.new(province: :mar)),
                             TA::Unit.new(power: :france, type: :army, location: L.new(province: :bur))],
                     dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar)),
                                                             attacker_from: :gas, by_convoy: true)])
  end
  let(:italian_army) { TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar)) }

  it "gives the hash forms of the two retreat-phase orders" do
    expect(O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal)).to_h)
      .to eq("format" => 1, "type" => "retreat", "power" => "austria", "at" => "vie",
             "destination" => { "province" => "gal", "coast" => nil })
    expect(O::Disband.new(power: :austria, at: :vie).to_h)
      .to eq("format" => 1, "type" => "disband", "power" => "austria", "at" => "vie")
  end

  it "lists where a dislodged unit may retreat to" do
    expect(retreat.phase).to eq(:retreat)
    expect(TA.retreat_options(retreat, austrian_army)).to eq([L.new(province: :bud), L.new(province: :gal), L.new(province: :tri)])
    expect(TA.retreat_options(retreat, TA::Unit.new(power: :germany, type: :army, location: L.new(province: :tyr)))).to eq([])
  end

  it "offers the origin of a convoyed attack, and closes a standoff province" do
    expect(TA.retreat_options(convoyed, italian_army)).to eq([L.new(province: :gas), L.new(province: :pie), L.new(province: :spa)])
    by_land = TA::Position.from_h(convoyed.to_h.merge("dislodged_units" => [convoyed.dislodged_units.first.to_h.merge("by_convoy" => false)]))
    expect(TA.retreat_options(by_land, italian_army)).to eq([L.new(province: :pie), L.new(province: :spa)])
    contested = TA::Position.from_h(convoyed.to_h.merge("standoffs" => ["pie"]))
    expect(TA.retreat_options(contested, italian_army)).to eq([L.new(province: :gas), L.new(province: :spa)])
  end

  it "lists the legal orders, the disband first" do
    listed = TA.legal_orders(retreat, austrian_army)
    expect(listed.first).to eq(O::Disband.new(power: :austria, at: :vie))
    expect(listed.drop(1).map { |order| order.destination.province }).to eq(%i[bud gal tri])
    expect(TA.legal_orders(retreat, TA::Unit.new(power: :germany, type: :army, location: L.new(province: :tyr)))).to eq([])
  end

  it "checks retreat orders" do
    to = ->(province) { O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: province)) }
    expect(TA.check(retreat, to.(:bud)).legal).to be(true)
    expect(TA.check(retreat, to.(:boh)).reasons).to eq([:attacker_province])
    expect(TA.check(retreat, to.(:tyr)).reasons).to eq([:occupied])
    expect(TA.check(retreat, to.(:par)).reasons).to eq([:not_reachable])
    expect(TA.check(retreat, O::Disband.new(power: :austria, at: :vie)).legal).to be(true)
    expect(TA.check(retreat, O::Hold.new(power: :austria, at: :vie)).reasons).to eq([:wrong_phase])
    expect(TA.check(vienna, to.(:gal)).reasons).to eq([:wrong_phase])
  end

  it "resolves a retreat phase" do
    moved = TA.adjudicate(retreat, [O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal))])
    expect(moved.outcomes.map(&:result)).to eq([:succeeded])
    expect(moved.position.units.any? { |unit| unit.power == :austria && unit.location.province == :gal }).to be(true)
    expect([moved.position.phase, moved.position.dislodged_units, moved.position.standoffs, moved.paradox]).to eq([:retreat, [], [], false])
    gone = TA.adjudicate(retreat, [])
    expect(gone.outcomes).to eq([TA::Outcome.new(order: O::Disband.new(power: :austria, at: :vie), result: :disbanded,
                                                 submitted: false, dislodged: false)])
    expect(gone.position.units.any? { |unit| unit.power == :austria }).to be(false)
  end

  it "bounces retreats to one province, whatever the coasts" do
    clash = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, ownership: {}, standoffs: [], units: [],
                             dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :russia, type: :fleet, location: L.new(province: :bla)), attacker_from: :ank, by_convoy: false),
                                               TA::DislodgedUnit.new(unit: TA::Unit.new(power: :turkey, type: :fleet, location: L.new(province: :aeg)), attacker_from: :ion, by_convoy: false)])
    both = TA.adjudicate(clash, [O::Retreat.new(power: :russia, at: :bla, destination: L.new(province: :bul, coast: :ec)),
                                 O::Retreat.new(power: :turkey, at: :aeg, destination: L.new(province: :bul, coast: :sc))])
    expect(both.outcomes.map(&:result)).to eq(%i[bounced bounced])
    expect(both.position.units).to eq([])
  end

  it "no longer raises for a retreat position, and still raises for an adjustment one" do
    expect(TA.adjudicate(retreat, []).position.dislodged_units).to eq([])
    adjustment = TA::Position.from_h(retreat.to_h.merge("phase" => "adjustment"))
    expect { TA.adjudicate(adjustment, []) }.to raise_error(TA::InvalidInput)
  end
end
```

Run: green as soon as Phases 1 to 4 are in, because the examples spec doesn't read the document; the document and the spec are kept equal by this plan's draft below and by the review (as for the earlier sections).

### Step 2: The documents

**`docs/interface.md`: the new `## Retreats` section.** Replace the placeholder lines under `## Retreats` with the text below, written to the style of the sections around it. (The examples are the lines of the spec above; their expected values come from a passing run of it.)

````markdown
## Retreats

*Arrives in 0.3.0.*

After a movement phase, `TA.adjudicate` returns a position in the retreat phase (see [The next position](#the-next-position)): its `dislodged_units` holds every unit that must retreat, and its `standoffs` every province left empty by a standoff. This section says what a dislodged unit may do there and how the phase is resolved. The three entry points of the movement phase look at the position's `phase`: `TA.check` and `TA.legal_orders` take retreat-phase orders, and `TA.adjudicate` resolves the phase. One more entry point, `TA.retreat_options`, lists where a unit may go. Only a dislodged unit has orders in this phase.

The examples use `vienna` and `result`, from [The next position](#the-next-position): Germany's army from Bohemia dislodged Austria's army in Vienna. They also use these two names:

```ruby
retreat = result.position                         # the retreat position that adjudication gave
austrian_army = TA::Unit.new(power: :austria, type: :army, location: L.new(province: :vie))
```

### Retreat orders

Two more classes of `TA::Order`, with the fields and hash form of the other orders (`format`, `type`, `power`, `at`). `at` is the province the unit was dislodged from.

- `TA::Order::Retreat`, type `"retreat"`, with `destination`: a location field, so a fleet names the coast it goes to, as for a move.
- `TA::Order::Disband`, type `"disband"`: the unit is removed. A unit that gets no legal order is disbanded anyway; the order exists so that a player can choose it and the result can say so.

```ruby
O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal)).to_h
# => {"format" => 1, "type" => "retreat", "power" => "austria", "at" => "vie", "destination" => {"province" => "gal", "coast" => nil}}
O::Disband.new(power: :austria, at: :vie).to_h
# => {"format" => 1, "type" => "disband", "power" => "austria", "at" => "vie"}
```

### The rule for a retreat

A dislodged unit may retreat to a location when all of these hold. Each failing one gives the reason in brackets, and they are tried in this order.

1. It isn't the unit's own province (`:own_province`).
2. The unit can reach it in one step by its own movement: an army by land, a fleet from the coast it stands on. A convoy never carries a retreat (`:not_reachable`; DATC 6.H.13).
3. The coast fits, as for a move: an army names none (`:coast_not_allowed`), and a fleet going to a split-coast province names a coast it can reach (`:coast_required`, `:coast_unreachable`).
4. It isn't the province the attack came from (`:attacker_province`; DATC 6.H.5, 6.H.10), unless the attack came by convoy, when that province is open like any other (`by_convoy`; DATC 6.H.11, 6.H.12). The whole province is closed, so both coasts are (DATC 6.H.15, 6.H.16).
5. No unit of `units` stands there (`:occupied`).
6. It isn't a province left empty by a standoff (`:standoff`; DATC 6.H.6). A standoff closes the whole province, so both coasts of a split-coast province are closed (DATC 6.H.17).

### `TA.retreat_options(position, unit)`

Returns the locations the unit may retreat to under the rule above, as an `Array` of `TA::Location`, sorted by province and then coast. `unit` is a unit that a dislodged-unit entry of the position holds (same power, type and location). An empty list means the unit has nowhere to go and will be disbanded (DATC 6.H.16). It is `[]`, never an error, when the position isn't in the retreat phase or the unit isn't one of its dislodged units; a unit in `units` is not. An argument that isn't a `TA::Position` or a `TA::Unit` raises `TA::InvalidInput`.

```ruby
TA.retreat_options(retreat, austrian_army)
# => [L.new(province: :bud), L.new(province: :gal), L.new(province: :tri)]   # Bohemia is the attacker's, Tyrolia is occupied
```

An attack that came by convoy leaves its origin open, and a standoff closes a province:

```ruby
convoyed = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :retreat, ownership: {}, standoffs: [],
  units: [TA::Unit.new(power: :france, type: :army, location: L.new(province: :mar)),
          TA::Unit.new(power: :france, type: :army, location: L.new(province: :bur))],
  dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar)),
                                          attacker_from: :gas, by_convoy: true)])
italian_army = TA::Unit.new(power: :italy, type: :army, location: L.new(province: :mar))
TA.retreat_options(convoyed, italian_army)
# => [L.new(province: :gas), L.new(province: :pie), L.new(province: :spa)]   # Burgundy is occupied
```

### Checking a retreat order

`TA.check(position, order)` takes `Order::Retreat` and `Order::Disband` besides the six movement orders. Every order first needs a position in the phase its class belongs to (the six movement orders to a movement phase, `Retreat` and `Disband` to a retreat phase), then a dislodged unit at `at`, and that unit to belong to `power`. The reasons are in the table under [Rejection reasons](#rejection-reasons). For a retreat order, `:no_such_unit` means no dislodged unit stands at `at`, so a unit that wasn't dislodged is `:no_such_unit` too. A `Retreat` is legal exactly when its destination is one of the unit's retreat options.

```ruby
to = ->(province) { O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: province)) }
TA.check(retreat, to.(:bud)).legal                                  # => true
TA.check(retreat, to.(:boh)).reasons                                # => [:attacker_province]
TA.check(retreat, to.(:tyr)).reasons                                # => [:occupied]
TA.check(retreat, to.(:par)).reasons                                # => [:not_reachable]
TA.check(retreat, O::Disband.new(power: :austria, at: :vie)).legal  # => true
TA.check(retreat, O::Hold.new(power: :austria, at: :vie)).reasons   # => [:wrong_phase]   (no supports, convoys or other moves in a retreat phase)
TA.check(vienna, to.(:gal)).reasons                                 # => [:wrong_phase]
```

### Legal orders in a retreat position

For a dislodged unit of a retreat position, `TA.legal_orders(position, unit)` is the `Disband` first (the order the unit follows when nobody orders it), then one `Retreat` for each option, by destination province and then coast. It agrees with `TA.check` exactly, as in the movement phase. For a unit that isn't a dislodged unit of the position, or in any other phase than a movement or a retreat phase, the list is empty.

```ruby
TA.legal_orders(retreat, austrian_army).first        # => O::Disband.new(power: :austria, at: :vie)
TA.legal_orders(retreat, austrian_army).drop(1).map { _1.destination.province }   # => [:bud, :gal, :tri]
```

### Adjudicating a retreat phase

`TA.adjudicate(position, orders)` takes a position in the retreat phase and any orders, and returns a `TA::Adjudication`. Each dislodged unit follows its owner's legal order for it, or else an implied `Disband`. Legal `Retreat` orders that name the same destination province all fail, even when they name different coasts (DATC 6.H.7, 6.H.8). An order that fails checking is void and takes no part, so an illegal retreat never makes a legal one fail (DATC 6.H.10). A movement order given in a retreat phase is void (DATC 6.H.1, 6.H.2, 6.H.4).

- `outcomes`: one for each order passed in, in the order given, then one implied `Disband` for each dislodged unit with no legal order, sorted by province, with `submitted: false`.
- A `Retreat` outcome is `:void`, `:bounced` (another unit retreats to the same province, so all of them are disbanded) or `:succeeded`. A `Disband` outcome is `:void` or `:disbanded`. Every `dislodged` flag is `false`: nothing is dislodged in a retreat phase.
- `paradox` is `false`.
- `position`: the same season, year and phase `:retreat`; `units` holds every unit that wasn't dislodged and each unit that retreated, at its destination; `dislodged_units` and `standoffs` are empty; `ownership` is unchanged. A retreat-phase position with an empty `dislodged_units` is the "retreat phase is over" state: resolving it gives the same units and no outcomes. The next season, phase and year, and the change of supply-center ownership after a fall, come from #38; that step takes this position.

It raises `TA::InvalidInput` for an argument of the wrong class, for a position in the adjustment phase (until the adjustment phase arrives), and for two orders from one power that name the same province, whatever their classes. Nothing else raises.

```ruby
moved = TA.adjudicate(retreat, [O::Retreat.new(power: :austria, at: :vie, destination: L.new(province: :gal))])
moved.outcomes.map(&:result)                                  # => [:succeeded]
moved.position.units.any? { _1.power == :austria && _1.location.province == :gal }   # => true
[moved.position.phase, moved.position.dislodged_units, moved.position.standoffs, moved.paradox]   # => [:retreat, [], [], false]
gone = TA.adjudicate(retreat, [])                             # no order: the unit is disbanded
gone.outcomes
# => [TA::Outcome.new(order: O::Disband.new(power: :austria, at: :vie), result: :disbanded, submitted: false, dislodged: false)]

clash = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, ownership: {}, standoffs: [], units: [],
  dislodged_units: [TA::DislodgedUnit.new(unit: TA::Unit.new(power: :russia, type: :fleet, location: L.new(province: :bla)), attacker_from: :ank, by_convoy: false),
                    TA::DislodgedUnit.new(unit: TA::Unit.new(power: :turkey, type: :fleet, location: L.new(province: :aeg)), attacker_from: :ion, by_convoy: false)])
TA.adjudicate(clash, [O::Retreat.new(power: :russia, at: :bla, destination: L.new(province: :bul, coast: :ec)),
                      O::Retreat.new(power: :turkey, at: :aeg, destination: L.new(province: :bul, coast: :sc))]).outcomes.map(&:result)
# => [:bounced, :bounced]   # both coasts are one province
```

### DATC scope for retreats

Retreats give the DATC v3.4 preferred results for the retreat cases 6.H.1 to 6.H.17 and for the retreat step of 6.F.7. Each is a fixture that starts from the movement phase, so the retreat position it uses is the one `TA.adjudicate` gives. A retreat order is encoded as a `Retreat` (or a `Disband`), and a movement-class order given in a retreat phase as the movement order it is.
````

**`docs/interface.md`: the other sentences that become false (AC-9.2).** Edit exactly these, and nothing else in the file:

- Releases table: `Retreats | 0.3.0` (it says `0.3` today).
- `- `result`: one of ...` line of `TA::Outcome` (`interface.md:480`): add `` `:disbanded` `` at the end of the list, so it reads `... `:given`, `:disrupted` or `:disbanded``. (The outcome spec compares this line with `Outcome::RESULTS`; Phase 1 Step 2 already changes both.)
- "Province fields and location fields": `Move#destination` and `Retreat#destination` are the location fields.
- `TA::Order`: "holds the eight order classes"; the types list adds `"retreat"` and `"disband"`; add `#### TA::Order::Retreat` and `#### TA::Order::Disband` that point at `## Retreats`.
- `TA::Outcome`: `order` is one of the eight order classes; `submitted: false` is an implied hold or an implied disband.
- "Impossible objects": the Outcome examples add a `Retreat` or `Disband` outcome with `dislodged: true`, an implied outcome that is neither a held `Hold` nor a disbanded `Disband`; the sentence that names the three rule-only messages stays true because the new message names the order.
- "Rejection reasons": the Retreat and Disband rows were added in Phase 2 Step 3. In "What each reason means": `:wrong_phase` reads "the order's class doesn't belong to the position's phase: a movement order belongs to a movement phase, a retreat or disband order to a retreat phase. No other reason is ever given alongside it"; `:no_such_unit` adds "for a retreat or disband order, no dislodged unit stands there"; `:own_province`, `:not_reachable`, `:coast_not_allowed`, `:coast_required` and `:coast_unreachable` each add "or a retreat" beside "move"; add `:attacker_province`, `:occupied` and `:standoff` with their meaning from the rule above.
- "Legal orders": the empty-list bullet reads "empty when the position isn't in a movement or retreat phase, or the unit isn't on the board (for a retreat position, isn't a dislodged unit of it)"; add a pointer to `## Retreats`.
- "When each order type is legal": the lead sentence says the six movement orders need a movement-phase position, and a pointer to `## Retreats` for the other two.
- "Adjudicating a movement phase": the three raise cases become "a position that isn't in the movement or retreat phase"; replace the example `TA.adjudicate(result.position, [])  # raises ...   # a retreat position` with one that raises for an adjustment position and a sentence that a retreat position is resolved (see `## Retreats`); "an element of `orders` isn't one of the six order classes" becomes "eight".
- "Outcomes": `:bounced` adds "or a retreat that failed because another retreat took the same province"; "no two different conditions share a symbol" says it holds within an order class. "Terms used in adjudication", "Void orders" and the `:void` text: "implied hold" gets "in a movement phase".
- "The next position": the last sentence ("0.3 will replace this ...") says the real next phase is #38, and that `adjudicate` also resolves the retreat phase.
- "DATC scope": drop the retreat step of 6.F.7 from the exceptions and add one line pointing at `## Retreats` for 6.H.
- "Errors": the wrong-class list adds `TA.retreat_options`; "raised for ... from 0.2.0, adjudicating a position that isn't in the movement phase" reads "movement or retreat phase"; the sentence "Once positions and orders have been built without raising, checking and listing legal orders raise nothing else..." adds `TA.retreat_options`.

**`docs/ruleset.md`.** Add these rows (own words, numbers only): 6.H.1 to 6.H.4 (a retreat phase takes only retreat and disband orders; any other order is void); 6.H.13 and 6.H.14 (a convoy or support from the movement phase gives a retreat nothing); 6.H.7 and 6.H.8 (legal retreats to one province all fail, even on different coasts, and the units are disbanded); 4.B.2 and 4.B.6 applied to retreats (the strict coast rule, as for moves); 6.H.10 (an illegal retreat order is void, so it never bounces a legal one); our own choice for the explicit `Disband`, for a retreat order that fails checking being treated as no order (the unit is disbanded), and for the result symbols (a bounced retreat is `:bounced`, and the unit is disbanded; `:disbanded` is the new symbol); 6.H.16 (a unit with no option is disbanded with no order, and the app skips entering orders for it). Bring up to date: the 4.E.2 row ("ten result symbols"), the 4.A.5 row (drop "so the 0.3 retreat logic can allow it"; say `TA.retreat_options` allows it), and the 4.E.1 and 4.E.3 rows (the unit holds "in a movement phase"; in a retreat phase it is disbanded). Add one line under "Departures": none for retreats.

**`CHANGELOG.md`.** Under "Unreleased → Added": the two order classes, `TA.retreat_options`, the retreat phase in `TA.check`, `TA.legal_orders` and `TA.adjudicate`, the `:disbanded` result, the three reasons, the 18 fixtures (#36). Under "Changed": `TA.adjudicate` on a retreat position no longer raises; `TA.legal_orders` lists orders for a dislodged unit in a retreat position; `:bounced` can mean a disbanded unit; `:wrong_phase` is wider, and `TA.check` and `TA.adjudicate` accept the two new classes (#36).

Update the header comment of `interface_examples_spec.rb` to say the retreat examples run in `retreat_examples_spec.rb`.

### Step 3: Verify and commit

Run `bundle exec rspec` (whole suite, once). Expected: all green; the example count is the old total plus the new files'. Record the counts and the run time. Commit the documents: "Document the retreat phase in the interface and the ruleset".

### Step 4: The Interface change Issue (at the pull request)

Open one Issue from `.github/ISSUE_TEMPLATE/interface-change.md` (the template adds its own label; add `web` too), titled "Interface change: retreat phases in the adjudicator (0.3.0)", listing: `TA.adjudicate` now takes a retreat-phase position (it raised before); `TA.legal_orders` lists orders in a retreat position (it was empty); `:bounced` can mean a disbanded unit; `:wrong_phase` is wider; `TA.check` and `TA.adjudicate` accept eight order classes; and the additions (two classes, `TA.retreat_options`, `:disbanded`, three reasons). Link it from the pull request. Push over https, as the coordinator said: `git push https://github.com/plainprogrammer/trucebearer.git adjudicator/36-retreats`, and bring `main` in with `git fetch https://github.com/plainprogrammer/trucebearer.git main` then a merge of `FETCH_HEAD`, without changing remotes or git config.

---

## Verification gate (every "Done when" item)

| Done when | Proved by |
|---|---|
| Every DATC 6.H case is a fixture in our own words and passes | `bundle exec rspec spec/datc/datc_retreat_spec.rb spec/datc/datc_retreat_loader_spec.rb` (18 fixtures, plus the loader checks) |
| Retreat options, checking, legal orders and resolving are built test-first | The red commits and the red runs recorded in each phase's commit message; `bundle exec rspec spec/trucebearer/adjudicator/retreat_options_spec.rb spec/trucebearer/adjudicator/check_retreat_spec.rb spec/trucebearer/adjudicator/legal_orders_retreat_spec.rb spec/trucebearer/adjudicator/adjudicate_retreat_spec.rb spec/trucebearer/adjudicator/retreat_random_spec.rb spec/trucebearer/adjudicator/retreat_values_spec.rb` |
| `interface.md` and `ruleset.md` are updated | `retreat_examples_spec.rb`, the `outcome_spec.rb`, `check_reasons_spec.rb` and `legal_orders_spec.rb` pins that read the document, and the implementation review's read of both documents against Story 9 |
| `bundle exec rspec` passes; the gem's CI linter | `bundle exec rspec` in `adjudicator/` (the gem has no linter; CI runs `bundle exec rspec` only) |
| Only `adjudicator/` changed | `git diff --name-only main...HEAD` lists paths under `adjudicator/` only |

## Self-review

- **Spec coverage:** FR-1 (Phase 1 Step 2), FR-2 (Phase 1 Step 3), FR-3 (Phases 2 and 3), FR-4 (Phases 4 to 6), FR-5 (Phases 1 and 2), FR-6 and AC-9.x (Phase 7). AC-4.1 over the fixture positions is the extra example in `datc_retreat_spec.rb` (Phase 5), over random positions the agreement example (Phase 3). Every AC of Stories 1 to 9 has a named spec, fixture or review item above; AC-6.5, AC-9.2 to AC-9.6 are review items.
- **Placeholders:** none. Every spec file is written out; the 18 fixtures are two full files and a table that holds each case's exact units, orders, dislodged units, options, standoffs, retreat orders, checks, results and final change; the interface section is drafted in full, and the other document edits name the sentence they change.
- **Type consistency:** `Retreats.options(position, unit)`, `Retreats.legal_orders(position, unit)`, `Retreats.reason(position, order)`, `Retreats.destination_reason(position, entry, destination)`, `Retreats.order?(order)`, `Check.coast_reason(unit, destination, coasts)`, `AdjudicateRetreat.build(position, orders)`, `Retreating.dislodged_unit(power, type, at, from, by_convoy:)` and `RetreatBoards.boards(count, seed:)` are used with these signatures in every phase.
