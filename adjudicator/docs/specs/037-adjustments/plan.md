# Implementation Plan: Adjudicate adjustment phases

**Spec:** `docs/specs/037-adjustments/spec.md` (v1.1.1, Approved)
**Issue:** #37 **Branch:** `adjudicator/37-adjustments`

## Global Constraints

- Work only under `adjudicator/`. The "Interface change" Issue (label `web`) is opened with the pull request, never a file in `web/`.
- Test first: every step writes the spec, runs it red for the right reason, then writes the code, then green. The baseline is `bundle exec rspec` in `adjudicator/`: 3049 examples, 0 failures (run on the branch before any edit). The gem has no linter.
- Run specs one process at a time. Fixtures and spec comments cite case numbers only: never quote the DATC. No name contains or echoes the game's trademarked name or its three-letter prefix.
- Commit once per step that ends green, one git operation per shell call, messages in plain imperative sentences ending with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. The only red commit is the first spec of Phase 1 (as in spec 036); every other "write the spec, red" step is committed together with the code that turns it green.
- Style of the gem files: `# frozen_string_literal: true`, `module Trucebearer; module Adjudicator`, internal modules `private_constant`.

## Goal

Add the adjustment phase to the three phase-dispatching entry points (`TA.check`, `TA.legal_orders`, `TA.adjudicate`) and add `TA.adjustment_counts`, `TA.capture_centers` and `TA.legal_builds`, one new order class `Order::Build`, one new value object `TA::AdjustmentCount`, five rejection reasons and one result symbol (`:ignored`). Every 6.I and 6.J case and 6.B.14 pass as fixtures.

## Pre-implementation gates

- **Simplicity (at most 3 components).** Three new internal files carry the feature: `adjustment_count.rb` (value object), `adjustments.rb` (the rule: counts, capture, reasons, legal orders) and `adjudicate_adjustment.rb` (resolution and civil disorder). `Check`, `LegalOrders`, `Adjudicate`, `Outcome`, `Adjudication`, `Order` and `CheckResult` each gain a few lines. This mirrors spec 036 (`Retreats`, `AdjudicateRetreat`).
- **Anti-abstraction.** No wrappers: `Adjustments.reason` is the one place the build and disband rule lives, and `Check`, `legal_builds` and `legal_orders` all call it (FR-4). The distance search is a small private function.
- **Integration first.** The contract is `interface.md`; the reasons table and the examples are read by specs (`ReasonsTable`, the examples spec), so the document edits ride with the code in Phases 3 and 8.

## Decisions the plan settles (the spec left them open)

1. **Order file names.** New specs are `spec/trucebearer/adjudicator/adjustment_counts_spec.rb`, `capture_centers_spec.rb`, `build_order_spec.rb`, `check_adjustment_spec.rb`, `legal_builds_spec.rb`, `adjudicate_adjustment_spec.rb`, `adjustment_values_spec.rb`, `adjustment_random_spec.rb`, `adjustment_examples_spec.rb`; `spec/datc/datc_adjustment_spec.rb`, `datc_adjustment_loader_spec.rb`. Support files: `spec/support/adjusting.rb`, `datc_adjustment.rb`, `adjustment_boards.rb`, `adjustment_reference.rb`.
2. **`Order.define` gains `defaults:`** (only `Build` uses it, for `coast: nil`). `validate!`, `hash_form` and `field_from` gain the `unit_type` and `coast` kinds; a `nil` coast serialises as `nil` (the old `to_h` would give `{}`).
3. **`AdjustmentCount` is not `Marshalable`** and has no `to_h`: it is a query result (spec D3). Its constructor checks the invariant.
4. **`Adjudication.check_list!` takes the position** so it can read the phase. It runs after the existing checks, so existing error messages and their order don't change.
5. **The seven powers come from `Map.classic.powers`** (already sorted by id), so `adjustment_counts` is sorted for free.
6. **Existing assertions replaced** (spec AC-3.9, AC-5.6, AC-6.17). Each is named in the phase that changes it: `check_retreat_spec.rb:51`, `legal_orders_spec.rb:55` and `:224`, `adjudicate_input_spec.rb:14` and `:31` and `:96`, `adjudicate_retreat_spec.rb:107`, `adjudicate_examples_spec.rb:50`, `retreat_examples_spec.rb:92`, `outcome_spec.rb:39`, `check_result_spec.rb:41` and `:92`, `check_reasons_spec.rb:46`, and the example name at `check_retreat_spec.rb:98` ("isn't one of the nine classes").

## Files

| File | Action | Responsibility |
|---|---|---|
| `lib/trucebearer/adjudicator/adjustment_count.rb` | create | `AdjustmentCount` value object |
| `lib/trucebearer/adjudicator/adjustments.rb` | create | counts, capture, build and disband reasons, legal builds and disband |
| `lib/trucebearer/adjudicator/adjudicate_adjustment.rb` | create | resolving the phase, civil disorder |
| `lib/trucebearer/adjudicator/order.rb` | modify | `Build`, `unit_type`/`coast` field kinds, `defaults:` |
| `lib/trucebearer/adjudicator/check_result.rb` | modify | five reasons |
| `lib/trucebearer/adjudicator/check.rb` | modify | nine classes, route build and adjustment disband |
| `lib/trucebearer/adjudicator/legal_orders.rb` | modify | dispatch for `:adjustment` |
| `lib/trucebearer/adjudicator/outcome.rb` | modify | `Build`, `:ignored`, nine classes |
| `lib/trucebearer/adjudicator/adjudication.rb` | modify | phase-aware validation |
| `lib/trucebearer/adjudicator/adjudicate.rb` | modify | `:adjustment` dispatch, duplicates exempt |
| `lib/trucebearer/adjudicator.rb` | modify | requires and three entry points |
| `spec/**` | create/modify | as named in each phase |
| `spec/datc/adjustment/*.yml` | create | 20 fixtures |
| `docs/interface.md`, `docs/ruleset.md`, `CHANGELOG.md` | modify | Phase 8 |

---

## Phase 1: The first spec, `AdjustmentCount` and the counts

**Implements:** FR-2. **Satisfies:** AC-1.1 to AC-1.3, AC-2.6 (counts), AC-9.3.

### Step 1: The first spec, red, committed alone

Create `spec/support/adjusting.rb`:

```ruby
# frozen_string_literal: true

require_relative "board"
require_relative "retreating"

# Builders for the adjustment specs: an adjustment-phase position made by hand, and its orders.
module Adjusting
  module_function

  # A fall 1901 adjustment position: `units` is a list of Board.unit values, `ownership` {center => power}.
  def adjustment_board(units: [], ownership: {}, season: :fall)
    TA::Position.new(map: "classic", season: season, year: 1901, phase: :adjustment, units: units,
                     ownership: ownership, dislodged_units: [], standoffs: [])
  end

  def bd(power, at, type, coast = nil) = O::Build.new(power: power, at: at, unit_type: type, coast: coast)
  def count_of(position, power) = TA.adjustment_counts(position).find { |entry| entry.power == power }
end

RSpec.configure { |config| config.include Adjusting }
```

Create `spec/trucebearer/adjudicator/adjustment_counts_spec.rb` (the first example is AC-1.1):

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# TA.adjustment_counts (Story 1 of spec 037). The first example is the first spec of the feature.
RSpec.describe "TA.adjustment_counts" do
  let(:six_j_one) do
    adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")],
                     ownership: { par: :france })
  end

  it "counts a power that must disband one unit, and lists all seven powers (AC-1.1)" do
    counts = TA.adjustment_counts(six_j_one)
    expect(counts.map(&:power)).to eq(%i[austria england france germany italy russia turkey])
    expect(counts.find { _1.power == :france })
      .to eq(TA::AdjustmentCount.new(power: :france, centers: 1, units: 2, builds: 0, disbands: 1))
    (counts - [counts.find { _1.power == :france }]).each do |entry|
      expect([entry.centers, entry.units, entry.builds, entry.disbands]).to eq([0, 0, 0, 0])
    end
  end

  it "counts a power that may build one unit (AC-1.2)" do
    position = adjustment_board(units: [Board.unit(:germany, :army, "pru"), Board.unit(:germany, :army, "sil")],
                                ownership: { kie: :germany, mun: :germany, war: :germany })
    expect(count_of(position, :germany)).to eq(TA::AdjustmentCount.new(power: :germany, centers: 3, units: 2, builds: 1, disbands: 0))
  end

  it "has neither builds nor disbands when centers equal units (AC-1.3)" do
    position = adjustment_board(units: [Board.unit(:italy, :army, "rom")], ownership: { rom: :italy })
    expect(count_of(position, :italy).then { [_1.builds, _1.disbands] }).to eq([0, 0])
  end

  it "answers for a position of any phase and doesn't count dislodged units (AC-1.1)" do
    movement = Board.position(Board.unit(:france, :army, "par"))
    expect(count_of(movement, :france).units).to eq(1)
    retreat = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [Board.unit(:france, :army, "par")],
                               ownership: { par: :france }, standoffs: [],
                               dislodged_units: [TA::DislodgedUnit.new(unit: Board.unit(:france, :army, "pic"), attacker_from: :bel, by_convoy: false)])
    expect(count_of(retreat, :france)).to eq(TA::AdjustmentCount.new(power: :france, centers: 1, units: 1, builds: 0, disbands: 0))
  end

  it "refuses an argument that isn't a position, naming it (AC-2.6)" do
    expect { TA.adjustment_counts(nil) }.to raise_error(TA::InvalidInput, /position.*nil/)
    expect { TA.adjustment_counts("x") }.to raise_error(TA::InvalidInput, /"x"/)
  end
end
```

Run `bundle exec rspec spec/trucebearer/adjudicator/adjustment_counts_spec.rb`: it fails with `NoMethodError: undefined method 'adjustment_counts'` (and `uninitialized constant ... AdjustmentCount`). Commit "Write the first adjustment count spec".

### Step 2: `AdjustmentCount`, red then green

Add `spec/trucebearer/adjudicator/adjustment_values_spec.rb` with the `AdjustmentCount` part (AC-9.3); the rest of the file is added in Phases 2 and 5:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# The value objects the adjustment phase adds or widens (Story 9 of spec 037).
RSpec.describe "adjustment value objects" do
  describe TA::AdjustmentCount do
    def count(**fields) = described_class.new(**{ power: :france, centers: 1, units: 2, builds: 0, disbands: 1 }.merge(fields))

    it "is immutable and compares by value (AC-9.3)" do
      expect(count).to be_frozen
      expect(count).to eq(count)
      expect { count.instance_variable_set(:@units, 9) }.to raise_error(FrozenError)
    end

    it "refuses numbers that break the rule: builds is centers - units when positive, disbands the other way (AC-9.3)" do
      [{ builds: 1 }, { disbands: 0 }, { centers: 2, units: 2, disbands: 1 }, { centers: 3, units: 1, builds: 1, disbands: 0 },
       { centers: -1 }, { units: -1 }, { centers: 1.0 }, { units: "2" }, { power: :nobody }, { power: "france" },
       { centers: 1, units: 2, builds: 1, disbands: 1 }].each do |bad|
        expect { count(**bad) }.to raise_error(TA::InvalidInput), bad.inspect
      end
    end

    it "accepts the three shapes: owed builds, owed disbands, nothing owed (AC-9.3)" do
      expect(count(centers: 3, units: 1, builds: 2, disbands: 0).builds).to eq(2)
      expect(count(centers: 1, units: 4, builds: 0, disbands: 3).disbands).to eq(3)
      expect(count(centers: 2, units: 2, builds: 0, disbands: 0).builds).to eq(0)
    end
  end
end
```

Run red (`uninitialized constant ... AdjustmentCount`). Create `lib/trucebearer/adjudicator/adjustment_count.rb`:

```ruby
# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # What one power's adjustment phase asks of it: how many supply centers it owns, how many units
    # it has, and the builds or disbands that follow. A read-only query result derived from a
    # position (docs/interface.md, "Adjustments"): it has no hash form and no format.
    AdjustmentCount = Data.define(:power, :centers, :units, :builds, :disbands) do
      def initialize(power:, centers:, units:, builds:, disbands:)
        Shape.symbol_of(power, Shape::POWERS, "power", "power")
        { centers: centers, units: units, builds: builds, disbands: disbands }.each do |name, value|
          Shape.integer!(value, name.to_s)
          raise InvalidInput, "#{name.inspect} must be 0 or more, got #{value.inspect}" if value.negative?
        end
        unless builds == [centers - units, 0].max && disbands == [units - centers, 0].max
          raise InvalidInput, "builds must be centers - units and disbands units - centers, whichever is positive, got #{[centers, units, builds, disbands].inspect}"
        end

        super
      end
    end
  end
end
```

### Step 3: the counts, green

Create `lib/trucebearer/adjudicator/adjustments.rb` with the counts only (the rest is added in Phases 2 to 4):

```ruby
# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: the adjustment rule (docs/interface.md `## Adjustments`, spec 037). Counts, the
    # capture of centers after a fall, the reasons a build or a disband may not stand, and the
    # legal builds and disbands. `reason` is the one place a build or disband is judged, so
    # checking and the legal lists can't disagree.
    module Adjustments
      MAP = Map.classic

      module_function

      # TA.adjustment_counts: one AdjustmentCount for each power, sorted by power.
      def counts(position)
        Shape.instance_of!(position, Position, "position")
        MAP.powers.map { |power| count_for(position, power.id) }
      end

      # One power's count. `reason` calls this for every order, so it works out one power only.
      def count_for(position, power)
        centers = position.ownership.count { |_, owner| owner == power }
        units = position.units.count { |unit| unit.power == power }
        AdjustmentCount.new(power: power, centers: centers, units: units,
                            builds: [centers - units, 0].max, disbands: [units - centers, 0].max)
      end
    end
    private_constant :Adjustments
  end
end
```

In `lib/trucebearer/adjudicator.rb` add `require_relative "adjudicator/adjustment_count"` right after the `position` require (it needs only `Shape`), and `require_relative "adjudicator/adjustments"` after the `retreats` require (it needs `Map`, `Position`, `AdjustmentCount`). Phase 5 adds `adjudicate_adjustment` before the `adjudicate` require. Add the entry point:

```ruby
    # How many units each power may build or must disband (docs/interface.md, "Adjustments"): seven
    # AdjustmentCount values sorted by power. Works for a position of any phase.
    def self.adjustment_counts(position) = Adjustments.counts(position)
```

Run `bundle exec rspec spec/trucebearer/adjudicator/adjustment_counts_spec.rb spec/trucebearer/adjudicator/adjustment_values_spec.rb`: green. Run the full suite once: the only failure allowed is the surface pin at `legal_orders_spec.rb:224` (it lists `TA.constants`, which now holds `:AdjustmentCount`, and `singleton_methods`); update that example now to `contain_exactly(:check, :legal_orders, :adjudicate, :retreat_options, :adjustment_counts)` and the constants list with `:AdjustmentCount` (the pins are finished in Phases 2, 4 and 8 as the surface grows; keep the example green at every commit). Commit "Add adjustment counts".

---

## Phase 2: `Order::Build` and `TA.capture_centers`

**Implements:** FR-1, FR-3. **Satisfies:** AC-2.1 to AC-2.5, AC-3.7, AC-9.1.

### Step 1: `Order::Build`, red then green

Create `spec/trucebearer/adjudicator/build_order_spec.rb`:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Order::Build (Stories 3 and 9 of spec 037).
RSpec.describe TA::Order::Build do
  let(:fleet_build) { described_class.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc) }
  let(:army_build) { described_class.new(power: :russia, at: :mos, unit_type: :army) }

  it "has the hash form of the interface, a nil coast staying nil (AC-9.1)" do
    expect(fleet_build.to_h).to eq("format" => 1, "type" => "build", "power" => "russia", "at" => "stp",
                                   "unit_type" => "fleet", "coast" => "sc")
    expect(army_build.to_h).to eq("format" => 1, "type" => "build", "power" => "russia", "at" => "mos",
                                  "unit_type" => "army", "coast" => nil)
  end

  it "round-trips through JSON and TA::Order.from_h, and survives Marshal (AC-9.1)" do
    [fleet_build, army_build].each do |order|
      expect(TA::Order.from_h(JSON.parse(JSON.generate(order.to_h)))).to eq(order)
      expect(described_class.from_h(order.to_h)).to eq(order)
      expect(Marshal.load(Marshal.dump(order))).to eq(order)
      expect(order).to be_frozen
    end
  end

  it "is built for an army that names a coast and for a fleet that names none: checking judges them (AC-3.7)" do
    expect { described_class.new(power: :russia, at: :stp, unit_type: :army, coast: :nc) }.not_to raise_error
    expect { described_class.new(power: :russia, at: :stp, unit_type: :fleet) }.not_to raise_error
  end

  it "refuses a coast the province doesn't have, an unknown unit type and fields of the wrong kind (AC-3.7)" do
    bad = [{ at: :mos, unit_type: :fleet, coast: :nc }, { at: :stp, unit_type: :fleet, coast: :ec },
           { at: :stp, unit_type: :tank }, { at: :stp, unit_type: "fleet" }, { at: :stp, unit_type: :fleet, coast: "sc" },
           { at: :xyz, unit_type: :army }, { at: "mos", unit_type: :army }, { at: :mos, unit_type: nil }]
    bad.each do |fields|
      expect { described_class.new(power: :russia, **fields) }.to raise_error(TA::InvalidInput), fields.inspect
    end
    expect { described_class.new(power: :nobody, at: :mos, unit_type: :army) }.to raise_error(TA::InvalidInput)
  end

  it "raises on a wrong or missing key, a missing format and a type of another class (AC-9.1)" do
    good = army_build.to_h
    expect { described_class.from_h(good.reject { |key, _| key == "coast" }) }.to raise_error(TA::InvalidInput, /coast/)
    expect { described_class.from_h(good.merge("extra" => 1)) }.to raise_error(TA::InvalidInput, /extra/)
    expect { described_class.from_h(good.reject { |key, _| key == "format" }) }.to raise_error(TA::InvalidInput, /format/)
    expect { described_class.from_h(good.merge("type" => "hold")) }.to raise_error(TA::InvalidInput, /type/)
    expect { described_class.from_h(good.merge("unit_type" => "tank")) }.to raise_error(TA::InvalidInput, /tank/)
    expect { described_class.from_h(good.merge("coast" => "xx")) }.to raise_error(TA::InvalidInput, /xx/)
    expect { TA::Order.from_h(good.merge("type" => "built")) }.to raise_error(TA::InvalidInput, /built/)
  end

  it "leaves the hash form of the eight earlier classes as it was (AC-9.1)" do
    expect(TA::Order::Hold.new(power: :england, at: :lon).to_h).to eq("format" => 1, "type" => "hold", "power" => "england", "at" => "lon")
    expect(TA::Order::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas)).to_h)
      .to eq("format" => 1, "type" => "retreat", "power" => "italy", "at" => "mar", "destination" => { "province" => "gas", "coast" => nil })
    expect(TA::Order::Disband.new(power: :italy, at: :mar).to_h).to eq("format" => 1, "type" => "disband", "power" => "italy", "at" => "mar")
  end
end
```

Run: red, `uninitialized constant TA::Order::Build`. Edit `lib/trucebearer/adjudicator/order.rb`:

```ruby
      # Internal: the coasts any province has, for reading a "coast" from a hash form.
      COASTS = Map.classic.provinces.flat_map(&:coasts).uniq.freeze

      def self.define(type, *own_fields, defaults: {})
        klass = Data.define(:power, :at, *own_fields)
        klass.class_eval do
          include Shape::Marshalable
          define_method(:initialize) do |**given|
            super(**defaults.merge(given))
            Order.validate!(self)
          end
          define_method(:to_h) { Order.hash_form(type, self) }
          define_singleton_method(:from_h) { |hash| Order.build(self, type, hash) }
        end
        TYPES[type] = klass
      end
```

`validate!` gains two arms before the `else`:

```ruby
          when :unit_type then Shape.symbol_of(value, Shape::UNIT_TYPES, "unit_type", "unit type")
          when :coast then check_coast!(order, value)
```

and a new method:

```ruby
      # Internal: a build's coast is nil or a coast its province has (as a Location checks).
      def self.check_coast!(order, value)
        return if value.nil?
        raise InvalidInput, "\"coast\" must be a Symbol or nil, got #{value.inspect}" unless value.is_a?(Symbol)
        return if Map.classic.coasts(order.at).include?(value)

        raise InvalidInput, "province #{order.at.inspect} has no coast #{value.inspect}"
      end
```

`hash_form` becomes:

```ruby
        fields = order.class.members.to_h do |name|
          value = order.public_send(name)
          [name.to_s, case value when Symbol then value.to_s when nil then nil else value.to_h end]
        end
```

`field_from` gains:

```ruby
        when :unit_type then Shape.text_of(value, Shape::UNIT_TYPES, "unit_type", "unit type")
        when :coast then value.nil? ? nil : Shape.text_of(value, COASTS, "coast", "coast")
```

and below the existing definitions: `Build = define("build", :unit_type, :coast, defaults: { coast: nil })`; `private_constant :COASTS` next to `private_constant :TYPES`. Update the header comment to "The nine orders". `Check::ORDERS` and the "nine order classes" messages are changed in Phase 3 (with the routing that judges a `Build`), not here, so that no `Build` is ever accepted by `TA.check` before it is judged. Run the new spec: green; run `bundle exec rspec spec/trucebearer/adjudicator/order_spec.rb spec/trucebearer/adjudicator/marshal_spec.rb`: green. Add a `Build` with a coast and one without to the `objects` list of `marshal_spec.rb`, so it gets the full set of Marshal examples (round trip, a tampered payload raising, hooks hidden). If an earlier spec pins a message that includes "eight", update its text. Commit "Add the build order".

### Step 2: `TA.capture_centers`, red then green

Create `spec/trucebearer/adjudicator/capture_centers_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# TA.capture_centers (Story 2 of spec 037).
RSpec.describe "TA.capture_centers" do
  let(:fall) do
    adjustment_board(units: [Board.unit(:germany, :army, "bel"), Board.unit(:france, :army, "mun"),
                             Board.unit(:england, :fleet, "nth"), Board.unit(:italy, :army, "boh")],
                     ownership: { mun: :germany, ber: :germany, par: :france }).then do |position|
      TA::Position.from_h(position.to_h.merge("phase" => "retreat"))
    end
  end

  it "gives a center to the power whose unit stands in it (AC-2.1)" do
    owned = TA.capture_centers(fall).ownership
    expect(owned[:bel]).to eq(:germany)
    expect(owned[:mun]).to eq(:france)
  end

  it "leaves a center without a unit with its owner, and never owns a province that is no center (AC-2.2)" do
    owned = TA.capture_centers(fall).ownership
    expect([owned[:ber], owned[:par]]).to eq(%i[germany france])
    expect(owned.key?(:boh)).to be(false)
    expect(owned.key?(:nth)).to be(false)
    expect(owned.keys.sort).to eq(%i[bel ber mun par])
  end

  it "returns a spring position unchanged (AC-2.3)" do
    spring = TA::Position.from_h(fall.to_h.merge("season" => "spring"))
    expect(TA.capture_centers(spring)).to eq(spring)
  end

  it "changes nothing but ownership, and a dislodged unit captures nothing (AC-2.4)" do
    dislodged = TA::DislodgedUnit.new(unit: Board.unit(:austria, :army, "tri"), attacker_from: :ven, by_convoy: false)
    position = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat,
                                units: [Board.unit(:italy, :army, "tri")], ownership: { tri: :austria },
                                dislodged_units: [dislodged], standoffs: [:gal])
    result = TA.capture_centers(position)
    expect(result.ownership).to eq(tri: :italy)
    expect(result.to_h.except("ownership")).to eq(position.to_h.except("ownership"))
    stale = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [],
                             ownership: { tri: :austria }, dislodged_units: [dislodged], standoffs: [])
    expect(TA.capture_centers(stale).ownership).to eq(tri: :austria)
    expect(position.ownership).to eq(tri: :austria)
  end

  it "feeds the counts after a fall that the movement and retreat phases played (AC-2.5)" do
    movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                units: [Board.unit(:france, :army, "bur"), Board.unit(:france, :army, "pic"),
                                        Board.unit(:france, :army, "par"), Board.unit(:france, :fleet, "bre"),
                                        Board.unit(:germany, :army, "bel")],
                                ownership: { par: :france, bre: :france, mar: :france, spa: :france, bel: :germany }.merge(ber: :germany, kie: :germany, mun: :germany),
                                dislodged_units: [], standoffs: [])
    moved = TA.adjudicate(movement, [O::Hold.new(power: :germany, at: :bel),
                                     O::Move.new(power: :france, at: :pic, destination: L.new(province: :bel)),
                                     O::SupportMove.new(power: :france, at: :bur, from: :pic, to: :bel)])
    settled = TA.adjudicate(moved.position, []).position
    after = TA.capture_centers(settled)
    before_counts = TA.adjustment_counts(movement).find { _1.power == :france }
    after_counts = TA.adjustment_counts(after).find { _1.power == :france }
    expect(after.ownership[:bel]).to eq(:france)
    expect([before_counts.centers, before_counts.units]).to eq([4, 4])
    expect([after_counts.centers, after_counts.units, after_counts.builds, after_counts.disbands]).to eq([5, 4, 1, 0])
  end

  it "refuses an argument that isn't a position, naming it (AC-2.6)" do
    expect { TA.capture_centers(nil) }.to raise_error(TA::InvalidInput, /position.*nil/)
  end
end
```

(In AC-2.5's board France owns Paris, Brest, Marseilles and Spain, has four units, and so owes nothing; its supported army takes Belgium, Germany's army there is disbanded by the implied `Disband` of the retreat phase, `TA.capture_centers` gives Belgium to France, and the count becomes 5 centers, 4 units, 1 build.) Run: red, `NoMethodError: undefined method 'capture_centers'`. Add to `adjustments.rb`:

```ruby
      # TA.capture_centers: in a fall, each center holding a unit goes to that unit's power
      # (docs/interface.md `## Adjustments`). A spring position comes back as it is.
      def capture_centers(position)
        Shape.instance_of!(position, Position, "position")
        return position unless position.season == :fall

        taken = position.units.to_h { |unit| [unit.location.province, unit.power] }.slice(*Shape::SUPPLY_CENTERS)
        Position.new(map: position.map, season: position.season, year: position.year, phase: position.phase,
                     units: position.units, ownership: position.ownership.merge(taken),
                     dislodged_units: position.dislodged_units, standoffs: position.standoffs)
      end
```

and to `adjudicator.rb`:

```ruby
    # Updates supply-center ownership after a fall (docs/interface.md, "Adjustments"): each center that
    # holds a unit goes to that unit's power. A spring position is returned unchanged.
    def self.capture_centers(position) = Adjustments.capture_centers(position)
```

Green. Update the surface pin (`:capture_centers`). Commit "Add capturing centers after a fall".

---

## Phase 3: Checking builds and disbands

**Implements:** FR-4 (check), FR-6 (reasons). **Satisfies:** AC-3.1 to AC-3.6, AC-3.8, AC-3.9, AC-4.1 to AC-4.3, AC-9.4.

### Step 1: The spec, red

Create `spec/trucebearer/adjudicator/check_adjustment_spec.rb`. Positions (all `adjustment_board`, fall 1901) and the table of one example per reason:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"
require_relative "../../support/reasons_table"

# TA.check for builds, and for disbands in an adjustment position (Stories 3 and 4 of spec 037).
RSpec.describe "TA.check in the adjustment phase" do
  def verdict(position, order) = Board.verdict(position, order)

  # Russia owns its four home centers and has no unit: four builds due.
  let(:russia) do
    adjustment_board(ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia })
  end
  # France owns Paris and has two armies: one disband due.
  let(:france) do
    adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")], ownership: { par: :france })
  end

  describe "a legal build (AC-3.1)" do
    it "is legal for an army in an owned empty home center, a fleet on a coast, and a fleet naming a split coast" do
      [bd(:russia, :mos, :army), bd(:russia, :sev, :army), bd(:russia, :sev, :fleet),
       bd(:russia, :stp, :army), bd(:russia, :stp, :fleet, :nc), bd(:russia, :stp, :fleet, :sc)].each do |order|
        expect(TA.check(russia, order)).to eq(TA::CheckResult.new(legal: true, reasons: [])), order.inspect
      end
    end
  end

  describe "one example of each reason (AC-3.2)" do
    let(:movement) { Board.position }
    let(:retreat) { TA::Position.from_h(russia.to_h.merge("phase" => "retreat")) }
    let(:balanced) { adjustment_board(units: [Board.unit(:russia, :army, "mos")], ownership: { mos: :russia }) }
    let(:occupied) { adjustment_board(units: [Board.unit(:germany, :army, "mos")], ownership: { mos: :russia, sev: :russia }) }
    let(:cases) do
      {
        wrong_phase: [movement, bd(:russia, :mos, :army)],
        no_builds_due: [balanced, bd(:russia, :mos, :army)],
        not_home_center: [russia, bd(:russia, :bel, :army)],
        center_not_owned: [adjustment_board(ownership: { mos: :russia, war: :russia }), bd(:russia, :sev, :army)],
        occupied: [occupied, bd(:russia, :mos, :army)],
        fleet_not_allowed: [russia, bd(:russia, :mos, :fleet)],
        coast_not_allowed: [russia, bd(:russia, :stp, :army, :nc)],
        coast_required: [russia, bd(:russia, :stp, :fleet)]
      }
    end

    it "gives exactly that one reason" do
      expect(cases.keys).to eq(ReasonsTable.row("Build"))
      cases.each { |reason, (position, order)| expect(verdict(position, order)).to eq([reason]), reason.to_s }
    end
  end

  describe "the precedence (AC-3.3)" do
    # Each pair of neighbouring reasons that one build can fail together. Fleet-not-allowed, coast-not-allowed
    # and coast-required are about different unit types and a fleet can't be built inland with a coast, so
    # those three exclude each other and each is pinned by its own example in the table above.
    it "gives the first reason when a build fails two conditions at once" do
      row = ReasonsTable.row("Build")
      balanced = adjustment_board(units: [Board.unit(:russia, :army, "mos")], ownership: { mos: :russia })
      unowned_and_occupied = adjustment_board(units: [Board.unit(:germany, :army, "sev")], ownership: { mos: :russia, war: :russia })
      inland_and_occupied = adjustment_board(units: [Board.unit(:germany, :army, "mos")], ownership: { mos: :russia, sev: :russia })
      pairs = [[:no_builds_due, :not_home_center, balanced, bd(:russia, :bel, :army)],
               [:not_home_center, :center_not_owned, russia, bd(:russia, :bur, :army)],
               [:center_not_owned, :occupied, unowned_and_occupied, bd(:russia, :sev, :army)],
               [:occupied, :fleet_not_allowed, inland_and_occupied, bd(:russia, :mos, :fleet)]]
      pairs.each do |first, second, position, order|
        expect(row.index(first)).to be < row.index(second)
        expect(verdict(position, order)).to eq([first]), "#{first} before #{second}"
      end
    end

    it "never gives :wrong_phase with another reason (AC-3.3)" do
      expect(verdict(Board.position, bd(:germany, :bel, :fleet))).to eq([:wrong_phase])
    end
  end

  describe "the DATC build cases, one illegal build each (AC-3.4)" do
    it "gives the reasons the cases need: 6.I.2, 6.I.3, 6.I.4, 6.I.5, 6.I.6 and 6.B.14" do
      expect(verdict(adjustment_board(ownership: { mos: :russia }), bd(:russia, :mos, :fleet))).to eq([:fleet_not_allowed])
      expect(verdict(adjustment_board(units: [Board.unit(:germany, :army, "ber")], ownership: { ber: :germany, war: :germany }),
                     bd(:germany, :ber, :army))).to eq([:occupied])
      expect(verdict(adjustment_board(units: [Board.unit(:russia, :fleet, "stp/sc")], ownership: { mos: :russia, stp: :russia }),
                     bd(:russia, :stp, :fleet, :nc))).to eq([:occupied])
      expect(verdict(adjustment_board(units: [Board.unit(:germany, :fleet, "bal")], ownership: { hol: :germany, war: :germany }),
                     bd(:germany, :ber, :army))).to eq([:center_not_owned])
      expect(verdict(adjustment_board(units: [Board.unit(:germany, :army, "hol")], ownership: { war: :germany, hol: :germany }),
                     bd(:germany, :war, :army))).to eq([:not_home_center])
      expect(verdict(adjustment_board(ownership: { stp: :russia }), bd(:russia, :stp, :fleet))).to eq([:coast_required])
    end
  end

  it "is occupied by a unit of another power, and by a unit on the other coast (AC-3.6)" do
    foreign = adjustment_board(units: [Board.unit(:germany, :army, "mos")], ownership: { mos: :russia, war: :russia })
    expect(verdict(foreign, bd(:russia, :mos, :army))).to eq([:occupied])
    other_coast = adjustment_board(units: [Board.unit(:russia, :fleet, "stp/nc")], ownership: { stp: :russia, mos: :russia })
    expect(verdict(other_coast, bd(:russia, :stp, :fleet, :sc))).to eq([:occupied])
  end

  describe "a build in another phase, and other classes in this one (AC-3.5)" do
    it "is :wrong_phase in a movement and a retreat position" do
      retreat = TA::Position.from_h(russia.to_h.merge("phase" => "retreat"))
      [Board.position, retreat].each { |position| expect(verdict(position, bd(:russia, :mos, :army))).to eq([:wrong_phase]) }
    end

    it "is :wrong_phase for each movement order and a Retreat in an adjustment position" do
      orders = [O::Hold.new(power: :france, at: :par), O::Move.new(power: :france, at: :par, destination: L.new(province: :bur)),
                O::MoveViaConvoy.new(power: :france, at: :par, to: :bur), O::SupportHold.new(power: :france, at: :par, target: :pic),
                O::SupportMove.new(power: :france, at: :par, from: :pic, to: :bur), O::Convoy.new(power: :france, at: :par, from: :pic, to: :bur),
                O::Retreat.new(power: :france, at: :par, destination: L.new(province: :bur))]
      orders.each { |order| expect(verdict(france, order)).to eq([:wrong_phase]), order.class.to_s }
    end
  end

  describe "a disband in an adjustment position (Story 4)" do
    it "is legal for a unit of a power with disbands due (AC-4.1)" do
      expect(verdict(france, db(:france, :par))).to eq([])
      expect(verdict(france, db(:france, :pic))).to eq([])
    end

    it "gives the four reasons in the order of the table (AC-4.2)" do
      expect(ReasonsTable.row("Disband (adjustment)")).to eq(%i[no_such_unit foreign_unit no_disbands_due])
      expect(verdict(Board.position(Board.unit(:france, :army, "par")), db(:france, :par))).to eq([:wrong_phase])
      expect(verdict(france, db(:france, :gol))).to eq([:no_such_unit])
      expect(verdict(france, db(:germany, :par))).to eq([:foreign_unit])
      balanced = adjustment_board(units: [Board.unit(:france, :army, "par")], ownership: { par: :france })
      expect(verdict(balanced, db(:france, :par))).to eq([:no_disbands_due])
      # precedence: no unit before no disbands due, foreign before no disbands due
      expect(verdict(balanced, db(:france, :gol))).to eq([:no_such_unit])
      expect(verdict(balanced, db(:germany, :par))).to eq([:foreign_unit])
    end

    it "is judged as spec 036 says in a retreat position, and a unit of units is :no_such_unit there (AC-4.2)" do
      retreat = TA::Position.from_h(france.to_h.merge("phase" => "retreat"))
      expect(verdict(retreat, db(:france, :par))).to eq([:no_such_unit])
    end

    it "looks at one order only: the DATC 6.J.1 orders are each legal alone, the missing unit is not (AC-4.3)" do
      expect(verdict(france, db(:france, :pic))).to eq([])
      expect(verdict(france, db(:france, :par))).to eq([])
      expect(verdict(france, db(:france, :gol))).to eq([:no_such_unit])
    end
  end

  it "refuses a value that isn't an order of the nine classes, and a position that isn't a Position (AC-3.8)" do
    expect { TA.check(russia, nil) }.to raise_error(TA::InvalidInput, /nine/)
    expect { TA.check(russia, "build") }.to raise_error(TA::InvalidInput, /nine/)
    expect { TA.check(nil, bd(:russia, :mos, :army)) }.to raise_error(TA::InvalidInput, /position/)
  end
end
```

The spec reads `ReasonsTable.row("Build")` and `"Disband (adjustment)"` from `interface.md`, so Step 3 adds those rows (the spec is red until then, and for `uninitialized` reasons first). Replace the one existing assertion `check_retreat_spec.rb:51`: the example "gives wrong_phase for every class in an adjustment position (AC-3.6)" loops over `[rt(...), db(...), Hold]`; change the list to `[rt(:italy, :mar, "spa"), O::Hold.new(power: :italy, at: :mar)]` and rename it "gives wrong_phase for a retreat and a movement order in an adjustment position"; the `Disband` in an adjustment position is covered by `check_adjustment_spec.rb`. Run `bundle exec rspec spec/trucebearer/adjudicator/check_adjustment_spec.rb`: red (`wrong_phase` everywhere, and the missing table rows). Do not commit yet: Step 2 turns it green.

### Step 2: The code, green

`check_result.rb`: append the five reasons to `REASONS`, after `standoff`:

```ruby
      attacker_province occupied standoff
      no_builds_due not_home_center center_not_owned fleet_not_allowed no_disbands_due
```

Add to `adjustments.rb`:

```ruby
      # The first failing condition's reason for a Build, or for a Disband in a position that is
      # (or isn't) in the adjustment phase; nil when the order is legal.
      def reason(position, order)
        return :wrong_phase unless position.phase == :adjustment

        order.is_a?(Order::Build) ? build_reason(position, order) : disband_reason(position, order)
      end

      def build_reason(position, order)
        return :no_builds_due unless count_for(position, order.power).builds.positive?

        province = MAP.province(order.at)
        return :not_home_center unless province.home == order.power
        return :center_not_owned unless position.ownership[order.at] == order.power
        return :occupied if position.units.any? { |unit| unit.location.province == order.at }
        return :fleet_not_allowed if order.unit_type == :fleet && province.type == :inland
        return :coast_not_allowed if order.unit_type == :army && order.coast

        :coast_required if order.unit_type == :fleet && !province.coasts.empty? && order.coast.nil?
      end

      def disband_reason(position, order)
        unit = position.units.find { |candidate| candidate.location.province == order.at }
        return :no_such_unit unless unit
        return :foreign_unit unless unit.power == order.power

        :no_disbands_due unless count_for(position, order.power).disbands.positive?
      end
```

`check.rb`: add `Order::Build` to `ORDERS`, change the message in `call` (and the ones in `adjudicate.rb` and `outcome.rb`) to "nine order classes", and in `reason_for` add as the first line:

```ruby
        if order.is_a?(Order::Build) || (order.is_a?(Order::Disband) && position.phase == :adjustment)
          return Adjustments.reason(position, order)
        end
```

and update the comment above `reason_for`. (A `Disband` in a movement position still reaches `Retreats.reason`, which gives `:wrong_phase`; in a retreat position it is judged by spec 036's rule.) (`adjustments` is already required since Phase 1.)

### Step 3: The reasons table and the reasons specs

In `docs/interface.md`, "Rejection reasons": add two rows after the `Disband` row and rename it:

```
| Disband | none further |
| Build | `:wrong_phase`, `:no_builds_due`, `:not_home_center`, `:center_not_owned`, `:occupied`, `:fleet_not_allowed`, `:coast_not_allowed`, `:coast_required` |
| Disband (adjustment) | `:no_such_unit`, `:foreign_unit`, `:no_disbands_due` |
```

and add the five new reasons to "What each reason means" (Phase 8 rewrites the surrounding text; here only the meaning lines are added so the table and code agree), for example: "`:no_builds_due`: a build is ordered by a power whose count has no builds (its owned centers don't outnumber its units).". Because `ReasonsTable.row` keys are the first cell, the existing "Disband" row (`none further`) has no backticks so is not read (`select ... include?("`")`) and the new rows are. Update the existing specs that pin the reasons:

- `check_result_spec.rb:41`: "has the 25 reasons of the interface table, in its order": the size 25 and the list gets the five at the end. `check_result_spec.rb:92`, in "rebuilds an equal object for a legal result and each of the 25 reasons": `expect(all.size).to eq(26)` (the legal result and the 25 reasons).
- `check_reasons_spec.rb:46`: both "has the 20 reasons" examples become 25; the `examples` hash used by "returns each of the 20 reasons for its own example" gains the five (a `Build` or an adjustment `Disband` with the position): write the five examples in that file's own `examples` hash (a `Build` or an adjustment `Disband` with its position, as `check_adjustment_spec.rb` builds them); `no_such_unit` and `foreign_unit` are already there.
- `adjudicate_input_spec.rb:96`: `TA::CheckResult::REASONS - %i[wrong_phase attacker_province occupied standoff]` also subtracts the five new reasons (`no_builds_due not_home_center center_not_owned fleet_not_allowed no_disbands_due`): a movement position gives none of them.

Run the three files and `check_adjustment_spec.rb`: green. Run the full suite: green (the surface pin was already updated). Commit "Check builds and disbands in the adjustment phase".

---

## Phase 4: Legal builds and legal disbands

**Implements:** FR-4 (lists). **Satisfies:** AC-5.1 to AC-5.7.

### Step 1: The random positions and the spec, red

Create `spec/support/adjustment_boards.rb` (used by Phases 4 and 7):

```ruby
# frozen_string_literal: true

require_relative "board"
require_relative "adjusting"
require_relative "adjustment_reference"

# Seeded adjustment-phase positions with random orders, for the agreement and reference specs
# (Stories 5 and 8 of spec 037).
module AdjustmentBoards
  MAP = TA::Map.classic
  POWERS = MAP.powers.map(&:id).freeze
  CENTERS = MAP.supply_centers.freeze
  LAND = MAP.provinces.reject { |province| province.type == :sea }.map(&:id).freeze
  FLEETS = Board.fleet_locations.freeze

  module_function

  # `count` pairs of [position, orders]. A home center belongs to its power three times in four, any other
  # center to a random power (a third of them to nobody). Each power gets between 0 and 3 units more or
  # fewer than its centers, on random free places, a fleet naming a coast where needed. Every tenth board
  # takes every center from one power and gives it one to three units.
  def boards(count:, seed:)
    rng = Random.new(seed)
    Array.new(count) { |index| board(rng, index) }
  end

  def positions(**counts) = boards(**counts).map(&:first)

  def board(rng, index)
    ownership = {}
    CENTERS.each do |center|
      home = MAP.province(center).home
      if home && rng.rand(4) < 3 then ownership[center] = home
      elsif rng.rand(3).positive? then ownership[center] = POWERS.sample(random: rng)
      end
    end
    ownership.delete_if { |_, power| power == POWERS.last } if (index % 10).zero?
    taken = {}
    units = POWERS.flat_map do |power|
      wanted = [ownership.values.count(power) + rng.rand(-3..3), 0].max
      wanted = rng.rand(1..3) if (index % 10).zero? && power == POWERS.last
      Array.new(wanted) { unit_for(rng, power, taken) }.compact
    end
    season = index.even? ? :fall : :spring
    position = TA::Position.new(map: "classic", season: season, year: 1901 + index, phase: :adjustment, units: units,
                                ownership: ownership, dislodged_units: [], standoffs: [])
    [position, orders_for(rng, position)]
  end

  def unit_for(rng, power, taken)
    if rng.rand(3).zero? && (place = FLEETS.reject { |at| taken.key?(at.province) }.sample(random: rng))
      taken[place.province] = true
      return TA::Unit.new(power: power, type: :fleet, location: place)
    end
    province = LAND.reject { |id| taken.key?(id) }.sample(random: rng)
    return nil unless province

    taken[province] = true
    TA::Unit.new(power: power, type: :army, location: TA::Location.new(province: province))
  end

  # Random orders of every kind: builds in home centers (owned or not, occupied or not) and in other
  # provinces, with and without a coast, disbands of real and missing units, of the wrong power, doubled,
  # and movement or retreat orders.
  def orders_for(rng, position)
    homes = CENTERS.select { |center| MAP.province(center).home }
    orders = Array.new(rng.rand(0..9)) do
      case rng.rand(8)
      when 0..2 then targeted_build(rng, position) || build(rng, rng.rand(3).zero? ? CENTERS.sample(random: rng) : homes.sample(random: rng))
      when 3..5 then disband(rng, position)
      when 6 then O::Hold.new(power: POWERS.sample(random: rng), at: LAND.sample(random: rng))
      else O::Retreat.new(power: POWERS.sample(random: rng), at: LAND.sample(random: rng),
                          destination: TA::Location.new(province: LAND.sample(random: rng)))
      end
    end
    orders += orders.sample(rng.rand(0..2), random: rng) # duplicates
    orders.shuffle(random: rng)
  end

  # Half the time: a build by a power that has builds due, in one of its own home centers.
  def targeted_build(rng, position)
    return nil if rng.rand(2).zero?

    owed = POWERS.select { |power| AdjustmentReference.count(position, power)[0].positive? }
    power = owed.sample(random: rng)
    return nil unless power

    center = MAP.home_centers(power).sample(random: rng)
    info = MAP.province(center)
    type = info.type == :inland || rng.rand(2).zero? ? :army : :fleet
    coast = type == :fleet && !info.coasts.empty? ? info.coasts.sample(random: rng) : nil
    O::Build.new(power: power, at: center, unit_type: type, coast: coast)
  end

  def build(rng, province)
    info = MAP.province(province)
    power = rng.rand(5).zero? ? POWERS.sample(random: rng) : (info.home || POWERS.sample(random: rng))
    type = rng.rand(2).zero? ? :army : :fleet
    coast = info.coasts.empty? ? nil : (rng.rand(5).zero? ? nil : info.coasts.sample(random: rng))
    O::Build.new(power: power, at: province, unit_type: type, coast: coast)
  end

  def disband(rng, position)
    unit = position.units.sample(random: rng)
    return O::Disband.new(power: POWERS.sample(random: rng), at: LAND.sample(random: rng)) if unit.nil? || rng.rand(6).zero?

    O::Disband.new(power: rng.rand(8).zero? ? POWERS.sample(random: rng) : unit.power, at: unit.location.province)
  end
end
```

Create `spec/trucebearer/adjudicator/legal_builds_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"
require_relative "../../support/adjustment_boards"

# TA.legal_builds, TA.legal_orders in an adjustment position, and their agreement with TA.check (Story 5 of spec 037).
RSpec.describe "legal builds and legal disbands" do
  let(:russia) { adjustment_board(ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia }) }
  let(:samples) { AdjustmentBoards.positions(count: 120, seed: 371) }

  it "lists the builds of a power with four builds due, in the order of the interface (AC-5.1)" do
    expect(TA.legal_builds(russia, :russia)).to eq(
      [bd(:russia, :mos, :army), bd(:russia, :sev, :army), bd(:russia, :sev, :fleet), bd(:russia, :stp, :army),
       bd(:russia, :stp, :fleet, :nc), bd(:russia, :stp, :fleet, :sc), bd(:russia, :war, :army)]
    )
  end

  it "lists exactly the builds that pass TA.check, over every center, unit type and coast (AC-5.2)" do
    space = lambda do |power|
      Board.map.supply_centers.flat_map do |center|
        coasts = Board.map.coasts(center)
        [bd(power, center, :army)] + [bd(power, center, :fleet)] + coasts.flat_map { |coast| [bd(power, center, :fleet, coast), bd(power, center, :army, coast)] }
      end
    end
    (samples + [russia]).each_with_index do |position, index|
      Board.powers.each do |power|
        passing = space.call(power).select { |order| TA.check(position, order).legal }
        expect(TA.legal_builds(position, power)).to match_array(passing), "sample #{index}, #{power}"
      end
    end
  end

  it "lists the disband of each unit exactly when it passes TA.check, and every listed order passes (AC-5.3)" do
    samples.each_with_index do |position, index|
      position.units.each do |unit|
        order = O::Disband.new(power: unit.power, at: unit.location.province)
        expected = TA.check(position, order).legal ? [order] : []
        expect(TA.legal_orders(position, unit)).to eq(expected), "sample #{index}, #{unit.inspect}"
      end
    end
  end

  it "holds no duplicate, names the power, and is sorted: province, army before fleet, coast (AC-5.4)" do
    samples.each do |position|
      Board.powers.each do |power|
        list = TA.legal_builds(position, power)
        expect(list).to eq(list.uniq)
        expect(list.map(&:power).uniq - [power]).to eq([])
        expect(list.map { |order| [order.at.to_s, order.unit_type == :army ? 0 : 1, order.coast.to_s] }).to eq(list.map { |order| [order.at.to_s, order.unit_type == :army ? 0 : 1, order.coast.to_s] }.sort)
      end
    end
  end

  it "gives the same list for the same position and power, built twice or rebuilt from the hash form, and changes nothing (AC-5.5)" do
    position = samples.first
    again = TA::Position.from_h(JSON.parse(JSON.generate(position.to_h)))
    before = position.to_h
    Board.powers.each { |power| expect(TA.legal_builds(again, power)).to eq(TA.legal_builds(position, power)) }
    expect(position.to_h).to eq(before)
  end

  it "is empty outside an adjustment phase, for a power with no builds due, and for a unit that needn't go (AC-5.6)" do
    movement = Board.position(Board.unit(:russia, :army, "mos"))
    expect(TA.legal_builds(movement, :russia)).to eq([])
    expect(TA.legal_builds(TA::Position.from_h(russia.to_h.merge("phase" => "retreat")), :russia)).to eq([])
    expect(TA.legal_builds(russia, :france)).to eq([])
    balanced = adjustment_board(units: [Board.unit(:france, :army, "par")], ownership: { par: :france })
    expect(TA.legal_orders(balanced, Board.unit(:france, :army, "par"))).to eq([])
    over = adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")], ownership: { par: :france })
    expect(TA.legal_orders(over, Board.unit(:france, :army, "par"))).to eq([db(:france, :par)])
    expect(TA.legal_orders(over, Board.unit(:france, :army, "bur"))).to eq([])
    expect(TA.legal_orders(over, Board.unit(:france, :fleet, "bre"))).to eq([])
  end

  it "refuses arguments of the wrong class, naming them (AC-5.7)" do
    expect { TA.legal_builds(nil, :russia) }.to raise_error(TA::InvalidInput, /position/)
    expect { TA.legal_builds(russia, :nobody) }.to raise_error(TA::InvalidInput, /nobody/)
    expect { TA.legal_builds(russia, "russia") }.to raise_error(TA::InvalidInput, /"russia"/)
    expect { TA.legal_orders(russia, nil) }.to raise_error(TA::InvalidInput, /unit/)
    expect { TA.legal_orders(nil, Board.unit(:russia, :army, "mos")) }.to raise_error(TA::InvalidInput, /position/)
  end
end
```

(The file also `require "json"`.) Existing assertions replaced in this step: `legal_orders_spec.rb:55` "is empty in the retreat phase and in the adjustment phase, for a unit that is on the board" keeps `retreat` only (`%i[retreat].each`), because `Board.position(unit, phase: :adjustment)` has no ownership and the power's whole army is then due to disband (the new behaviour is in this spec); `legal_orders_agreement_spec.rb:35` and `legal_orders_retreat_spec.rb:38` need no edit: in the starting position every power owns as many centers as it has units, so the adjustment iteration there stays `[]` and zero, and the dislodged army at Marseilles is not in `units`; the adjustment agreement is in `legal_builds_spec.rb` (above). Run `legal_builds_spec.rb`: red (`NoMethodError: legal_builds`). Do not commit yet: Step 2 turns it green.

### Step 2: The code, green

Add to `adjustments.rb`:

```ruby
      # TA.legal_builds: the legal Build orders of a power, by province, then army before fleet,
      # then coast. Only builds that could possibly be legal are made (a home center of the power,
      # and a fleet only where one could stand); Check's rule decides each one.
      def legal_builds(position, power)
        Shape.instance_of!(position, Position, "position")
        Shape.symbol_of(power, Shape::POWERS, "power", "power")
        return [] unless position.phase == :adjustment

        candidates(power).select { |order| reason(position, order).nil? }
      end

      def candidates(power)
        MAP.home_centers(power).sort.flat_map do |center|
          province = MAP.province(center)
          fleets = if province.type == :inland then []
                   elsif province.coasts.empty? then [Order::Build.new(power: power, at: center, unit_type: :fleet)]
                   else province.coasts.sort.map { |coast| Order::Build.new(power: power, at: center, unit_type: :fleet, coast: coast) }
                   end
          [Order::Build.new(power: power, at: center, unit_type: :army)] + fleets
        end
      end

      # TA.legal_orders in an adjustment position: the unit's Disband when its power has disbands due.
      def legal_orders(position, unit)
        return [] unless position.units.include?(unit)

        order = Order::Disband.new(power: unit.power, at: unit.location.province)
        reason(position, order).nil? ? [order] : []
      end
```

`legal_orders.rb` `call`: add `return Adjustments.legal_orders(position, unit) if position.phase == :adjustment` after the retreat line, and update the header comment. `adjudicator.rb`:

```ruby
    # Lists the legal Build orders of one power in an adjustment position (docs/interface.md, "Adjustments"),
    # by province, army before fleet, then coast. Empty when the position isn't in the adjustment phase or the
    # power has no builds due. Raises InvalidInput only for an argument of the wrong class.
    def self.legal_builds(position, power) = Adjustments.legal_builds(position, power)
```

Green. Update the surface pin (`:legal_builds`). Run the full suite. Commit "List the legal builds and disbands".

---

## Phase 5: Resolving an adjustment phase

**Implements:** FR-5, FR-6 (outcomes, adjudication). **Satisfies:** AC-6.1 to AC-6.17, AC-9.2, AC-9.5.

### Step 1: The value-object specs and the adjudication spec, red

Extend `adjustment_values_spec.rb` (the `Outcome` and `Adjudication` parts of Story 9):

```ruby
  describe TA::Outcome do
    let(:build) { O::Build.new(power: :russia, at: :mos, unit_type: :army) }
    let(:disband) { O::Disband.new(power: :france, at: :par) }

    it "gives Build the results void, succeeded and ignored, and Disband void, disbanded and ignored (AC-9.2)" do
      %i[void succeeded ignored].each { |result| expect(described_class.new(order: build, result: result, submitted: true, dislodged: false).result).to eq(result) }
      %i[void disbanded ignored].each { |result| expect(described_class.new(order: disband, result: result, submitted: true, dislodged: false).result).to eq(result) }
      %i[held bounced disbanded given].each do |result|
        expect { described_class.new(order: build, result: result, submitted: true, dislodged: false) }.to raise_error(TA::InvalidInput)
      end
    end

    it "gives no other class the result :ignored (AC-9.2)" do
      [O::Hold.new(power: :england, at: :lon), O::Move.new(power: :england, at: :lon, destination: L.new(province: :nth)),
       O::Retreat.new(power: :italy, at: :mar, destination: L.new(province: :gas))].each do |order|
        expect { described_class.new(order: order, result: :ignored, submitted: true, dislodged: false) }.to raise_error(TA::InvalidInput)
      end
    end

    it "refuses a dislodged Build and keeps the earlier rules, implied outcomes included (AC-9.2)" do
      expect { described_class.new(order: build, result: :succeeded, submitted: true, dislodged: true) }.to raise_error(TA::InvalidInput)
      expect { described_class.new(order: build, result: :succeeded, submitted: false, dislodged: false) }.to raise_error(TA::InvalidInput)
      expect(described_class.new(order: disband, result: :disbanded, submitted: false, dislodged: false).submitted).to be(false)
      expect(described_class::RESULTS.last).to eq(:ignored)
      expect(described_class::RESULTS.size).to eq(11)
    end
  end

  describe TA::Adjudication do
    let(:board) { adjustment_board(units: [], ownership: {}) }
    def outcome(order, result, submitted = true) = TA::Outcome.new(order: order, result: result, submitted: submitted, dislodged: false)
    let(:twice) { [outcome(bd(:russia, :mos, :army), :succeeded), outcome(bd(:russia, :mos, :army), :ignored)] }

    it "accepts two submitted outcomes for one power and province in an adjustment result only (AC-9.5)" do
      expect { described_class.new(outcomes: twice, paradox: false, position: board) }.not_to raise_error
      movement = TA::Position.from_h(board.to_h.merge("phase" => "movement"))
      expect { described_class.new(outcomes: twice, paradox: false, position: movement) }.to raise_error(TA::InvalidInput, /same power and province/)
    end

    it "rejects :ignored and a Build that isn't void outside an adjustment phase, and an implied Hold inside one (AC-9.5)" do
      retreat = TA::Position.from_h(board.to_h.merge("phase" => "retreat"))
      ignored = [outcome(O::Disband.new(power: :france, at: :par), :ignored)]
      expect { described_class.new(outcomes: ignored, paradox: false, position: retreat) }.to raise_error(TA::InvalidInput, /ignored/)
      expect { described_class.new(outcomes: [outcome(bd(:russia, :mos, :army), :succeeded)], paradox: false, position: retreat) }.to raise_error(TA::InvalidInput, /build/i)
      expect { described_class.new(outcomes: [outcome(bd(:russia, :mos, :army), :void)], paradox: false, position: retreat) }.not_to raise_error
      implied = [outcome(O::Hold.new(power: :france, at: :par), :held, false)]
      expect { described_class.new(outcomes: implied, paradox: false, position: board) }.to raise_error(TA::InvalidInput, /implied hold/)
    end

    it "keeps the other rules: a submitted outcome after an implied one, and implied outcomes in province order (AC-9.5)" do
      implied = outcome(O::Disband.new(power: :france, at: :par), :disbanded, false)
      expect { described_class.new(outcomes: [implied, outcome(bd(:russia, :mos, :army), :succeeded)], paradox: false, position: board) }.to raise_error(TA::InvalidInput, /implied/)
      later = outcome(O::Disband.new(power: :france, at: :bre), :disbanded, false)
      expect { described_class.new(outcomes: [implied, later], paradox: false, position: board) }.to raise_error(TA::InvalidInput, /ascending/)
    end

    it "round-trips an adjustment result through JSON (AC-6.10)" do
      result = described_class.new(outcomes: twice, paradox: false, position: board)
      expect(described_class.from_h(JSON.parse(JSON.generate(result.to_h)))).to eq(result)
    end
  end
```

Create `spec/trucebearer/adjudicator/adjudicate_adjustment_spec.rb`:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"

# TA.adjudicate for the adjustment phase (Story 6 of spec 037).
RSpec.describe "TA.adjudicate in the adjustment phase" do
  def results(adjudication) = adjudication.outcomes.map { |outcome| [outcome.order.class.name.split("::").last, outcome.order.at, outcome.result, outcome.submitted] }
  def stands(adjudication) = adjudication.position.units.to_h { |unit| [unit.location.province, [unit.power, unit.type, unit.location.coast]] }
  def run(position, orders) = TA.adjudicate(position, orders)

  let(:russia) { adjustment_board(ownership: { mos: :russia, bud: :russia }) }          # two builds due, 6.I.7
  let(:germany) do                                                                           # one build due, 6.I.1
    adjustment_board(units: [Board.unit(:germany, :army, "pru"), Board.unit(:germany, :army, "sil")],
                     ownership: { kie: :germany, mun: :germany, war: :germany })
  end
  let(:france) do                                                                            # one disband due, 6.J.1
    adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic")], ownership: { par: :france })
  end

  it "places the legal builds, a fleet with its coast, and nothing else (AC-6.1)" do
    board = adjustment_board(ownership: { stp: :russia, mos: :russia, war: :russia })
    result = run(board, [bd(:russia, :stp, :fleet, :sc), bd(:russia, :mos, :army)])
    expect(results(result)).to eq([["Build", :stp, :succeeded, true], ["Build", :mos, :succeeded, true]])
    expect(stands(result)).to eq(stp: [:russia, :fleet, :sc], mos: [:russia, :army, nil])
  end

  it "carries out the first legal builds up to the count and ignores the later ones, whatever the province (AC-6.2, 6.I.1)" do
    result = run(germany, [bd(:germany, :war, :army), bd(:germany, :kie, :army), bd(:germany, :mun, :army)])
    expect(results(result)).to eq([["Build", :war, :void, true], ["Build", :kie, :succeeded, true], ["Build", :mun, :ignored, true]])
    expect(stands(result).keys).to eq(%i[kie pru sil])
  end

  it "ignores a second build in one province and a second disband of one unit, and never raises (AC-6.3, 6.I.7, 6.J.2)" do
    result = run(russia, [bd(:russia, :mos, :army), bd(:russia, :mos, :army)])
    expect(results(result)).to eq([["Build", :mos, :succeeded, true], ["Build", :mos, :ignored, true]])
    expect(stands(result)).to eq(mos: [:russia, :army, nil])
    board = adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :fleet, "nth"), Board.unit(:france, :fleet, "eng")],
                             ownership: { par: :france })
    twice = run(board, [db(:france, :nth), db(:france, :nth)])
    expect(results(twice)).to eq([["Disband", :nth, :disbanded, true], ["Disband", :nth, :ignored, true], ["Disband", :eng, :disbanded, false]])
    expect(stands(twice).keys).to eq([:par])
  end

  it "carries out the first legal disbands up to the count and ignores the later ones (AC-6.4, 6.J.1)" do
    result = run(france, [db(:france, :gol), db(:france, :pic), db(:france, :par)])
    expect(results(result)).to eq([["Disband", :gol, :void, true], ["Disband", :pic, :disbanded, true], ["Disband", :par, :ignored, true]])
    expect(stands(result).keys).to eq([:par])
  end

  it "lets an order that fails checking use up nothing (AC-6.5, 6.B.14)" do
    board = adjustment_board(ownership: { stp: :russia })
    result = run(board, [bd(:russia, :stp, :fleet), bd(:russia, :stp, :army)])
    expect(results(result)).to eq([["Build", :stp, :void, true], ["Build", :stp, :succeeded, true]])
    expect(stands(result)).to eq(stp: [:russia, :army, nil])
  end

  it "removes the missing units by civil disorder, as implied disbands listed after the submitted ones by province (AC-6.6)" do
    board = adjustment_board(units: [Board.unit(:russia, :army, "pru"), Board.unit(:russia, :army, "lvn"), Board.unit(:russia, :army, "mos"),
                                     Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic"), Board.unit(:france, :army, "gas")],
                             ownership: { stp: :russia, mos: :russia, par: :france, bre: :france })
    result = run(board, [db(:france, :gas)])
    expect(results(result)).to eq([["Disband", :gas, :disbanded, true], ["Disband", :pru, :disbanded, false]])
    expect(stands(result).keys.sort).to eq(%i[lvn mos par pic])
    expect(result.outcomes.last.order).to eq(db(:russia, :pru))
    none = run(france, [])
    expect(results(none)).to eq([["Disband", :pic, :disbanded, false]])
  end

  it "makes no build for a power that orders fewer than its count, or none, and removes nobody (AC-6.7)" do
    board = adjustment_board(ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia })
    one = run(board, [bd(:russia, :mos, :army)])
    expect(results(one)).to eq([["Build", :mos, :succeeded, true]])
    expect(stands(one).size).to eq(1)
    expect(run(board, []).outcomes).to eq([])
    expect(run(board, []).position.units).to eq([])
  end

  it "voids orders of the wrong kind and leaves a power with nothing due alone (AC-6.8)" do
    board = adjustment_board(units: [Board.unit(:france, :army, "par"), Board.unit(:france, :army, "pic"), Board.unit(:italy, :army, "rom"),
                                     Board.unit(:russia, :army, "mos")],
                             ownership: { par: :france, rom: :italy, mos: :russia, sev: :russia, stp: :russia })
    wrong_kind = [bd(:france, :bre, :army), db(:russia, :mos), bd(:russia, :nap, :army), db(:italy, :rom)]
    expect(wrong_kind.map { |order| TA.check(board, order).reasons }).to eq([[:no_builds_due], [:no_disbands_due], [:not_home_center], [:no_disbands_due]])
    result = run(board, wrong_kind + [bd(:russia, :sev, :army)])
    expect(results(result)).to eq([["Build", :bre, :void, true], ["Disband", :mos, :void, true], ["Build", :nap, :void, true],
                                   ["Disband", :rom, :void, true], ["Build", :sev, :succeeded, true], ["Disband", :pic, :disbanded, false]])
    expect(stands(result).keys.sort).to eq(%i[mos par rom sev])
  end

  it "voids a movement order and a Retreat in an adjustment phase, and a Build or Disband elsewhere (AC-6.9)" do
    voided = run(france, [O::Hold.new(power: :france, at: :par), O::Retreat.new(power: :france, at: :par, destination: L.new(province: :bur))])
    expect(results(voided).first(2)).to eq([["Hold", :par, :void, true], ["Retreat", :par, :void, true]])
    movement = Board.position(Board.unit(:france, :army, "par"))
    with = run(movement, [bd(:france, :bre, :army), db(:france, :par)])
    without = run(movement, [])
    expect(results(with).first(2)).to eq([["Build", :bre, :void, true], ["Disband", :par, :void, true]])
    expect(with.position).to eq(without.position)
    expect { run(movement, [bd(:france, :par, :army), bd(:france, :par, :army)]) }.to raise_error(TA::InvalidInput, /two orders/)
    retreat = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, ownership: {}, standoffs: [],
                               units: [Board.unit(:france, :army, "par")],
                               dislodged_units: [TA::DislodgedUnit.new(unit: Board.unit(:italy, :army, "mar"), attacker_from: :gas, by_convoy: false)])
    expect(results(run(retreat, [db(:france, :par)])).first).to eq(["Disband", :par, :void, true])
  end

  it "gives a valid next position in the adjustment phase, ownership untouched (AC-6.10)" do
    result = run(germany, [bd(:germany, :kie, :army)])
    position = result.position
    expect([position.phase, position.season, position.year, position.map]).to eq([:adjustment, :fall, 1901, "classic"])
    expect([position.ownership, position.dislodged_units, position.standoffs]).to eq([germany.ownership, [], []])
    expect(result.paradox).to be(false)
    expect(position.units.map { |unit| unit.location.province }.uniq.size).to eq(position.units.size)
    expect(TA::Adjudication.from_h(JSON.parse(JSON.generate(result.to_h)))).to eq(result)
  end

  it "resolves a position with nothing due to itself (AC-6.11)" do
    board = adjustment_board(units: [Board.unit(:italy, :army, "rom")], ownership: { rom: :italy })
    result = run(board, [])
    expect([result.outcomes, result.position]).to eq([[], board])
  end

  it "raises for arguments of the wrong class and not for two orders at one province (AC-6.12)" do
    expect { run(nil, []) }.to raise_error(TA::InvalidInput, /position/)
    expect { run(france, nil) }.to raise_error(TA::InvalidInput, /orders/)
    expect { run(france, [nil]) }.to raise_error(TA::InvalidInput, /nine/)
    expect { run(france, [db(:france, :pic), db(:france, :pic)]) }.not_to raise_error
    expect { run(france, [db(:france, :pic), bd(:france, :pic, :army)]) }.not_to raise_error
  end

  it "removes every unit of a power with no center, and judges a spring position alike (AC-6.13)" do
    board = adjustment_board(units: [Board.unit(:austria, :army, "vie"), Board.unit(:austria, :fleet, "tri")], ownership: {}, season: :spring)
    result = run(board, [])
    expect(results(result)).to eq([["Disband", :tri, :disbanded, false], ["Disband", :vie, :disbanded, false]])
    expect(result.position.units).to eq([])
  end

  it "makes no build when no home center is free, and leaves the position as it was (AC-6.14)" do
    blocked = adjustment_board(units: [Board.unit(:austria, :army, "ber"), Board.unit(:austria, :army, "kie"), Board.unit(:austria, :army, "mun")],
                               ownership: { ber: :germany, kie: :germany, mun: :germany, vie: :austria, bud: :austria, tri: :austria })
    expect(count_of(blocked, :germany).builds).to eq(3)
    expect(TA.legal_builds(blocked, :germany)).to eq([])
    result = run(blocked, [bd(:germany, :ber, :army), bd(:germany, :kie, :fleet), bd(:germany, :mun, :army)])
    expect(results(result).map { _1[2] }).to eq(%i[void void void])
    expect(result.position).to eq(blocked)
  end

  it "makes no build when none of the power's home centers is owned (AC-6.14)" do
    abroad = adjustment_board(units: [], ownership: { hol: :germany, bel: :germany })
    expect(count_of(abroad, :germany).builds).to eq(2)
    expect(TA.legal_builds(abroad, :germany)).to eq([])
    result = run(abroad, [bd(:germany, :ber, :army), bd(:germany, :hol, :army)])
    expect(results(result).map { _1[2] }).to eq(%i[void void])
    expect(TA.check(abroad, bd(:germany, :ber, :army)).reasons).to eq([:center_not_owned])
    expect(TA.check(abroad, bd(:germany, :hol, :army)).reasons).to eq([:not_home_center])
    expect(result.position).to eq(abroad)
  end

  it "drops a stale dislodged unit and standoff, and a dislodged unit doesn't block a build (AC-6.15)" do
    stale = TA::DislodgedUnit.new(unit: Board.unit(:germany, :army, "mun"), attacker_from: :boh, by_convoy: false)
    board = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, ownership: { mun: :germany },
                             units: [], dislodged_units: [stale], standoffs: [:gal])
    expect(Board.verdict(board, bd(:germany, :mun, :army))).to eq([])
    result = run(board, [bd(:germany, :mun, :army)])
    expect(result.outcomes.map(&:result)).to eq([:succeeded])
    expect([result.position.dislodged_units, result.position.standoffs]).to eq([[], []])
    expect(stands(result)).to eq(mun: [:germany, :army, nil])
  end

  it "ranks a fleet on a split coast by its province, and a fleet before an army at one distance (AC-6.16)" do
    board = adjustment_board(units: [Board.unit(:turkey, :fleet, "bul/ec"), Board.unit(:turkey, :army, "ser")], ownership: { gre: :turkey })
    result = run(board, [])
    expect(results(result)).to eq([["Disband", :bul, :disbanded, false]])
    expect(stands(result).keys).to eq([:ser])
  end
end
```

Existing assertions replaced in this step, all of which assert "an adjustment position raises": `adjudicate_input_spec.rb:14` ("raises for a position that isn't in the movement or retreat phase, naming the phase") becomes "no longer raises for an adjustment position" with `expect { TA.adjudicate(adjustment, []) }.not_to raise_error`; `adjudicate_input_spec.rb:31` (`twice` on the adjustment position expects a raise naming the phase) becomes "does not raise for two orders for one province in an adjustment position, and still raises in the movement and retreat phases", and the order-of-errors example keeps its `nil` and `[nil, nil]` expectations; `adjudicate_retreat_spec.rb:107`, `adjudicate_examples_spec.rb:50` (rename the example "raises for two orders of one power for one province" and drop the adjustment line) and `retreat_examples_spec.rb:92` (rename "no longer raises for a retreat position" and drop the adjustment line). `outcome_spec.rb:39`: "lists the eleven results" with `:ignored` appended; the interface line is updated in Phase 8 (until then keep the example reading the document and update the `- `result`: one of ...` line in the same commit as the code to stay green). Run the new specs: red (`undefined method` and `ArgumentError`, `adjustment position raises`). Do not commit yet: Step 2 turns it green.

### Step 2: The code, green

`outcome.rb`: `RESULTS` gets `ignored` last (the comment says "eleven"); `ALLOWED` gets `Order::Build => %i[void succeeded ignored]` and `Order::Disband => %i[void disbanded ignored]`; in `check_combination!` the dislodged rule reads `(order.is_a?(Order::Retreat) || order.is_a?(Order::Disband) || order.is_a?(Order::Build))`; the order-class message reads "nine".

`adjudication.rb`: `new` calls `Adjudication.check_list!(list, position)`, and:

```ruby
      def self.check_list!(list, position)
        adjustment = position.phase == :adjustment
        submitted, implied = list.partition(&:submitted)
        first_implied = list.index { |outcome| !outcome.submitted }
        if first_implied && list[first_implied..].any?(&:submitted)
          raise InvalidInput, "an outcome of a submitted order comes after an implied hold"
        end
        unless adjustment
          Shape.unique!(submitted.map { |outcome| [outcome.order.power, outcome.order.at] },
                        "two submitted outcomes are for the same power and province")
        end
        provinces = implied.map { |outcome| outcome.order.at }
        unless provinces.each_cons(2).all? { |a, b| a < b }
          raise InvalidInput, "implied holds must be in ascending order of province, got #{provinces.inspect}"
        end
        check_phase!(list, adjustment)
      end

      # :ignored and a Build that did something belong to an adjustment phase; an adjustment phase has no implied hold.
      def self.check_phase!(list, adjustment)
        list.each do |outcome|
          if !adjustment && outcome.result == :ignored
            raise InvalidInput, "the result :ignored belongs to an adjustment phase, got #{outcome.order.inspect}"
          end
          if !adjustment && outcome.order.is_a?(Order::Build) && outcome.result != :void
            raise InvalidInput, "a build outcome other than :void belongs to an adjustment phase, got #{outcome.order.inspect}"
          end
          if adjustment && !outcome.submitted && outcome.order.is_a?(Order::Hold)
            raise InvalidInput, "an adjustment phase has no implied hold, got #{outcome.order.inspect}"
          end
        end
      end
```

(The existing message for "ascending" reads "implied holds must be in ascending order of province"; the spec above matches `/ascending/`. The error for implied hold in an adjustment result matches `/implied hold/`.)

Create `lib/trucebearer/adjudicator/adjudicate_adjustment.rb`:

```ruby
# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: resolves an adjustment phase (docs/interface.md `## Adjustments`, spec 037). Called
    # by Adjudicate once the input is checked. Each order is checked alone; the legal ones are carried
    # out in the order given until a power's allowance is used up or the place or unit is taken; the
    # rest are :ignored. Then each power with disbands left loses units by the civil-disorder rule.
    module AdjudicateAdjustment
      MAP = Map.classic
      NAMES = MAP.provinces.to_h { |province| [province.id, province.name] }.freeze

      # province => the provinces it touches, by the army table or the fleet table, coasts dropped
      GRAPH = begin
        edges = Hash.new { |hash, key| hash[key] = Set.new }
        Reach::ARMY_STEPS.each { |from, tos| tos.each { |to| edges[from] << to; edges[to] << from } }
        Reach::FLEET_STEPS.each do |(from, _), tos|
          tos.each { |(to, _)| edges[from] << to; edges[to] << from }
        end
        edges.transform_values { |tos| tos.to_a.sort.freeze }.freeze
      end

      module_function

      def build(position, orders)
        reasons = orders.map { |order| Check.reason_for(position, order) }
        left = Adjustments.counts(position).to_h { |entry| [entry.power, { build: entry.builds, disband: entry.disbands }] }
        built = {}
        removed = {}
        results = orders.zip(reasons).map { |order, reason| reason ? :void : carry_out(order, left, built, removed) }
        implied = civil_disorder(position, left, removed)

        Adjudication.new(outcomes: submitted_outcomes(orders, results) + implied_outcomes(implied), paradox: false,
                         position: next_position(position, built.values, removed.keys + implied.map { |unit| unit.location.province }))
      end

      # A legal Build or Disband: carried out while the power has some left and the place or unit is free.
      def carry_out(order, left, built, removed)
        if order.is_a?(Order::Build)
          return :ignored unless left[order.power][:build].positive? && !built.key?(order.at)

          left[order.power][:build] -= 1
          built[order.at] = order
          :succeeded
        else
          return :ignored unless left[order.power][:disband].positive? && !removed.key?(order.at)

          left[order.power][:disband] -= 1
          removed[order.at] = order
          :disbanded
        end
      end

      # The units a power still owes, removed one at a time: the farthest from its owned centers first,
      # then fleets before armies, then by English name (DATC 4.D.8, ruleset.md).
      def civil_disorder(position, left, removed)
        left.flat_map do |power, owed|
          next [] unless owed[:disband].positive?

          reach = distances(position.ownership.select { |_, owner| owner == power }.keys)
          position.units.select { |unit| unit.power == power && !removed.key?(unit.location.province) }
                 .sort_by { |unit| [-reach.fetch(unit.location.province, Float::INFINITY), unit.type == :fleet ? 0 : 1, NAMES.fetch(unit.location.province)] }
                 .first(owed[:disband])
        end.sort_by { |unit| unit.location.province }
      end

      # province => fewest steps to any of the sources, over the province graph.
      def distances(sources)
        seen = sources.to_h { |province| [province, 0] }
        queue = sources.dup
        until queue.empty?
          here = queue.shift
          GRAPH.fetch(here, []).each do |there|
            next if seen.key?(there)

            seen[there] = seen[here] + 1
            queue << there
          end
        end
        seen
      end

      def submitted_outcomes(orders, results)
        orders.zip(results).map { |order, result| Outcome.new(order: order, result: result, submitted: true, dislodged: false) }
      end

      def implied_outcomes(units)
        units.map do |unit|
          Outcome.new(order: Order::Disband.new(power: unit.power, at: unit.location.province), result: :disbanded,
                      submitted: false, dislodged: false)
        end
      end

      def next_position(position, builds, gone)
        placed = builds.map do |order|
          Unit.new(power: order.power, type: order.unit_type, location: Location.new(province: order.at, coast: order.coast))
        end
        Position.new(map: position.map, season: position.season, year: position.year, phase: :adjustment,
                     units: position.units.reject { |unit| gone.include?(unit.location.province) } + placed,
                     ownership: position.ownership, dislodged_units: [], standoffs: [])
      end
    end
    private_constant :AdjudicateAdjustment
  end
end
```

`adjudicate.rb` `call` becomes:

```ruby
      def call(position, orders)
        Shape.instance_of!(position, Position, "position")
        Shape.array!(orders, "orders").each do |order|
          next if Check::ORDERS.any? { |klass| order.is_a?(klass) }

          raise InvalidInput, "\"orders\" must hold only the nine order classes, got #{order.inspect}"
        end
        return AdjudicateAdjustment.build(position, orders) if position.phase == :adjustment

        repeated = orders.map { |order| [order.power, order.at] }.tally.find { |_, count| count > 1 }
        raise InvalidInput, "#{repeated.first[0]} gave two orders for the province #{repeated.first[1]}" if repeated

        position.phase == :retreat ? AdjudicateRetreat.build(position, orders) : build(position, orders)
      end
```

(The old "needs a position in the movement or retreat phase" raise goes: every phase of `Shape::PHASES` is now handled.) `adjudicator.rb`: `require_relative "adjudicator/adjudicate_adjustment"` before `adjudicate`; update the `adjudicate` header comment. Run `adjudicate_adjustment_spec.rb`, `adjustment_values_spec.rb`, and the full suite: green. Update the surface pin (the private constants `Adjustments` and `AdjudicateAdjustment`). Commit "Resolve the adjustment phase".

---

## Phase 6: The DATC fixtures

**Implements:** FR-7. **Satisfies:** AC-7.1 to AC-7.4.

### Step 1: The loader and its spec, red then green

Create `spec/support/datc_adjustment.rb`:

```ruby
# frozen_string_literal: true

require "yaml"
require_relative "datc"
require_relative "adjusting"

# Reads the hand-written adjustment fixtures in spec/datc/adjustment/ (one YAML file per case, named by
# its DATC section number). A fixture holds an adjustment position and the orders given in it.
#
#   case, summary        the section number and a sentence in our own words
#   position.units       {power, type, at} ("stp/sc" names a coast)
#   position.ownership   {center: power}
#   counts               {power: {builds: n, disbands: n}}, the counts the fixture expects
#   orders               [{order, check: {legal, reason}, result}]; an order is the hash form without
#                        "format", `coast` optional for a build
#   implied              [{power, at}]: the disbands civil disorder adds, in province order
#   after.units          every unit once the phase is resolved
module DatcAdjustment
  Case = Data.define(:id, :position, :counts, :orders, :implied, :after)
  Item = Data.define(:order, :expected, :result)

  DIR = File.expand_path("../datc/adjustment", __dir__)
  IDS = ((1..7).map { |n| "6.I.#{n}" } + (1..12).map { |n| "6.J.#{n}" } + ["6.B.14"]).sort.freeze
  TOP_KEYS = %w[case summary position counts orders implied after].freeze
  TOP_REQUIRED = %w[case summary position counts after].freeze
  RESULTS = %w[void succeeded ignored disbanded].freeze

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
    Case.new(id: name, position: position(data["position"], name), counts: counts(data["counts"], name),
             orders: Array(data["orders"]).map { |entry| item(entry, name) },
             implied: Array(data["implied"]).map { |entry| implied(entry, name) },
             after: after(data["after"], name))
  end

  def mapping!(value, name, what)
    Datc.fail!(name, "#{what} must be a mapping, got #{value.inspect}") unless value.is_a?(Hash)
  end

  def position(data, name)
    mapping!(data, name, "\"position\"")
    Datc.keys!(data, %w[units ownership], %w[units ownership], name, "\"position\"")
    mapping!(data["ownership"], name, "\"ownership\"")
    units = Array(data["units"]).map { |unit| Datc.build_unit(unit, name) }
    ownership = data["ownership"].to_h { |center, power| [center.to_sym, power.to_sym] }
    Adjusting.adjustment_board(units: units, ownership: ownership)
  rescue TA::InvalidInput => e
    Datc.fail!(name, "bad position: #{e.message}")
  end

  def counts(data, name)
    mapping!(data, name, "\"counts\"")
    data.to_h do |power, fields|
      mapping!(fields, name, "a count")
      Datc.keys!(fields, %w[builds disbands], %w[builds disbands], name, "a count")
      [power.to_sym, fields.transform_keys(&:to_sym)]
    end
  end

  def item(entry, name)
    mapping!(entry, name, "an order entry")
    Datc.keys!(entry, %w[order check result], %w[order check result], name, "an order entry")
    Datc.fail!(name, "unknown result #{entry["result"].inspect}") unless RESULTS.include?(entry["result"])
    fields = entry["order"].is_a?(Hash) && entry["order"]["type"] == "build" ? { "coast" => nil }.merge(entry["order"]) : entry["order"]
    Item.new(order: Datc.build_order(fields, name), expected: Datc.build_check(entry["check"], name), result: entry["result"].to_sym)
  end

  def implied(entry, name)
    mapping!(entry, name, "an implied disband")
    Datc.keys!(entry, %w[power at], %w[power at], name, "an implied disband")
    O::Disband.new(power: entry["power"].to_sym, at: entry["at"].to_sym)
  rescue TA::InvalidInput, NoMethodError => e
    Datc.fail!(name, "bad implied disband #{entry.inspect}: #{e.message}")
  end

  def after(data, name)
    mapping!(data, name, "\"after\"")
    Datc.keys!(data, %w[units], %w[units], name, "\"after\"")
    Array(data["units"]).map { |unit| Datc.build_unit(unit, name) }
  end

  # What resolving the phase must give, from the fixture alone: the submitted orders as written, then
  # the implied disbands.
  def expected_outcomes(kase)
    kase.orders.map { |entry| TA::Outcome.new(order: entry.order, result: entry.result, submitted: true, dislodged: false) } +
      kase.implied.map { |order| TA::Outcome.new(order: order, result: :disbanded, submitted: false, dislodged: false) }
  end

  def expected_position(kase)
    TA::Position.from_h(kase.position.to_h.merge("units" => kase.after.map(&:to_h)))
  end
end
```

Create `spec/datc/datc_adjustment_loader_spec.rb` (AC-7.3), modelled on `datc_retreat_loader_spec.rb`: a good sample hash (`6.I.7`'s data inline) that parses; and a table of bad samples (unknown top-level key, missing `counts`, `case` not matching the name, unknown result `"built"`, a check with a reason that doesn't exist, an order with an unknown `unit_type`, `position` without `ownership`, an `implied` entry with a missing `at`, `counts` entry with an unknown key) each expecting `Datc::FormatError` with a message that names the problem. Run: red (`cannot load such file datc_adjustment`). Green once the file exists. Commit "Read the adjustment fixtures" (the loader and its spec are green on their own).

### Step 2: The 20 fixtures and the runner

Create `spec/datc/datc_adjustment_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../support/board"
require_relative "../support/datc_adjustment"

# Runs every adjustment fixture of spec/datc/adjustment/ (Story 7 of spec 037). The expectation is read
# from the fixture alone (DatcAdjustment.expected_outcomes, expected_position).
RSpec.describe "DATC adjustment fixtures" do
  cases = DatcAdjustment.load_all

  it "holds exactly the 20 cases: 6.I.1 to 6.I.7, 6.J.1 to 6.J.12 and 6.B.14 (AC-7.1)" do
    expect(cases.map(&:id)).to eq(DatcAdjustment::IDS)
  end

  cases.each do |kase|
    describe kase.id do
      it "gives the counts the fixture says" do
        kase.counts.each do |power, fields|
          entry = TA.adjustment_counts(kase.position).find { |candidate| candidate.power == power }
          expect([entry.builds, entry.disbands]).to eq([fields[:builds], fields[:disbands]]), power.to_s
        end
      end

      kase.orders.each_with_index do |item, index|
        it "checks order #{index + 1} (#{item.order.class.name.split("::").last} at #{item.order.at}) alone" do
          expect(TA.check(kase.position, item.order)).to eq(item.expected)
        end
      end

      it "resolves the phase with the outcomes and units the fixture says" do
        result = TA.adjudicate(kase.position, kase.orders.map(&:order))
        expect(result.outcomes).to eq(DatcAdjustment.expected_outcomes(kase))
        expect(result.position).to eq(DatcAdjustment.expected_position(kase))
        expect(result.paradox).to be(false)
      end

      it "lists exactly the builds and disbands that pass TA.check (AC-5.2, AC-5.3)" do
        Board.powers.each do |power|
          space = Board.map.supply_centers.flat_map do |center|
            [O::Build.new(power: power, at: center, unit_type: :army)] +
              (Board.map.coasts(center).empty? ? [O::Build.new(power: power, at: center, unit_type: :fleet)] :
                Board.map.coasts(center).map { |coast| O::Build.new(power: power, at: center, unit_type: :fleet, coast: coast) })
          end
          expect(TA.legal_builds(kase.position, power)).to match_array(space.select { |order| TA.check(kase.position, order).legal })
        end
        kase.position.units.each do |unit|
          disband = O::Disband.new(power: unit.power, at: unit.location.province)
          expect(TA.legal_orders(kase.position, unit)).to eq(TA.check(kase.position, disband).legal ? [disband] : [])
        end
      end
    end
  end
end
```

Write the 20 fixtures in `spec/datc/adjustment/`, each in the format above; the position, orders, expected checks and results are worked out from the case (cited by number only). Province ids: Germany `ber kie mun`, Russia `mos sev stp war`. The contents:

| Fixture | Ownership | Units | Orders (check, result) | Implied | After |
|---|---|---|---|---|---|
| 6.I.1 | germany: kie mun war | germany army pru, army sil | build army war (not_home_center, void); build army kie (legal, succeeded); build army mun (legal, ignored) | none | pru, sil, kie |
| 6.I.2 | russia: mos | none | build fleet mos (fleet_not_allowed, void) | none | none |
| 6.I.3 | germany: ber war | germany army ber | build army ber (occupied, void) | none | ber |
| 6.I.4 | russia: mos stp | russia fleet stp/sc | build fleet stp coast nc (occupied, void) | none | stp/sc |
| 6.I.5 | germany: hol war | germany fleet bal | build army ber (center_not_owned, void) | none | bal |
| 6.I.6 | germany: war hol | germany army hol | build army war (not_home_center, void) | none | hol |
| 6.I.7 | russia: mos bud | none | build army mos (legal, succeeded); build army mos (legal, ignored) | none | mos |
| 6.B.14 | russia: stp | none | build fleet stp, no coast (coast_required, void); build army stp (legal, succeeded) | none | army stp |
| 6.J.1 | france: par | france army par, army pic | disband gol (no_such_unit, void); disband pic (legal, disbanded); disband par (legal, ignored) | none | par |
| 6.J.2 | france: par | france army par, fleet nth, fleet eng | disband nth (legal, disbanded); disband nth (legal, ignored) | france eng | par |
| 6.J.3 | russia: stp | russia army lvn, army pru | none | russia pru | lvn |
| 6.J.4 | russia: mos | russia army lvn, army ukr | none | russia lvn | ukr |
| 6.J.5 | russia: stp | russia fleet ska, fleet nao | none | russia nao | ska |
| 6.J.6 | russia: mun | russia fleet bot, fleet nth | none | russia bot | nth |
| 6.J.7 | russia: stp war | russia army boh, fleet ska, fleet nth | none | russia nth | boh, ska |
| 6.J.8 | russia: war | russia army tyr, fleet bal | none | russia tyr | bal |
| 6.J.9 | russia: stp sev | russia army alb, army sev, fleet bal | none | russia alb | sev, bal |
| 6.J.10 | russia: stp sev | russia army alb, army sev, fleet ska | none | russia alb | sev, ska |
| 6.J.11 | italy: nap | italy army alb, army pie | none | italy pie | alb |
| 6.J.12 | italy: war | italy army war, army tus | none | italy tus | war |

(The second order of 6.B.14 is ours: the case itself remarks that a refused build leaves the right to build for later orders, and the fixture's summary says so. It is what AC-6.5 needs. A fixture with no unit, such as 6.I.2, 6.I.7 and 6.B.14, writes `units: []` explicitly: the loader requires the key.)

The `counts` of each fixture lists the owning power's builds and disbands (for example 6.I.1 `germany: {builds: 1, disbands: 0}`, 6.J.2 `france: {builds: 0, disbands: 2}`, 6.J.7 `russia: {builds: 0, disbands: 1}`). For example, `6.I.1.yml`:

```yaml
case: "6.I.1"
summary: "Three builds are ordered where one is due: the first is refused, the second is made and the third has no effect"
position:
  units:
    - {power: germany, type: army, at: pru}
    - {power: germany, type: army, at: sil}
  ownership: {kie: germany, mun: germany, war: germany}
counts:
  germany: {builds: 1, disbands: 0}
orders:
  - order: {type: build, power: germany, at: war, unit_type: army}
    check: {legal: false, reason: not_home_center}
    result: void
  - order: {type: build, power: germany, at: kie, unit_type: army}
    check: {legal: true}
    result: succeeded
  - order: {type: build, power: germany, at: mun, unit_type: army}
    check: {legal: true}
    result: ignored
after:
  units:
    - {power: germany, type: army, at: kie}
    - {power: germany, type: army, at: pru}
    - {power: germany, type: army, at: sil}
```

and `6.J.2.yml`:

```yaml
case: "6.J.2"
summary: "One unit is disbanded twice: the repeat has no effect, and the other fleet goes by civil disorder"
position:
  units:
    - {power: france, type: army, at: par}
    - {power: france, type: fleet, at: nth}
    - {power: france, type: fleet, at: eng}
  ownership: {par: france}
counts:
  france: {builds: 0, disbands: 2}
orders:
  - order: {type: disband, power: france, at: nth}
    check: {legal: true}
    result: disbanded
  - order: {type: disband, power: france, at: nth}
    check: {legal: true}
    result: ignored
implied:
  - {power: france, at: eng}
after:
  units:
    - {power: france, type: army, at: par}
```

Update the comments in `spec/datc/datc_check_spec.rb` and `spec/datc/datc_adjudicate_spec.rb` that call 6.B.14 "left out" (it is encoded in `spec/datc/adjustment/`; their assertions read only the top-level fixture files and don't change). Run `bundle exec rspec spec/datc`: green (every example corresponds to a passing engine). Also add to the loader spec a check that every fixture file name is in `IDS`. Commit "Encode the DATC adjustment cases".

---

## Phase 7: Random positions against a reference

**Implements:** FR-5. **Satisfies:** AC-8.1, AC-8.2.

### Step 1: The reference and the spec, red then green

Create `spec/support/adjustment_reference.rb`, written again from `spec.md`'s rules and sharing no code with `lib/` besides the map query `adjacent?`:

```ruby
# frozen_string_literal: true

require_relative "board"

# A slow, independent reference for an adjustment phase (Story 8 of spec 037). It writes the rules of
# docs/interface.md `## Adjustments` again from the map and the position, and it works the civil-disorder
# distances out by Floyd-Warshall over every pair of provinces, where the gem searches from the centers.
module AdjustmentReference
  MAP = TA::Map.classic
  IDS = MAP.provinces.map(&:id).freeze
  INFINITE = 10_000

  module_function

  # distance[a][b] over the province graph: a and b touch when some army step or fleet step joins them.
  def distance_table
    @distance_table ||= begin
      table = IDS.to_h { |a| [a, IDS.to_h { |b| [b, a == b ? 0 : INFINITE] }] }
      places = Board.locations
      IDS.each do |a|
        IDS.each do |b|
          next if a == b

          touch = places.select { |p| p.province == a }.product(places.select { |p| p.province == b }).any? do |from, to|
            %i[army fleet].any? do |type|
              next false if type == :army && (from.coast || to.coast)
              next false if type == :fleet && (from.coast.nil? != MAP.coasts(a).empty? || to.coast.nil? != MAP.coasts(b).empty?)

              MAP.adjacent?(type, from, to)
            end
          end
          table[a][b] = 1 if touch
        end
      end
      IDS.each { |k| IDS.each { |i| IDS.each { |j| table[i][j] = [table[i][j], table[i][k] + table[k][j]].min } } }
      table
    end
  end

  def count(position, power)
    centers = position.ownership.count { |_, owner| owner == power }
    units = position.units.count { |unit| unit.power == power }
    [[centers - units, 0].max, [units - centers, 0].max]
  end

  # May this order stand on its own?
  def legal?(position, order)
    return false unless position.phase == :adjustment

    builds, disbands = count(position, order.power)
    case order
    when O::Build
      province = MAP.province(order.at)
      builds.positive? && province.home == order.power && position.ownership[order.at] == order.power &&
        position.units.none? { |unit| unit.location.province == order.at } &&
        !(order.unit_type == :fleet && province.type == :inland) &&
        !(order.unit_type == :army && order.coast) &&
        !(order.unit_type == :fleet && !province.coasts.empty? && order.coast.nil?)
    when O::Disband
      unit = position.units.find { |candidate| candidate.location.province == order.at }
      !unit.nil? && unit.power == order.power && disbands.positive?
    else false
    end
  end

  # Returns [rows, units]: rows are [class, at, result, submitted], and units the hash forms of the units
  # standing afterwards, sorted by province.
  def run(position, orders)
    allowance = Board.powers.to_h { |power| [power, count(position, power)] }
    built = {}
    gone = {}
    rows = orders.map do |order|
      result =
        if !legal?(position, order) then :void
        elsif order.is_a?(O::Build)
          if allowance[order.power][0].positive? && !built.key?(order.at)
            allowance[order.power][0] -= 1
            built[order.at] = order
            :succeeded
          else :ignored end
        elsif allowance[order.power][1].positive? && !gone.key?(order.at)
          allowance[order.power][1] -= 1
          gone[order.at] = true
          :disbanded
        else :ignored
        end
      [order.class, order.at, result, true]
    end
    implied = Board.powers.flat_map { |power| civil_disorder(position, power, allowance[power][1], gone) }
    rows += implied.sort_by { |unit| unit.location.province }.map { |unit| [O::Disband, unit.location.province, :disbanded, false] }
    kept = position.units.reject { |unit| gone.key?(unit.location.province) || implied.include?(unit) }.map(&:to_h)
    made = built.values.map do |order|
      { "power" => order.power.to_s, "type" => order.unit_type.to_s,
        "location" => { "province" => order.at.to_s, "coast" => order.coast&.to_s } }
    end
    [rows, (kept + made).sort_by { |unit| unit["location"]["province"] }]
  end

  def civil_disorder(position, power, owed, gone)
    return [] unless owed.positive?

    centers = position.ownership.select { |_, owner| owner == power }.keys
    far = ->(unit) { centers.map { |center| distance_table[unit.location.province][center] }.min || INFINITE }
    position.units.select { |unit| unit.power == power && !gone.key?(unit.location.province) }
            .sort_by { |unit| [-far.(unit), unit.type == :fleet ? 0 : 1, MAP.province(unit.location.province).name] }.first(owed)
  end
end
```

Create `spec/trucebearer/adjudicator/adjustment_random_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjustment_boards"
require_relative "../../support/adjustment_reference"

# Random adjustment phases against an independent reference (Story 8 of spec 037).
RSpec.describe "TA.adjudicate on random adjustment phases" do
  boards = AdjustmentBoards.boards(count: 240, seed: 372)
  rows = boards.map { |position, orders| AdjustmentReference.run(position, orders).first }

  it "covers builds, disbands, ignored orders, civil disorder, split coasts and an empty power (AC-8.1)" do
    expect(boards.size).to eq(240)
    expect(rows.count { |list| list.any? { |row| row[2] == :succeeded } }).to be >= 50
    expect(rows.count { |list| list.any? { |row| row[2] == :ignored } }).to be >= 40
    expect(rows.count { |list| list.any? { |row| row[2] == :void } }).to be >= 150
    expect(rows.count { |list| list.any? { |row| row[0] == O::Disband && row[2] == :disbanded && row[3] == false } }).to be >= 60
    expect(boards.count { |position, _| position.units.any? { |unit| unit.location.coast } }).to be >= 20
    expect(boards.count { |position, _| Board.powers.any? { |power| position.ownership.values.count(power).zero? && position.units.any? { |unit| unit.power == power } } }).to be >= 20
  end

  it "gives the outcomes and units the reference gives (AC-8.1)" do
    boards.each_with_index do |(position, orders), index|
      result = TA.adjudicate(position, orders)
      reference_rows, units = AdjustmentReference.run(position, orders)
      actual = result.outcomes.map { |outcome| [outcome.order.class, outcome.order.at, outcome.result, outcome.submitted] }
      expect(actual).to eq(reference_rows), "board #{index}"
      expect(result.position.units.map(&:to_h)).to eq(units), "board #{index}"
      expect(result.paradox).to be(false)
    end
  end

  it "ends each power with its units before, plus the builds made, minus the units removed (AC-8.2)" do
    boards.each_with_index do |(position, orders), index|
      result = TA.adjudicate(position, orders)
      Board.powers.each do |power|
        before = position.units.count { |unit| unit.power == power }
        made = result.outcomes.count { |o| o.order.power == power && o.order.is_a?(O::Build) && o.result == :succeeded }
        removed = result.outcomes.count { |o| o.order.power == power && o.result == :disbanded }
        expect(result.position.units.count { |unit| unit.power == power }).to eq(before + made - removed), "board #{index} #{power}"
        owed = TA.adjustment_counts(position).find { |entry| entry.power == power }.disbands
        expect(removed).to eq(owed), "board #{index} #{power}" if owed.positive?
        expect(made).to be <= TA.adjustment_counts(position).find { |entry| entry.power == power }.builds
      end
    end
  end
end
```

(`AC-8.2`'s "removals equal `disbands` whenever it has any" holds because the power has at least `disbands` units.) The thresholds were set from a run of this generator (seed 372, 240 boards) against the reference below: 75 boards with a build made, 67 with an ignored order, 208 with a void order, 235 with a civil-disorder removal, 142 with a unit on a split coast, 27 with a power that has units and no center. The random boards barely reach `:coast_required`, `:coast_not_allowed` and `:fleet_not_allowed` (0, 3 and 9 boards); `check_adjustment_spec` and the fixtures cover those three. If the real run is below a threshold, fix the generator (never lower a threshold below what AC-8.1 needs) and record the final numbers in the commit message. Run: green on the first run if the gem is right; any mismatch is a rule disagreement to resolve (read the spec, decide which side is wrong, and fix it, never loosen the spec). Commit "Check random adjustment phases against a reference".

---

## Phase 8: The record

**Implements:** FR-8. **Satisfies:** AC-9.6, AC-10.1 to AC-10.6.

### Step 1: The examples spec and the surface pin, red

Create `spec/trucebearer/adjudicator/adjustment_examples_spec.rb`, which builds the three positions the document builds and runs every example of the `## Adjustments` section:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Every Ruby example in docs/interface.md under "## Adjustments" (AC-10.1), built as the document builds it.
RSpec.describe "docs/interface.md examples: adjustments" do
  let(:board) do
    ->(units, owned) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: units, ownership: owned, dislodged_units: [], standoffs: []) }
  end
  let(:army) { ->(power, province) { TA::Unit.new(power: power, type: :army, location: L.new(province: province)) } }
  let(:russia) { board.([], { mos: :russia, sev: :russia, stp: :russia, war: :russia }) }
  let(:france) { board.([army.(:france, :par), army.(:france, :pic)], { par: :france }) }
  let(:germany) { board.([army.(:germany, :pru), army.(:germany, :sil)], { kie: :germany, mun: :germany, war: :germany }) }

  it "counts what each power owes" do
    expect(TA.adjustment_counts(france).find { _1.power == :france })
      .to eq(TA::AdjustmentCount.new(power: :france, centers: 1, units: 2, builds: 0, disbands: 1))
    expect(TA.adjustment_counts(germany).find { _1.power == :germany }.builds).to eq(1)
    expect(TA.adjustment_counts(france).map(&:power).size).to eq(7)
  end

  it "captures the centers that hold a unit after a fall" do
    fall = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [army.(:germany, :bel)], ownership: {}, dislodged_units: [], standoffs: [])
    expect(TA.capture_centers(fall).ownership).to eq(bel: :germany)
  end

  it "gives the hash form of a build" do
    expect(O::Build.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc).to_h)
      .to eq("format" => 1, "type" => "build", "power" => "russia", "at" => "stp", "unit_type" => "fleet", "coast" => "sc")
  end

  it "checks builds and disbands" do
    expect(TA.check(russia, O::Build.new(power: :russia, at: :stp, unit_type: :fleet)).reasons).to eq([:coast_required])
    expect(TA.check(russia, O::Build.new(power: :russia, at: :bel, unit_type: :army)).reasons).to eq([:not_home_center])
    expect(TA.check(france, O::Disband.new(power: :france, at: :gol)).reasons).to eq([:no_such_unit])
    expect(TA.check(france, O::Disband.new(power: :france, at: :pic)).legal).to be(true)
  end

  it "lists legal builds and disbands" do
    expect(TA.legal_builds(russia, :russia).map { [_1.at, _1.unit_type, _1.coast] })
      .to eq([[:mos, :army, nil], [:sev, :army, nil], [:sev, :fleet, nil], [:stp, :army, nil], [:stp, :fleet, :nc], [:stp, :fleet, :sc], [:war, :army, nil]])
    expect(TA.legal_orders(france, army.(:france, :par))).to eq([O::Disband.new(power: :france, at: :par)])
    expect(TA.legal_orders(germany, army.(:germany, :pru))).to eq([])
  end

  it "adjudicates builds, an ignored build and civil disorder, and raises for a wrong class" do
    build = ->(province) { O::Build.new(power: :germany, at: province, unit_type: :army) }
    result = TA.adjudicate(germany, [build.(:war), build.(:kie), build.(:mun)])
    expect(result.outcomes.map(&:result)).to eq(%i[void succeeded ignored])
    expect(result.position.units.map { _1.location.province }).to eq(%i[kie pru sil])
    expect(TA.adjudicate(france, []).outcomes.map { [_1.order.at, _1.result, _1.submitted] }).to eq([[:pic, :disbanded, false]])
    twice = [O::Disband.new(power: :france, at: :pic), O::Disband.new(power: :france, at: :pic)]
    expect(TA.adjudicate(france, twice).outcomes.map(&:result)).to eq(%i[disbanded ignored])
    expect { TA.adjudicate(nil, []) }.to raise_error(TA::InvalidInput)
    expect(TA::Adjudication.from_h(JSON.parse(JSON.generate(TA.adjudicate(germany, [build.(:kie)]).to_h))).position.units.size).to eq(3)
  end
end
```

Finish the surface pin in `legal_orders_spec.rb`:

```ruby
      expect(TA.singleton_methods(false)).to contain_exactly(:check, :legal_orders, :adjudicate, :retreat_options,
                                                             :adjustment_counts, :capture_centers, :legal_builds)
      expect(TA.constants).to contain_exactly(:Adjudication, :AdjustmentCount, :CheckResult, :DislodgedUnit, :InvalidInput,
                                              :Location, :Map, :Order, :Outcome, :Position, :Unit, :VERSION)
      expect { TA::Adjustments }.to raise_error(NameError, /private constant/)
      expect { TA::AdjudicateAdjustment }.to raise_error(NameError, /private constant/)
```

This spec reads no document (like the earlier examples specs), so it passes as soon as it is written; the document is checked by reading the diff against AC-10.2 and by the specs that read it (`ReasonsTable`, `outcome_spec`). Do not commit yet.

### Step 2: The documents

`docs/interface.md`: replace the "## Adjustments" placeholder with the section below (written in full; the examples are the ones the spec runs), and make every edit AC-10.2 lists, each one a replacement of the sentence named:

````markdown
## Adjustments

*Arrives in 0.3.0.*

After a fall, each power's supply centers decide its adjustment phase: a power with more centers than units may build, a power with more units than centers must disband. This section says how the count is worked out, how ownership changes after a fall, what a build or a disband may be, and how the phase is resolved. The three entry points of the earlier phases look at the position's `phase`: `TA.check` and `TA.legal_orders` take adjustment-phase orders, and `TA.adjudicate` resolves the phase. Three more are new: `TA.adjustment_counts`, `TA.capture_centers` and `TA.legal_builds`. Only the position's `phase` picks the rules; its season is not looked at.

The examples use these positions. `russia` owns its four home centers and has no unit; `france` owns Paris and has an army there and one in Picardy; `germany` owns Kiel, Munich and Warsaw and has armies in Prussia and Silesia.

```ruby
board = ->(units, owned) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: units, ownership: owned, dislodged_units: [], standoffs: []) }
army = ->(power, province) { TA::Unit.new(power: power, type: :army, location: L.new(province: province)) }
russia = board.([], {mos: :russia, sev: :russia, stp: :russia, war: :russia})
france = board.([army.(:france, :par), army.(:france, :pic)], {par: :france})
germany = board.([army.(:germany, :pru), army.(:germany, :sil)], {kie: :germany, mun: :germany, war: :germany})
```

### Counts

`TA.adjustment_counts(position)` returns seven `TA::AdjustmentCount` values, one for each power, sorted by power. Each holds `power`, `centers` (the supply centers `ownership` gives the power), `units` (its units in `units`), `builds` (`centers - units` when that is positive, else 0) and `disbands` (`units - centers` when that is positive, else 0). It looks at `ownership` and `units` only, so it works for a position of any phase, and it doesn't count dislodged units. An `AdjustmentCount` is a read-only query result: an immutable `Data` object with no hash form and no `format`. `builds` is the number of builds a power is entitled to. How many it can place depends on its free home centers, which `TA.legal_builds` shows.

```ruby
TA.adjustment_counts(france).find { _1.power == :france }
# => #<data Trucebearer::Adjudicator::AdjustmentCount power=:france, centers=1, units=2, builds=0, disbands=1>
TA.adjustment_counts(germany).find { _1.power == :germany }.builds   # => 1
```

### Ownership after a fall

`TA.capture_centers(position)` returns the position with its `ownership` updated: in a position of season `:fall`, every supply center that holds a unit of `units` belongs to that unit's power afterwards. A center that holds no unit keeps its owner, or stays unowned. Nothing else changes, and a dislodged unit captures nothing. In a spring position it returns the position unchanged. It never decides that a fall is over: the next-phase step (#38) calls it once the fall's retreat phase is over, then asks `TA.adjustment_counts` of the result whether anyone has anything to build or disband.

```ruby
fall = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [army.(:germany, :bel)], ownership: {}, dislodged_units: [], standoffs: [])
TA.capture_centers(fall).ownership   # => {bel: :germany}
```

### Build orders

`TA::Order::Build` is a ninth order class, type `"build"`. Fields: `power`, `at` (a province field, the home center), `unit_type` (`:army` or `:fleet`) and `coast` (a coast of `at`, or `nil`; it defaults to `nil`). A fleet built in a split-coast province names the coast. A coast that the province doesn't have raises `TA::InvalidInput`, like any location. An army that names a coast, or a fleet that names none in a split-coast province, is built, and checking refuses it. A disband in this phase is the `Order::Disband` of the retreat phase, with `at` the province of one of the power's units.

```ruby
O::Build.new(power: :russia, at: :stp, unit_type: :fleet, coast: :sc).to_h
# => {"format" => 1, "type" => "build", "power" => "russia", "at" => "stp", "unit_type" => "fleet", "coast" => "sc"}
```

### The rule for a build and for a disband

A build is legal when all of these hold, tried in this order, the first failing one giving its reason: the position is in the adjustment phase (`:wrong_phase`); the power has builds due (`:no_builds_due`); the province is a home center of the ordering power (`:not_home_center`, DATC 6.I.6); the power owns it now (`:center_not_owned`, 6.I.5); no unit of `units` stands in it, on any coast (`:occupied`, 6.I.3, 6.I.4); a fleet needs a province that can hold one (`:fleet_not_allowed`, 6.I.2); an army names no coast (`:coast_not_allowed`); a fleet in a split-coast province names a coast (`:coast_required`, 6.B.14). A disband in an adjustment position is legal when: a unit of `units` stands at `at` (`:no_such_unit`), it belongs to `power` (`:foreign_unit`), and the power has disbands due (`:no_disbands_due`). `TA.check` judges one order and the position only, never another order.

```ruby
TA.check(russia, O::Build.new(power: :russia, at: :stp, unit_type: :fleet)).reasons          # => [:coast_required]
TA.check(russia, O::Build.new(power: :russia, at: :bel, unit_type: :army)).reasons           # => [:not_home_center]
TA.check(france, O::Disband.new(power: :france, at: :gol)).reasons                           # => [:no_such_unit]
TA.check(france, O::Disband.new(power: :france, at: :pic)).legal                             # => true
```

### Legal builds and disbands

`TA.legal_builds(position, power)` returns the `Build` orders the power may legally give, by province, then army before fleet, then coast. It is `[]` when the position isn't in the adjustment phase or the power has no builds due. `TA.legal_orders(position, unit)` in an adjustment position is the unit's `Disband` when it is one of the position's units and its power has disbands due, else `[]`. Each agrees with `TA.check` exactly.

```ruby
TA.legal_builds(russia, :russia).map { [_1.at, _1.unit_type, _1.coast] }
# => [[:mos, :army, nil], [:sev, :army, nil], [:sev, :fleet, nil], [:stp, :army, nil], [:stp, :fleet, :nc], [:stp, :fleet, :sc], [:war, :army, nil]]
TA.legal_orders(france, army.(:france, :par))   # => [O::Disband.new(power: :france, at: :par)]
TA.legal_orders(germany, army.(:germany, :pru)) # => []
```

### Adjudicating an adjustment phase

`TA.adjudicate(position, orders)` takes a position in the adjustment phase and orders of any of the nine classes. Each order is first checked alone: one that fails is `:void`. The legal orders are then carried out in the order given: a `Build` while its power has builds left and no earlier build used the province, a `Disband` while its power has disbands left and no earlier disband removed the unit; any other legal order is `:ignored` and does nothing (DATC 6.I.1, 6.I.7, 6.J.1, 6.J.2). A power that orders fewer builds than its count makes fewer: unordered builds are not made, and there are no default builds. A power that removes too few units has the rest removed by civil disorder, one at a time: the unit farthest from the power's owned supply centers first (the fewest steps over the map's province graph, whatever the unit or the province, a coast making no difference), then fleets before armies, then by the province's English name (DATC 6.J.3 to 6.J.12). Each such removal is an implied `Disband` with `submitted: false`.

- `outcomes`: one for each order passed in, in the order given, then one implied `Disband` for each unit removed by civil disorder, sorted by province. A `Build` outcome is `:void`, `:succeeded` or `:ignored`; a `Disband` outcome is `:void`, `:disbanded` or `:ignored`. No outcome is dislodged.
- `paradox` is `false`.
- `position`: the same season and year and phase `:adjustment`; `units` holds the surviving and the built units; `ownership` is unchanged; `dislodged_units` and `standoffs` are empty. **An adjudicated adjustment position is the "adjustment over" state:** the next position is the spring of the next year, which the next-phase step (#38) works out. Nothing in the position tells a pending adjustment phase from a finished one (a power may have declined builds and so still show a count), so this is the contract.
- It raises `TA::InvalidInput` for an argument of the wrong class only. Two orders from one power that name one province don't raise in this phase: the later legal one is `:ignored`.

```ruby
build = ->(province) { O::Build.new(power: :germany, at: province, unit_type: :army) }
result = TA.adjudicate(germany, [build.(:war), build.(:kie), build.(:mun)])
result.outcomes.map(&:result)                         # => [:void, :succeeded, :ignored]
result.position.units.map { _1.location.province }    # => [:kie, :pru, :sil]
TA.adjudicate(france, []).outcomes.map { [_1.order.at, _1.result, _1.submitted] }   # => [[:pic, :disbanded, false]]
TA.adjudicate(france, [O::Disband.new(power: :france, at: :pic), O::Disband.new(power: :france, at: :pic)]).outcomes.map(&:result)
# => [:disbanded, :ignored]
TA.adjudicate(nil, [])                                # raises TA::InvalidInput
```

### DATC scope for adjustments

Adjustments give the DATC v3.4 preferred results for the build cases 6.I.1 to 6.I.7 and 6.B.14 and the civil-disorder cases 6.J.1 to 6.J.12, each a fixture in the gem's specs.
````

The examples above are the ones `adjustment_examples_spec.rb` runs. The edits, in the order of the file: the Releases table (`Adjustments | 0.3.0`); "Value objects" (the intro list, and the `format` bullet's last sentence now says `AdjustmentCount` is a query result with no hash form); `TA::Order` (nine classes, `"build"`); `Province fields and location fields` (`Build#at` a province field, `unit_type` and `coast` the new kinds); `TA::Order::Disband` (also in the adjustment phase) and a new `#### TA::Order::Build` entry; `TA::Outcome` (`result` adds `:ignored`; `submitted` mentions the implied disband of civil disorder); "Impossible objects" (the `Build` outcome, the adjustment `Adjudication` rules); "When each order type is legal" (a pointer to Adjustments); "Rejection reasons" (the table rows added in Phase 3, plus the "What each reason means" lines: `:wrong_phase` (the new `Build` and `Disband` classes), `:no_such_unit`, `:occupied`, `:coast_not_allowed`, `:coast_required` (also for builds) and the five new ones); "Legal orders" (the `Empty` bullet) and "Legal orders in a retreat position" (empty in an adjustment position only for a unit that needn't go); "Checking a retreat order" (`Disband` also belongs to an adjustment phase); `TA::Outcome` (the `order` bullet, "eight order classes" becomes nine); "Adjudicating a movement phase" (the three raise cases become two for movement and retreat, with the duplicate rule noted per phase, and the example that raises on an adjustment position is removed); "Outcomes" (a `Build` row, `Disband` adds `:ignored`, the `:succeeded` and `:disbanded` lines widen, and the shared-symbol sentence says `:ignored` covers both of its conditions as one); "The `dislodged` flag" and "Void orders" (a `Build` or a `Disband` is void in the movement phase too); "The next position" and "Adjudicating a retreat phase" (the ownership sentences now point at `TA.capture_centers`, which #38 calls); "DATC scope" (6.B.14 leaves the exceptions and the adjustment cases are listed); "Errors" (the three new entry points join the argument errors, and the sentence that adjudicating a position that isn't a movement or retreat one raises goes). Run `adjustment_examples_spec.rb`, `check_reasons_spec.rb` and `outcome_spec.rb`: green.

`docs/ruleset.md`: add rows for 4.D.4, 4.D.5, 4.D.6, 4.D.7, 4.D.8, 4.C.3 and 4.C.4 (and 4.B.7 for the coast), the capture rule (rulebook: a center is taken by the unit standing in it at the end of a fall; no DATC section, so "rulebook"), and our own contract choices (`:ignored` apart from `:void`; no exception for a duplicate in the adjustment phase; one count per power from its owned centers and its units); bring the 4.E.2 row to "eleven result symbols"; add the adjustment exception to the 4.D.3 row and to the departures entry on duplicate orders; add "Adjustments: none" to "Departures from preferred results".

`CHANGELOG.md`: under "Unreleased → Added", one entry for the adjustment phase (`Order::Build`, `TA::AdjustmentCount`, `TA.adjustment_counts`, `TA.capture_centers`, `TA.legal_builds`, five reasons, `:ignored`, the 20 fixtures in `spec/datc/adjustment/`, the random reference) citing #37; under "Changed", the five lines the spec's AC-10.4 names, each citing #37; amend the three earlier "Unreleased" lines that become false (the adjustment position "still raises", "eight order classes", "makes ten") to say what they now say.

### Step 3: Verify and commit

Run `bundle exec rspec` in `adjudicator/`: all green, the count above the baseline by the new examples. Run `grep -rn -i "diplomacy\|\bdip\b" adjudicator/docs/specs/037-adjustments adjudicator/spec/datc/adjustment adjudicator/spec/support/*adjust* adjudicator/lib` (no hit that is a name or a quote). Commit "Record the adjustment phase in the interface, the ruleset and the changelog". The implementation review, the session wrap, the push and the pull request follow the run's finish procedure; the "Interface change" Issue lists the changes of D1, D4, D8, D9 and D10 (FR-8).

## Verification: each "Done when" item

| Item | Command | Proves |
|---|---|---|
| Every 6.I, 6.J case and 6.B.14 is a fixture and passes | `cd adjudicator && bundle exec rspec spec/datc/datc_adjustment_spec.rb spec/datc/datc_adjustment_loader_spec.rb` | AC-7.1 to AC-7.3 |
| Counts | `bundle exec rspec spec/trucebearer/adjudicator/adjustment_counts_spec.rb spec/trucebearer/adjudicator/capture_centers_spec.rb` | AC-1.x, AC-2.x |
| Checking builds and disbands | `bundle exec rspec spec/trucebearer/adjudicator/build_order_spec.rb spec/trucebearer/adjudicator/check_adjustment_spec.rb spec/trucebearer/adjudicator/check_reasons_spec.rb` | AC-3.x, AC-4.x |
| Legal orders | `bundle exec rspec spec/trucebearer/adjudicator/legal_builds_spec.rb` | AC-5.x |
| Resolving the phase, default disbands | `bundle exec rspec spec/trucebearer/adjudicator/adjudicate_adjustment_spec.rb spec/trucebearer/adjudicator/adjustment_random_spec.rb` | AC-6.x, AC-8.x |
| Value objects | `bundle exec rspec spec/trucebearer/adjudicator/adjustment_values_spec.rb spec/trucebearer/adjudicator/outcome_spec.rb` | AC-9.x |
| Docs | `bundle exec rspec spec/trucebearer/adjudicator/adjustment_examples_spec.rb`, then reading the diff | AC-10.1, review of AC-10.2 to AC-10.4 |
| Whole suite | `bundle exec rspec` | the gem has no linter; 3049 examples before, 0 failures after |

## Self-review

- **Spec coverage.** FR-1 (Phase 2), FR-2 (1), FR-3 (2), FR-4 (3, 4), FR-5 (5, 7), FR-6 (3, 5), FR-7 (6), FR-8 (8). Every AC of Stories 1 to 10 is named in a phase header.
- **Placeholder scan.** The `## Adjustments` section and the examples spec are written in full above. The 20 fixtures are given as a table of their contents (position, orders, checks, results, implied disbands, units after) plus two complete samples; the remaining ones are written from the table in the same format. The `ruleset.md` rows and the `CHANGELOG.md` lines are specified by the spec's AC-10.3 and AC-10.4 and written in Step 2 of Phase 8.
- **Type consistency.** `Adjustments.reason`, `counts`, `count_for`, `capture_centers`, `legal_builds`, `legal_orders`, `AdjudicateAdjustment.build`, `Order::Build(power, at, unit_type, coast)`, `AdjustmentCount(power, centers, units, builds, disbands)`, `Adjudication.check_list!(list, position)` are spelled the same in every phase.
