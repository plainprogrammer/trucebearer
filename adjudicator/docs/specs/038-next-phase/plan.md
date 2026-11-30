# Plan 038: Work out the next phase and detect a solo victory

**Spec:** `docs/specs/038-next-phase/spec.md` v1.1.2 (Approved). **Issue:** #38. **Branch:** `adjudicator/38-next-phase`.

## Goal

Add `TA.next_phase(position)` returning a `TA::NextPhase` (`position`, `winner`, `skipped`), the map query `Map#victory_centers` (18, read from the map data), the value object's hash form with `format` 1, the fixtures and the whole-year reference, and the documents. Test first, in seven phases. Each phase ends with `bundle exec rspec` green (run from `adjudicator/`, one run at a time).

## Pre-implementation gates

- **Simplicity (at most 3 new components):** `NextPhase` (the value object), `PhaseStep` (the step, one private module) and the `victory_centers` field of `Map`. Nothing else is added to `lib/`.
- **Anti-abstraction:** the step calls `Adjustments.capture_centers`, `Adjustments.counts` and `Adjustments.legal_builds` directly (the same code `TA.capture_centers`, `TA.adjustment_counts` and `TA.legal_builds` call) and decides nothing they decide. No new helper layer.
- **Integration-first:** the contract (spec "Interface", the table of D3) is fixed before code; Phase 3 writes the first failing spec from AC-1.1.

## Files

Created:

| File | Holds |
|---|---|
| `lib/trucebearer/adjudicator/next_phase.rb` | `NextPhase`, the stored value object (Phase 2) |
| `lib/trucebearer/adjudicator/phase_step.rb` | `PhaseStep` (private constant): the rule of the spec (Phases 3 and 4) |
| `spec/trucebearer/adjudicator/map_victory_spec.rb` | AC-5.7, AC-5.8 (Phase 1) |
| `spec/trucebearer/adjudicator/next_phase_value_spec.rb` | Story 7 (Phase 2) |
| `spec/trucebearer/adjudicator/next_phase_spec.rb` | Stories 1, 2, 4, 6 (Phase 3) and Stories 3 and 5 (Phase 4) |
| `spec/next_phase/01-…yml` to `25-…yml` | the 25 scenario fixtures (Phase 5) |
| `spec/support/next_phase_fixtures.rb` | the fixture loader (Phase 5) |
| `spec/trucebearer/adjudicator/next_phase_fixtures_spec.rb` | runs every fixture, and proves the loader (Phase 5) |
| `spec/support/next_phase_reference.rb` | the independent reference (Phase 6) |
| `spec/support/next_phase_walks.rb` | the seeded walks and odd positions (Phase 6) |
| `spec/trucebearer/adjudicator/next_phase_walk_spec.rb` | Story 9 (Phase 6) |
| `spec/trucebearer/adjudicator/next_phase_examples_spec.rb` | every Ruby example of the new `docs/interface.md` section (Phase 7) |

Changed:

| File | Change |
|---|---|
| `data/maps/classic.yml` | the key `victory_centers: 18` (Phase 1) |
| `lib/trucebearer/adjudicator/map.rb` | read, validate and expose `victory_centers` (Phase 1) |
| `lib/trucebearer/adjudicator.rb` | two `require_relative` lines and `TA.next_phase` (Phase 3) |
| `spec/trucebearer/adjudicator/legal_orders_spec.rb` | the public-surface assertion (lines 225 to 228) gains `:next_phase` and `:NextPhase`, and a `NameError` check for `PhaseStep` (AC-7.4, AC-7.5; Phase 3) |
| `docs/interface.md`, `docs/ruleset.md`, `CHANGELOG.md`, `AGENTS.md` | Phase 7 |

Nothing outside `adjudicator/` changes. The existing specs that are replaced are named where they appear: only the assertion above (`legal_orders_spec.rb:225-228`). No existing spec builds a map with keywords (`grep -rn "Map.new\|from_file" spec` finds only `map_spec.rb:39`, which asserts that neither is public), so `Map#initialize` gaining a keyword breaks none.

## Phase 1: `Map#victory_centers`

**Implements:** FR-3, D4. **Satisfies:** AC-5.7, AC-5.8.

**Red first.** Create `spec/trucebearer/adjudicator/map_victory_spec.rb`:

```ruby
# frozen_string_literal: true

require "tmpdir"
require "yaml"
require "trucebearer/adjudicator"

# The solo-victory threshold is map data (spec 038, D4).
RSpec.describe "Map#victory_centers" do
  TA = Trucebearer::Adjudicator unless defined?(TA)
  data_path = File.expand_path("../../../data/maps/classic.yml", __dir__)

  it "is 18, more than half of the 34 supply centers (AC-5.7)" do
    map = TA::Map.classic
    expect(map.victory_centers).to eq(18)
    expect(map.supply_centers.size).to eq(34)
    expect(map.victory_centers * 2).to be > map.supply_centers.size
  end

  # Loads a copy of the data file with the key changed, through the private loader (AC-5.8).
  def load_with(path, value, drop: false)
    raw = YAML.safe_load_file(File.expand_path("../../../data/maps/classic.yml", __dir__), permitted_classes: [], aliases: false)
    drop ? raw.delete("victory_centers") : raw["victory_centers"] = value
    File.write(path, YAML.dump(raw))
    TA::Map.send(:from_file, path)
  end

  it "loads a copy that says 18, and refuses a missing, non-integer, too small or too large value (AC-5.8)" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "map.yml")
      expect(load_with(path, 18).victory_centers).to eq(18)
      expect { load_with(path, nil, drop: true) }.to raise_error(TA::InvalidInput, /victory_centers/)
      [ "18", 18.0, 0, 17, 35, -1 ].each do |bad|
        expect { load_with(path, bad) }.to raise_error(TA::InvalidInput, /victory_centers/), "value #{bad.inspect}"
      end
    end
  end

  it "keeps the data file's key where the loader reads it" do
    expect(YAML.safe_load_file(data_path, permitted_classes: [], aliases: false)["victory_centers"]).to eq(18)
  end
end
```

Run it: it fails (`NoMethodError: victory_centers`).

**Green.**

1. `data/maps/classic.yml`: add, directly under `map: "classic"` (line 10):

   ```yaml
   # How many supply centers win the game alone: more than half of them (34 here).
   victory_centers: 18
   ```

2. `lib/trucebearer/adjudicator/map.rb`:
   - In `from_file`, pass `victory_centers: raw["victory_centers"]` to `new(...)`.
   - `attr_reader :id, :powers, :provinces, :supply_centers, :victory_centers`.
   - `initialize(id:, powers:, provinces:, armies:, fleets:, starting_units:, victory_centers:)`: after `@supply_centers = ...` add

     ```ruby
     unless victory_centers.is_a?(Integer) && victory_centers * 2 > @supply_centers.size && victory_centers <= @supply_centers.size
       raise InvalidInput, "\"victory_centers\" must be an Integer above half of the #{@supply_centers.size} supply centers and no more than all of them, got #{victory_centers.inspect}"
     end
     @victory_centers = victory_centers
     ```

   A comment above the reader: `# The number of supply centers that win the game alone (docs/interface.md, "Map").`

3. Check the existing specs that read the data file's top-level keys: `map_data_spec.rb` line 23 asserts `raw.keys` includes three keys (`include`, so an added key is fine).

**Verify:** `bundle exec rspec spec/trucebearer/adjudicator/map_victory_spec.rb spec/trucebearer/adjudicator/map_spec.rb spec/trucebearer/adjudicator/map_data_spec.rb` green, then the whole suite. **Commit:** "Read the solo-victory threshold from the map data (#38)".

## Phase 2: `TA::NextPhase`

**Implements:** FR-2, D2, D9. **Satisfies:** AC-7.1, AC-7.2, AC-7.3.

**Red first.** Create `spec/trucebearer/adjudicator/next_phase_value_spec.rb`. Helpers: a `final` position (fall 1901, retreat, no units, Germany owning the first 18 supply centers in id order, `TA::Map.classic.supply_centers.first(18)`), a `spring` position (spring 1902, movement, same ownership), `step = TA::NextPhase.new(position: spring, winner: nil, skipped: :adjustment)`.

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# TA::NextPhase keeps every guarantee of the other stored value objects (Story 7 of spec 038).
RSpec.describe TA::NextPhase do
  let(:eighteen) { TA::Map.classic.supply_centers.first(18).to_h { [_1, :germany] } }
  let(:final) do
    TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [], ownership: eighteen,
                     dislodged_units: [], standoffs: [])
  end
  let(:spring) do
    TA::Position.new(map: "classic", season: :spring, year: 1902, phase: :movement, units: [], ownership: {},
                     dislodged_units: [], standoffs: [])
  end
  let(:won) { described_class.new(position: final, winner: :germany, skipped: nil) }
  let(:skipped) { described_class.new(position: spring, winner: nil, skipped: :adjustment) }
  let(:plain) { described_class.new(position: spring, winner: nil, skipped: nil) }

  it "is an immutable Data class with a hash form that carries format 1 (AC-7.1)" do
    expect(skipped.to_h).to eq("format" => 1, "position" => spring.to_h, "winner" => nil, "skipped" => "adjustment")
    expect(won.to_h).to include("format" => 1, "winner" => "germany", "skipped" => nil)
    expect(skipped).to be_frozen
    expect { skipped.instance_variable_set(:@winner, :france) }.to raise_error(FrozenError)
  end

  it "round-trips through JSON, a nil winner and a nil skipped staying nil (AC-7.1)" do
    [won, skipped, plain].each do |step|
      expect(described_class.from_h(JSON.parse(JSON.generate(step.to_h)))).to eq(step)
    end
    expect(described_class.from_h(plain.to_h).winner).to be_nil
  end

  it "raises on a bad hash (AC-7.1)" do
    good = skipped.to_h
    expect { described_class.from_h(good.reject { |key, _| key == "winner" }) }.to raise_error(TA::InvalidInput, /missing key "winner"/)
    expect { described_class.from_h(good.merge("extra" => 1)) }.to raise_error(TA::InvalidInput, /unknown key "extra"/)
    expect { described_class.from_h(good.reject { |key, _| key == "format" }) }.to raise_error(TA::InvalidInput, /format/)
    expect { described_class.from_h(good.merge("format" => 2)) }.to raise_error(TA::InvalidInput, /format/)
    expect { described_class.from_h(good.merge("position" => 1)) }.to raise_error(TA::InvalidInput)
    expect { described_class.from_h(good.merge("winner" => "xyz")) }.to raise_error(TA::InvalidInput, /winner/)
    expect { described_class.from_h(good.merge("skipped" => "retreat")) }.to raise_error(TA::InvalidInput, /skipped/)
    expect { described_class.from_h(nil) }.to raise_error(TA::InvalidInput)
  end

  it "survives Marshal, and an edited payload raises (AC-7.1, AC-7.2)" do
    back = Marshal.load(Marshal.dump(won))
    expect(back).to eq(won)
    expect(back).to be_frozen
    payload = Marshal.dump(skipped).sub("adjustment", "adjustmenz")
    expect { Marshal.load(payload) }.to raise_error(TA::InvalidInput)
  end

  it "refuses each impossible object, by new, from_h and Marshal (AC-7.2)" do
    seventeen = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [],
                                 ownership: eighteen.first(17).to_h, dislodged_units: [], standoffs: [])
    standoff = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [], ownership: eighteen,
                                dislodged_units: [], standoffs: [:bur])
    dislodged = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: [], ownership: eighteen,
                                 dislodged_units: [TA::DislodgedUnit.new(unit: Board.unit(:france, :army, "mun"), attacker_from: :bur, by_convoy: false)],
                                 standoffs: [])
    adjustment = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: [], ownership: eighteen,
                                  dislodged_units: [], standoffs: [])
    fall_movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement, units: [], ownership: {},
                                     dislodged_units: [], standoffs: [])
    bad = [
      { position: spring, winner: nil, skipped: :retreat },           # skipped other than :adjustment
      { position: spring, winner: :xyz, skipped: nil },               # not a power
      { position: final, winner: :germany, skipped: :adjustment },    # a winner and a skipped phase
      { position: spring, winner: :germany, skipped: nil },           # a winner whose position is not the final one
      { position: seventeen, winner: :germany, skipped: nil },        # a winner with too few centers
      { position: standoff, winner: :germany, skipped: nil },         # a final position with a standoff
      { position: dislodged, winner: :germany, skipped: nil },        # a final position with a dislodged unit
      { position: adjustment, winner: :germany, skipped: nil },       # not a retreat position
      { position: final, winner: nil, skipped: :adjustment },         # skipped but not the spring movement
      { position: fall_movement, winner: nil, skipped: :adjustment }  # skipped but the fall
    ]
    bad.each do |fields|
      expect { described_class.new(**fields) }.to raise_error(TA::InvalidInput), fields.inspect
    end
    expect { described_class.new(position: final, winner: :france, skipped: nil) }.to raise_error(TA::InvalidInput, /centers/)
  end

  it "accepts the positions the step gives: a retreat or adjustment position, or a movement one, with no winner and no skipped phase (AC-7.2)" do
    expect(described_class.new(position: final, winner: nil, skipped: nil).winner).to be_nil
  end

  it "leaves the hash form of a position alone, pinned by a literal (AC-7.3)" do
    expect(spring.to_h).to eq("format" => 1, "map" => "classic", "season" => "spring", "year" => 1902, "phase" => "movement",
                              "units" => [], "ownership" => {}, "dislodged_units" => [], "standoffs" => [])
  end
end
```

Note on the `Marshal` edit: `Marshal.dump(skipped)` writes the hash form, which holds the string `"adjustment"` once; `"adjustmenz"` has the same length, so the edited payload loads and `from_h` refuses it.

Run it: it fails (`uninitialized constant ... NextPhase`).

**Green.** Create `lib/trucebearer/adjudicator/next_phase.rb`:

```ruby
# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # What the step between two phases gives (docs/interface.md, "The next phase"): the position to play
    # next, the power that has won alone (or nil), and the phase the step skipped (:adjustment or nil).
    # Storable: its hash form carries format.
    NextPhase = Data.define(:position, :winner, :skipped) do
      include Shape::Marshalable

      def initialize(position:, winner:, skipped:)
        Shape.instance_of!(position, Position, "position")
        Shape.symbol_of(winner, Shape::POWERS, "winner", "power") unless winner.nil?
        unless skipped.nil? || skipped == :adjustment
          raise InvalidInput, "\"skipped\" must be :adjustment or nil, got #{skipped.inspect}"
        end
        check!(position, winner, skipped)
        super(position: position, winner: winner, skipped: skipped)
      end

      def to_h
        { "format" => Shape::FORMAT, "position" => position.to_h, "winner" => winner&.to_s, "skipped" => skipped&.to_s }
      end

      def self.from_h(hash)
        Shape.format!(hash)
        Shape.keys!(hash, %w[format position winner skipped])
        new(position: Position.from_h(hash["position"]),
            winner: hash["winner"].nil? ? nil : Shape.text_of(hash["winner"], Shape::POWERS, "winner", "power"),
            skipped: hash["skipped"].nil? ? nil : Shape.text_of(hash["skipped"], [:adjustment], "skipped", "phase"))
      end

      # The impossible objects: a winner with a skipped phase; a winner whose position is not the final
      # position of a won game (a fall retreat position, nothing dislodged, no standoff, and the winner
      # owns at least the map's victory_centers); a skipped adjustment whose position is not the spring
      # movement position.
      private

      def check!(position, winner, skipped)
        raise InvalidInput, "a winner and a skipped phase cannot go together" if winner && skipped

        if winner
          final = position.season == :fall && position.phase == :retreat && position.dislodged_units.empty? && position.standoffs.empty?
          raise InvalidInput, "a winner needs the final position: a fall retreat position with nothing dislodged and no standoff" unless final

          owned = position.ownership.count { |_, owner| owner == winner }
          if owned < Map.classic.victory_centers
            raise InvalidInput, "#{winner.inspect} owns #{owned} supply centers, fewer than the #{Map.classic.victory_centers} that win"
          end
        end
        return unless skipped && !(position.season == :spring && position.phase == :movement)

        raise InvalidInput, "a skipped adjustment phase leads to a spring movement position, got #{position.season.inspect} #{position.phase.inspect}"
      end
    end
  end
end
```

`lib/trucebearer/adjudicator.rb`: add `require_relative "adjudicator/next_phase"` directly after the `adjustments` require (it needs only `Shape`, `Position` and `Map`, all loaded earlier; put it after `adjustments` for reading order). Do not add `TA.next_phase` yet.

**Verify:** the new spec green, then the whole suite. The public-surface spec (`legal_orders_spec.rb:227`) fails now because `TA.constants` gained `NextPhase`: update the `TA.constants` list there in this phase (add `:NextPhase`), and the `singleton_methods` list in Phase 3. **Commit:** "Add the NextPhase value object (#38)".

## Phase 3: `TA.next_phase`: the inputs, the retreat phase and the adjustment phase

**Implements:** FR-1 (D3, D10, D11). **Satisfies:** AC-1.1, AC-1.2, AC-2.1 to AC-2.6, AC-4.1 to AC-4.4, AC-6.1 to AC-6.4 (the parts that don't need the fall step), AC-7.4.

**Red first.** Create `spec/trucebearer/adjudicator/next_phase_spec.rb` with the first spec the Issue asks for (AC-1.1), plus the rest of this phase:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/adjusting"
require_relative "../../support/retreating"

# TA.next_phase (spec 038). The fall step is in the second half of this file.
RSpec.describe "TA.next_phase" do
  def retreat(units: [], ownership: {}, dislodged: [], standoffs: [], season: :spring, year: 1901)
    TA::Position.new(map: "classic", season: season, year: year, phase: :retreat, units: units, ownership: ownership,
                     dislodged_units: dislodged, standoffs: standoffs)
  end

  def adjustment(units: [], ownership: {}, dislodged: [], standoffs: [], season: :fall, year: 1901)
    TA::Position.new(map: "classic", season: season, year: year, phase: :adjustment, units: units, ownership: ownership,
                     dislodged_units: dislodged, standoffs: standoffs)
  end

  def unit(power, type, at) = Board.unit(power, type, at)
  let(:eighteen) { TA::Map.classic.supply_centers.first(18).to_h { [_1, :germany] } }

  describe "a spring retreat position with no dislodged units" do
    let(:given) do
      retreat(units: [unit(:france, :army, "par")], ownership: { par: :france }, standoffs: [:bur])
    end

    it "gives the fall of the same year in the movement phase, without the standoff (AC-1.1)" do
      step = TA.next_phase(given)
      expect(step).to be_a(TA::NextPhase)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                                   units: [unit(:france, :army, "par")], ownership: { par: :france },
                                                   dislodged_units: [], standoffs: []))
      expect(step.winner).to be_nil
      expect(step.skipped).to be_nil
    end

    it "is deterministic, and leaves the given position alone (AC-1.2, AC-6.4)" do
      first = TA.next_phase(given)
      expect(TA.next_phase(given)).to eq(first)
      expect(TA.next_phase(TA::Position.from_h(JSON.parse(JSON.generate(given.to_h))))).to eq(first)
      expect(given.phase).to eq(:retreat)
      expect(given.standoffs).to eq([:bur])
    end
  end

  # (the file continues below; it closes once, at the end of Phase 4's specs)
```

The rest of the first half, each a separate `it`, written in this phase (the code is in the plan so that the phase can be read alone):

```ruby
  describe "a retreat position that still has dislodged units" do
    let(:fallen) { [Retreating.dislodged_unit(:germany, :army, "mun", :bur)] }

    it "comes back unchanged in the spring, with nothing skipped and nobody won (AC-2.1)" do
      given = retreat(units: [unit(:france, :army, "mun")], ownership: { mun: :germany }, dislodged: fallen, standoffs: [:ruh])
      step = TA.next_phase(given)
      expect(step.position).to eq(given)
      expect([step.winner, step.skipped]).to eq([nil, nil])
    end

    it "comes back unchanged in the fall, with no ownership change yet (AC-2.2, AC-2.5)" do
      given = retreat(units: [unit(:france, :army, "mun")], ownership: { mun: :germany }, dislodged: fallen, season: :fall)
      step = TA.next_phase(given)
      expect(step.position).to eq(given)
      expect(step.position.ownership).to eq(mun: :germany)
    end

    it "is what TA.adjudicate gives for a movement phase in which a unit was dislodged (AC-2.1)" do
      movement = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
                                  units: [unit(:austria, :army, "vie"), unit(:germany, :army, "boh"), unit(:germany, :army, "tyr")],
                                  ownership: {}, dislodged_units: [], standoffs: [])
      moved = TA.adjudicate(movement, [O::Hold.new(power: :austria, at: :vie),
                                       O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
                                       O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)])
      expect(moved.position.dislodged_units).not_to be_empty
      expect(TA.next_phase(moved.position).position).to eq(moved.position)
    end
  end

  describe "a spring retreat phase that is over" do
    it "gives the fall movement phase, whether the phase was played or never needed (AC-2.3, AC-2.4)" do
      movement = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
                                  units: [unit(:austria, :army, "vie"), unit(:germany, :army, "boh")],
                                  ownership: { vie: :austria }, dislodged_units: [], standoffs: [])
      never_needed = TA.adjudicate(movement, []).position          # nobody dislodged: a retreat position, empty
      expect(never_needed.phase).to eq(:retreat)
      step = TA.next_phase(never_needed)
      expect([step.position.season, step.position.year, step.position.phase]).to eq([:fall, 1901, :movement])
      expect(step.position.units).to eq(never_needed.units)
      expect(step.position.ownership).to eq(vie: :austria)

      fallen = retreat(units: [unit(:france, :army, "mun")], ownership: { mun: :germany },
                       dislodged: [Retreating.dislodged_unit(:germany, :army, "mun", :bur)])
      played = TA.adjudicate(fallen, [O::Retreat.new(power: :germany, at: :mun, destination: L.new(province: :ruh))]).position
      expect(played.dislodged_units).to be_empty
      after = TA.next_phase(played)
      expect([after.position.season, after.position.phase]).to eq([:fall, :movement])
      expect(after.position.units.map { [_1.power, _1.location.province] }).to contain_exactly([:france, :mun], [:germany, :ruh])
      expect(after.position.ownership).to eq(mun: :germany)         # nothing is captured in the spring
      expect([after.winner, after.skipped]).to eq([nil, nil])
    end

    it "makes no solo victory in the spring, whatever a power owns (AC-2.6)" do
      step = TA.next_phase(retreat(ownership: eighteen))
      expect(step.winner).to be_nil
      expect(step.position.phase).to eq(:movement)
    end
  end

  describe "an adjustment position, read as over (spec 037 D11)" do
    it "gives the spring of the next year in the movement phase (AC-4.1)" do
      given = adjustment(units: [unit(:france, :army, "par"), unit(:france, :army, "bre")], ownership: { par: :france, bre: :france })
      step = TA.next_phase(given)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :spring, year: 1902, phase: :movement,
                                                   units: given.units, ownership: given.ownership, dislodged_units: [], standoffs: []))
      expect([step.winner, step.skipped]).to eq([nil, nil])
    end

    it "drops a stale dislodged unit and standoff (AC-4.2)" do
      stale = adjustment(units: [unit(:france, :army, "bur")], dislodged: [Retreating.dislodged_unit(:germany, :army, "bur", :mun)], standoffs: [:pic])
      step = TA.next_phase(stale)
      expect([step.position.dislodged_units, step.position.standoffs]).to eq([[], []])
      expect(step.position.units).to eq(stale.units)
    end

    it "does not look at the season (AC-4.3)" do
      step = TA.next_phase(adjustment(season: :spring, year: 1905))
      expect([step.position.season, step.position.year, step.position.phase]).to eq([:spring, 1906, :movement])
    end

    it "makes no solo victory here, even with 18 centers (AC-4.4)" do
      step = TA.next_phase(adjustment(ownership: eighteen))
      expect(step.winner).to be_nil
      expect(step.position.ownership).to eq(eighteen)
    end
  end

  describe "the inputs it refuses (AC-6.1, AC-6.2, AC-6.3)" do
    it "raises for a value that is not a position, naming it" do
      [nil, {}, TA::Map.classic.starting_position.to_h, "retreat"].each do |bad|
        expect { TA.next_phase(bad) }.to raise_error(TA::InvalidInput, /position.*#{Regexp.escape(bad.inspect)}/)
      end
    end

    it "raises for a movement-phase position, the starting position among them, and says why" do
      [TA::Map.classic.starting_position, Board.position(unit(:france, :army, "par"))].each do |movement|
        expect { TA.next_phase(movement) }.to raise_error(TA::InvalidInput, /movement.*not the end of a phase/)
      end
    end

    it "raises for nothing else: a retreat or adjustment position of either season gives an answer (the fall step is in Phase 4)" do
      pending_retreat = ->(season) { retreat(season: season, dislodged: [Retreating.dislodged_unit(:germany, :army, "mun", :bur)]) }
      [retreat(season: :spring), adjustment(season: :spring), adjustment(season: :fall),
       pending_retreat.(:spring), pending_retreat.(:fall)].each do |position|
        expect { TA.next_phase(position) }.not_to raise_error
      end
    end
  end
```

And in `legal_orders_spec.rb` (lines 225 to 228) add `:next_phase` to the `singleton_methods` list, add `:NextPhase` to the constants list (already done in Phase 2), and add `expect { TA::PhaseStep }.to raise_error(NameError, /private constant/)` after the existing `TA::Retreats` line. Change the example's description to "adds the next-phase entry point, and keeps the generator private".

Run: `TA.next_phase` is undefined, so everything fails. That is the red.

**Green.** Create `lib/trucebearer/adjudicator/phase_step.rb`:

```ruby
# frozen_string_literal: true

module Trucebearer
  module Adjudicator
    # Internal: the step between two phases (docs/interface.md `## The next phase`, spec 038). It reads the
    # position as the end of a phase by the table of D3, and calls the adjustment code for the end of a fall.
    module PhaseStep
      module_function

      # TA.next_phase.
      def call(position)
        Shape.instance_of!(position, Position, "position")
        case position.phase
        when :movement
          raise InvalidInput, "a movement-phase position is not the end of a phase (TA.adjudicate returns a retreat-phase position), got #{position.season.inspect} #{position.year}"
        when :adjustment then spring_of_next_year(position)
        else retreat_ended(position)
        end
      end

      # The same board in another place in the calendar. Dislodged units and standoffs are dropped: only a
      # retreat position holds them, and an adjustment position doesn't need them.
      def moved(position, season: position.season, year: position.year, phase: position.phase, ownership: position.ownership)
        Position.new(map: position.map, season: season, year: year, phase: phase, units: position.units, ownership: ownership,
                     dislodged_units: [], standoffs: [])
      end

      def spring_of_next_year(position)
        NextPhase.new(position: moved(position, season: :spring, year: position.year + 1, phase: :movement), winner: nil, skipped: nil)
      end

      def retreat_ended(position)
        return NextPhase.new(position: position, winner: nil, skipped: nil) unless position.dislodged_units.empty?

        if position.season == :spring
          NextPhase.new(position: moved(position, season: :fall, phase: :movement), winner: nil, skipped: nil)
        else
          fall_ended(position)
        end
      end

      # The end of a year: Phase 4 (below the retreat step in the same module).
      def fall_ended(position)
        raise NotImplementedError, "Phase 4"
      end
    end
    private_constant :PhaseStep
  end
end
```

The `fall_ended` body above exists only so that Phase 3's specs can load and run before Phase 4. Phases 3 and 4 are written red-first one after the other and committed together at the end of Phase 4, so no commit ships the stub.

`lib/trucebearer/adjudicator.rb`: add `require_relative "adjudicator/phase_step"` after `adjudicate_adjustment` (it needs `Adjustments`, `NextPhase`, `Position`), and, after `legal_builds`:

```ruby
    # Works out the phase that follows the one that has just been adjudicated (docs/interface.md, "The next phase"):
    # a NextPhase with the position to play, the power that has won alone (or nil) and the phase skipped
    # (:adjustment or nil). Raises InvalidInput only for an argument that is not a position, and for a
    # position in the movement phase, which is never the end of a phase.
    def self.next_phase(position) = PhaseStep.call(position)
```

**Verify:** `bundle exec rspec spec/trucebearer/adjudicator/next_phase_spec.rb spec/trucebearer/adjudicator/next_phase_value_spec.rb spec/trucebearer/adjudicator/legal_orders_spec.rb` green (no Phase 3 example reaches the stub); whole suite green. **No commit yet:** the stub of `fall_ended` is replaced in Phase 4, and Phases 3 and 4 are committed once.

## Phase 4: The end of a fall: ownership, solo victory, the adjustment phase

**Implements:** FR-1 (D5, D6, D7). **Satisfies:** AC-3.1 to AC-3.10, AC-5.1 to AC-5.6, and the fall rows of AC-6.3.

**Red first.** Append to `next_phase_spec.rb` (second half of the file): specs for each AC, in three groups. The positions are written in full so that each runs alone.

```ruby
  describe "the end of a fall" do
    def fall(units: [], ownership: {}, standoffs: [], dislodged: [])
      retreat(units: units, ownership: ownership, standoffs: standoffs, dislodged: dislodged, season: :fall)
    end
    let(:france) { fall(units: [unit(:france, :army, "par"), unit(:france, :army, "pic")], ownership: { par: :france }) }       # a disband is due
    let(:germany) { fall(units: [unit(:germany, :army, "pru"), unit(:germany, :army, "sil")], ownership: { kie: :germany, mun: :germany, war: :germany }) } # a build, Kiel free

    it "captures a center that holds a unit, and keeps every other owner (AC-3.1)" do
      given = fall(units: [unit(:germany, :army, "bel"), unit(:france, :army, "mun")], ownership: { mun: :germany, ber: :germany })
      expect(TA.next_phase(given).position.ownership).to eq(bel: :germany, ber: :germany, mun: :france)
    end

    it "opens the adjustment phase when a power has a disband due (AC-3.2)" do
      step = TA.next_phase(france)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment,
                                                   units: france.units, ownership: { par: :france }, dislodged_units: [], standoffs: []))
      expect([step.winner, step.skipped]).to eq([nil, nil])
    end

    it "opens it when a power has a build due and a free home center (AC-3.3)" do
      expect(TA.next_phase(germany).position.phase).to eq(:adjustment)
    end

    it "skips it when every power has as many units as centers (AC-3.4)" do
      balanced = fall(units: [unit(:france, :army, "par")], ownership: { par: :france })
      step = TA.next_phase(balanced)
      expect(step.position).to eq(TA::Position.new(map: "classic", season: :spring, year: 1902, phase: :movement,
                                                    units: balanced.units, ownership: { par: :france }, dislodged_units: [], standoffs: []))
      expect([step.winner, step.skipped]).to eq([nil, :adjustment])
    end

    it "skips it when the only builds owed have no free home center, though the count still shows them (AC-3.5)" do
      crowded = fall(units: %w[par bre mar].map { unit(:france, :army, _1) }, ownership: { par: :france, bre: :france, mar: :france, bel: :france })
      step = TA.next_phase(crowded)
      expect([step.position.season, step.position.year, step.position.phase, step.skipped]).to eq([:spring, 1902, :movement, :adjustment])
      count = TA.adjustment_counts(TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: crowded.units,
                                                    ownership: crowded.ownership, dislodged_units: [], standoffs: [])).find { _1.power == :france }
      expect(count.builds).to eq(1)
      no_home = fall(units: [], ownership: { bel: :france, spa: :france })       # two builds owed, no home center owned
      expect(TA.next_phase(no_home).skipped).to eq(:adjustment)
    end

    it "plays it when one power can build and another can't (AC-3.6)" do
      mixed = fall(units: %w[par bre mar].map { unit(:france, :army, _1) } + %w[rom ven].map { unit(:italy, :army, _1) },
                   ownership: { par: :france, bre: :france, mar: :france, bel: :france, nap: :italy, rom: :italy, ven: :italy })
      expect(TA.next_phase(mixed).position.phase).to eq(:adjustment)
    end

    it "plays it when a power has units and no centers (AC-3.7)" do
      expect(TA.next_phase(fall(units: [unit(:france, :army, "bur"), unit(:france, :army, "pic")])).position.phase).to eq(:adjustment)
    end

    it "carries the board of spec 037 AC-2.5 through the flow (AC-3.8, AC-4.5)" do
      movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                  units: [Board.unit(:france, :army, "bur"), Board.unit(:france, :army, "pic"), Board.unit(:france, :army, "par"),
                                          Board.unit(:france, :fleet, "bre"), Board.unit(:germany, :army, "bel")],
                                  ownership: { par: :france, bre: :france, mar: :france, spa: :france, bel: :germany, ber: :germany, kie: :germany, mun: :germany },
                                  dislodged_units: [], standoffs: [])
      moved = TA.adjudicate(movement, [O::Hold.new(power: :germany, at: :bel),
                                       O::Move.new(power: :france, at: :pic, destination: L.new(province: :bel)),
                                       O::SupportMove.new(power: :france, at: :bur, from: :pic, to: :bel)])
      pending = TA.next_phase(moved.position)
      expect(pending.position).to eq(moved.position)                      # a unit was dislodged: the retreat phase is next
      retreated = TA.adjudicate(pending.position, [])
      step = TA.next_phase(retreated.position)
      expect([step.position.season, step.position.year, step.position.phase]).to eq([:fall, 1901, :adjustment])
      expect(step.position.ownership[:bel]).to eq(:france)
      france = TA.adjustment_counts(step.position).find { _1.power == :france }
      expect([france.centers, france.units, france.builds, france.disbands]).to eq([5, 4, 1, 0])

      built = TA.adjudicate(step.position, [O::Build.new(power: :france, at: :mar, unit_type: :army)])   # AC-4.5
      expect(built.outcomes.first.result).to eq(:succeeded)
      next_year = TA.next_phase(built.position)
      expect([next_year.position.season, next_year.position.year, next_year.position.phase]).to eq([:spring, 1902, :movement])
      expect(next_year.position.units.any? { _1.power == :france && _1.location.province == :mar }).to be(true)
      expect(next_year.position.ownership.values.count(:france)).to eq(5)
    end

    it "changes only the ownership, whichever position it gives (AC-3.9)" do
      [france, germany, fall(units: [unit(:france, :army, "par")], ownership: { par: :france })].each do |given|
        step = TA.next_phase(given)
        expect(step.position.units).to eq(given.units)
        expect(step.position.ownership).to eq(TA.capture_centers(given).ownership)
        expect(step.position.year).to eq(given.year).or eq(given.year + 1)
      end
    end

    it "drops a standoff in every next position (AC-3.10)" do
      expect(TA.next_phase(fall(units: france.units, ownership: { par: :france }, standoffs: [:bur])).position.standoffs).to eq([])
      expect(TA.next_phase(fall(units: [unit(:france, :army, "par")], ownership: { par: :france }, standoffs: [:bur])).position.standoffs).to eq([])
    end
  end

  describe "the solo victory (D5)" do
    def fall(units: [], ownership: {}, standoffs: [])
      retreat(units: units, ownership: ownership, standoffs: standoffs, season: :fall)
    end
    let(:first_seventeen) { eighteen.first(17).to_h }

    it "is won by a power that owns 18 centers after the ownership change, with no adjustment phase (AC-5.1)" do
      step = TA.next_phase(fall(ownership: eighteen, standoffs: [:bur]))
      expect(step.winner).to eq(:germany)
      expect(step.skipped).to be_nil
      expect(step.position).to eq(retreat(ownership: eighteen, season: :fall))      # final: the fall retreat position, no standoff
    end

    it "is won by the 18th center taken this fall (AC-5.2)" do
      nap = unit(:germany, :army, "nap")
      step = TA.next_phase(fall(units: [nap], ownership: first_seventeen))
      expect(step.winner).to eq(:germany)
      expect(step.position.ownership).to eq(first_seventeen.merge(nap: :germany))
    end

```

The board of AC-5.3: Germany owns the first 18 centers (Munich among them) and has armies in Munich, Kiel, Berlin, Silesia, Bohemia and Tyrolia; France has armies in Burgundy and the Ruhr, and takes Munich with support. Every neighbour of Munich is then occupied, or is the attacker's province (Burgundy), so the German army has no retreat.

```ruby
    it "counts after the ownership change: a power at 18 that loses one to a captor is not the winner (AC-5.3)" do
      german = %w[mun kie ber sil boh tyr].map { unit(:germany, :army, _1) }
      movement = TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :movement,
                                  units: german + %w[bur ruh].map { unit(:france, :army, _1) },
                                  ownership: eighteen, dislodged_units: [], standoffs: [])
      moved = TA.adjudicate(movement, [O::Move.new(power: :france, at: :bur, destination: L.new(province: :mun)),
                                       O::SupportMove.new(power: :france, at: :ruh, from: :bur, to: :mun)])
      expect(moved.position.dislodged_units.map { _1.unit.location.province }).to eq([:mun])
      pending = TA.next_phase(moved.position)
      expect(pending.position).to eq(moved.position)
      settled = TA.adjudicate(pending.position, [])
      expect(settled.outcomes.map { [_1.order.class, _1.result] }).to eq([[O::Disband, :disbanded]])
      step = TA.next_phase(settled.position)
      expect(step.position.ownership[:mun]).to eq(:france)
      expect(step.position.ownership.values.count(:germany)).to eq(17)
      expect(step.winner).to be_nil
    end

    it "does not win with 17 and 16 centers, and goes on to Story 3's choice (AC-5.4)" do
      sixteen = (TA::Map.classic.supply_centers - first_seventeen.keys).first(16).to_h { [_1, :italy] }
      step = TA.next_phase(fall(ownership: first_seventeen.merge(sixteen)))
      expect(step.winner).to be_nil
      expect(step.position.phase).to eq(:adjustment)
    end

    it "gives no adjustment phase to a won game, whatever is due (AC-5.5)" do
      # Germany owns 18 centers and has 19 armies (a disband is due), and Italy owns two home centers and has no unit (builds are due).
      germans = %w[boh bur pic gas ruh sil gal tyr pie tus apu alb arm fin lvn pru ukr wal yor].map { unit(:germany, :army, _1) }
      step = TA.next_phase(fall(units: germans, ownership: eighteen.merge(rom: :italy, ven: :italy)))
      expect(step.winner).to eq(:germany)
      expect(step.position.phase).to eq(:retreat)
      expect(step.skipped).to be_nil
    end

    it "gives an answer for any fall retreat position that has no dislodged unit (AC-6.3)" do
      [fall, fall(standoffs: [:bur]), fall(ownership: eighteen)].each { |position| expect { TA.next_phase(position) }.not_to raise_error }
    end

    it "gives the same answer for the final position it gave (AC-5.6)" do
      first = TA.next_phase(fall(units: [unit(:germany, :army, "nap")], ownership: first_seventeen))
      expect(TA.next_phase(first.position)).to eq(first)
    end
  end
end
```

Run: red (`NotImplementedError`).

**Green.** Replace `fall_ended` in `phase_step.rb`:

```ruby
      # The end of a year: capture, then the solo victory, then the adjustment phase or the next spring.
      def fall_ended(position)
        final = moved(Adjustments.capture_centers(position), phase: :retreat)
        winner = solo_winner(final)
        return NextPhase.new(position: final, winner: winner, skipped: nil) if winner

        adjustment = moved(final, phase: :adjustment)
        return NextPhase.new(position: adjustment, winner: nil, skipped: nil) if adjustment_due?(adjustment)

        NextPhase.new(position: moved(final, season: :spring, year: final.year + 1, phase: :movement), winner: nil, skipped: :adjustment)
      end

      # The power that owns at least the map's victory_centers (there can be only one: the map data makes the
      # threshold more than half), or nil.
      def solo_winner(position)
        threshold = Adjustments::MAP.victory_centers
        position.ownership.values.tally.find { |_, centers| centers >= threshold }&.first
      end

      # Some power must disband, or is owed a build that it can place (spec 038 D6).
      def adjustment_due?(adjustment)
        Adjustments.counts(adjustment).any? do |count|
          count.disbands.positive? ||
            (count.builds.positive? && !Adjustments.legal_builds(adjustment, count.power).empty?)
        end
      end
```

Delete the placeholder `fall_ended` and its comment. `Adjustments::MAP` is a constant of a private module (`private_constant :Adjustments` hides it from outside the namespace, not from `Trucebearer::Adjudicator::PhaseStep`'s own lexical scope), so it resolves here.

**Verify:** `bundle exec rspec spec/trucebearer/adjudicator/next_phase_spec.rb` green; whole suite green. **Commit once, for Phases 3 and 4 together:** "Add TA.next_phase: the phases, the solo victory and the skipped adjustment (#38)".

## Phase 5: Scenario fixtures

**Implements:** FR-4. **Satisfies:** AC-8.1, AC-8.2, AC-8.3 (review).

**Red first.** Create `spec/trucebearer/adjudicator/next_phase_fixtures_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/next_phase_fixtures"

# The hand-written scenarios of spec 038 (Story 8). The DATC has no cases for the step between phases.
RSpec.describe "spec/next_phase fixtures" do
  it "holds the 25 scenarios, each named by a number and a slug (AC-8.1)" do
    expect(NextPhaseFixtures.files.size).to eq(25)
    expect(NextPhaseFixtures.files.map { File.basename(_1) }).to all(match(/\A\d\d-[a-z0-9-]+\.yml\z/))
  end

  NextPhaseFixtures.load_all.each do |scenario|
    it "gives the expected next position, winner and skipped phase: #{scenario.name} (AC-8.1)" do
      step = TA.next_phase(scenario.given)
      expect(step.position.to_h).to eq(scenario.expected_position.to_h)
      expect(step.winner).to eq(scenario.winner)
      expect(step.skipped).to eq(scenario.skipped)
    end
  end

  describe "the loader (AC-8.2)" do
    good = { "summary" => "s", "given" => { "season" => "spring", "year" => 1901, "phase" => "retreat", "units" => [], "ownership" => {} },
             "expect" => { "position" => "same", "winner" => nil, "skipped" => nil } }

    it "accepts a well-formed scenario" do
      expect(NextPhaseFixtures.parse(good, "01-ok").name).to eq("01-ok")
    end

    it "rejects a missing or unknown key, at each level" do
      expect { NextPhaseFixtures.parse(good.reject { |k, _| k == "given" }, "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /given/)
      expect { NextPhaseFixtures.parse(good.merge("extra" => 1), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /extra/)
      expect { NextPhaseFixtures.parse(good.merge("given" => good["given"].merge("colour" => 1)), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /colour/)
      expect { NextPhaseFixtures.parse(good.merge("given" => good["given"].reject { |k, _| k == "year" }), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /year/)
      expect { NextPhaseFixtures.parse(good.merge("expect" => { "position" => "same", "winner" => nil }), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /skipped/)
      expect { NextPhaseFixtures.parse(good.merge("expect" => good["expect"].merge("position" => { "season" => "fall" })), "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /year|phase|units/)
    end

    it "rejects a center given to two powers, and an unreadable position" do
      twice = good.merge("given" => good["given"].merge("ownership" => { "par" => "france" }, "owners" => { "germany" => ["par"] }))
      expect { NextPhaseFixtures.parse(twice, "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /par/)
      bad_unit = good.merge("given" => good["given"].merge("units" => [{ "power" => "france", "type" => "army", "at" => "xyz" }]))
      expect { NextPhaseFixtures.parse(bad_unit, "01-x") }.to raise_error(NextPhaseFixtures::FormatError, /bad position/)
    end
  end
end
```

Run it: it fails to load (`cannot load such file next_phase_fixtures`).

**Green.** Create `spec/support/next_phase_fixtures.rb`:

```ruby
# frozen_string_literal: true

require "yaml"
require "trucebearer/adjudicator"
require_relative "board"

# Reads the hand-written scenarios in spec/next_phase/ (spec 038, Story 8): one YAML file for each, named
# by a number and a slug.
#
#   summary                        a sentence in our own words
#   given                          the position handed to TA.next_phase:
#     season, year, phase          as in the hash form
#     units                        [{power, type, at}] ("spa/nc" names a coast)
#     ownership                    {center: power}
#     owners                       {power: [center, ...]}, joined with `ownership` (a center may not be in both)
#     dislodged                    optional [{power, type, at, from, by_convoy}]
#     standoffs                    optional [province]
#   expect
#     position                     the string "same" (the given position comes back) or a mapping with the same
#                                  keys as `given`, in which `dislodged` and `standoffs` are optional
#     winner, skipped              a power or null, and "adjustment" or null
module NextPhaseFixtures
  class FormatError < StandardError; end

  Scenario = Data.define(:name, :summary, :given, :expected_position, :winner, :skipped)

  DIR = File.expand_path("../next_phase", __dir__)
  TOP = %w[summary given expect].freeze
  POSITION = %w[season year phase units ownership owners dislodged standoffs].freeze
  POSITION_REQUIRED = %w[season year phase units].freeze
  UNIT = %w[power type at].freeze
  DISLODGED = %w[power type at from by_convoy].freeze
  EXPECT = %w[position winner skipped].freeze

  module_function

  def files = Dir[File.join(DIR, "*.yml")].sort
  def load_all = files.map { |path| load_file(path) }

  def load_file(path)
    parse(YAML.safe_load_file(path, permitted_classes: [], aliases: false), File.basename(path, ".yml"))
  end

  def fail!(name, message) = raise(FormatError, "#{name}: #{message}")

  def keys!(hash, allowed, required, name, where)
    fail!(name, "#{where} must be a mapping, got #{hash.inspect}") unless hash.is_a?(Hash)
    (hash.keys - allowed).each { |key| fail!(name, "unknown key #{key.inspect} in #{where}") }
    (required - hash.keys).each { |key| fail!(name, "missing key #{key.inspect} in #{where}") }
  end

  def parse(data, name)
    keys!(data, TOP, TOP, name, "the top level")
    given = position(data["given"], name, "given")
    expect = data["expect"]
    keys!(expect, EXPECT, EXPECT, name, "\"expect\"")
    expected = expect["position"] == "same" ? given : position(expect["position"], name, "expect.position")
    Scenario.new(name: name, summary: data["summary"], given: given, expected_position: expected,
                 winner: expect["winner"]&.to_sym, skipped: expect["skipped"]&.to_sym)
  end

  def position(data, name, where)
    keys!(data, POSITION, POSITION_REQUIRED, name, where)
    ownership = (data["ownership"] || {}).to_h { |center, power| [center.to_sym, power.to_sym] }
    (data["owners"] || {}).each do |power, centers|
      centers.each do |center|
        fail!(name, "#{center} is given to two powers in #{where}") if ownership.key?(center.to_sym)
        ownership[center.to_sym] = power.to_sym
      end
    end
    units = data["units"].map { |unit| unit!(unit, name) }
    dislodged = (data["dislodged"] || []).map { |entry| dislodged!(entry, name) }
    TA::Position.new(map: "classic", season: data["season"].to_sym, year: data["year"], phase: data["phase"].to_sym, units: units,
                     ownership: ownership, dislodged_units: dislodged, standoffs: (data["standoffs"] || []).map(&:to_sym))
  rescue TA::InvalidInput, NoMethodError => e
    fail!(name, "bad position in #{where}: #{e.message}")
  end

  def unit!(unit, name)
    keys!(unit, UNIT, UNIT, name, "a unit")
    Board.unit(unit["power"].to_sym, unit["type"].to_sym, unit["at"])
  end

  def dislodged!(entry, name)
    keys!(entry, DISLODGED, DISLODGED, name, "a dislodged unit")
    TA::DislodgedUnit.new(unit: Board.unit(entry["power"].to_sym, entry["type"].to_sym, entry["at"]),
                          attacker_from: entry["from"].to_sym, by_convoy: entry["by_convoy"])
  end
end
```

Note: `FormatError` raised inside `position` for a missing "year" key happens in `keys!` before the rescue, so the message names the key. `rescue ... NoMethodError` turns a `nil.to_sym` into a "bad position" error. `TA::InvalidInput` for `xyz` also becomes "bad position".

Create the 25 files in `spec/next_phase/`. Every `given` is year 1901, and `first17` stands for the list `[ank, bel, ber, bre, bud, bul, con, den, edi, gre, hol, kie, lon, lvp, mar, mos, mun]`, `first18` for those plus `nap`; the files spell the lists out (no YAML anchors, the loader refuses aliases). Each file starts with `summary:` in our own words. `p` below is the position keys; written here in compact form, the files use the block form of `spec/datc/adjustment/6.J.1.yml`.

| # | File | given (phase retreat unless said) | expect |
|---|---|---|---|
| 01 | `01-spring-retreat-over.yml` | spring; units france army par; ownership par france; standoffs [bur] | position: fall 1901 movement, same units, ownership par france; winner null; skipped null |
| 02 | `02-spring-retreat-pending.yml` | spring; units france army mun; ownership mun germany; dislodged germany army mun from bur by_convoy false | position same; null; null |
| 03 | `03-fall-retreat-pending.yml` | as 02 but fall | position same; null; null |
| 04 | `04-fall-build-due.yml` | fall; units germany army pru, germany army sil; ownership kie, mun, war germany | fall 1901 adjustment, same units and ownership; null; null |
| 05 | `05-fall-disband-due.yml` | fall; units france army par, france army pic; ownership par france | fall 1901 adjustment, same; null; null |
| 06 | `06-fall-balanced-skipped.yml` | fall; units france army par; ownership par france | spring 1902 movement, same units and ownership; null; adjustment |
| 07 | `07-fall-build-no-free-home.yml` | fall; units france army par, bre, mar; ownership par, bre, mar, bel france | spring 1902 movement, same; null; adjustment |
| 08 | `08-fall-one-power-can-build.yml` | fall; units france army par, bre, mar; italy army rom, ven; ownership par, bre, mar, bel france; nap, rom, ven italy | fall 1901 adjustment, same; null; null |
| 09 | `09-fall-17-no-winner.yml` | fall; no units; owners germany first17 | fall 1901 adjustment, same; null; null |
| 10 | `10-fall-18-winner.yml` | fall; no units; owners germany first18; standoffs [bur] | position fall 1901 retreat, no units, owners germany first18; winner germany; null |
| 11 | `11-fall-18th-center-by-unit.yml` | fall; units germany army nap; owners germany first17 | fall 1901 retreat, units germany army nap, owners germany first17, ownership nap germany; winner germany; null |
| 12 | `12-fall-18-to-17.yml` | fall; units france army nap; owners germany first18 | fall 1901 adjustment, units france army nap, owners germany first17, ownership nap france; null; null |
| 13 | `13-spring-18-no-winner.yml` | spring; no units; owners germany first18 | fall 1901 movement, owners germany first18; null; null |
| 14 | `14-adjustment-over.yml` | phase adjustment, fall; units france army par, bre; ownership par, bre france | spring 1902 movement, same; null; null |
| 15 | `15-adjustment-over-stale.yml` | phase adjustment, fall; units france army bur; dislodged germany army bur from mun by_convoy false; standoffs [pic] | spring 1902 movement; units france army bur; null; null |
| 16 | `16-fall-civil-disorder.yml` | fall; units france army bur, france army pic; no ownership | fall 1901 adjustment, same; null; null |
| 17 | `17-fall-winner-with-disbands.yml` | fall; units germany army boh, bur, pic, gas, ruh, sil, gal, tyr, pie, tus, apu, alb, arm, fin, lvn, pru, ukr, wal, yor (19 armies, none on a center); owners germany first18; ownership rom, ven italy | fall 1901 retreat, same units, owners germany first18, ownership rom, ven italy; winner germany; null |
| 18 | `18-fall-unit-takes-neutral-center.yml` (the summary says the unit may have retreated there; the position can't show it) | fall; units austria army ser; ownership tri, vie, bud austria | fall 1901 adjustment, same units, ownership tri, vie, bud, ser austria; null; null |
| 19 | `19-fall-vacated-center-keeps-owner.yml` | fall; units germany army sil; ownership mun germany | spring 1902 movement, same; null; adjustment |
| 20 | `20-fall-more-than-18.yml` | fall; no units; owners germany first17 plus nap, rom | position fall 1901 retreat, same ownership; winner germany; null |
| 21 | `21-fall-standoff-dropped.yml` | fall; units france army par; ownership par france; standoffs [bur] | spring 1902 movement, same; null; adjustment |
| 22 | `22-adjustment-over-in-spring.yml` | phase adjustment, spring; units france army par; ownership par france | spring 1902 movement, same; null; null |
| 23 | `23-adjustment-over-18-no-winner.yml` | phase adjustment, fall; no units; owners germany first18 | spring 1902 movement, owners germany first18; null; null |
| 24 | `24-fall-empty-power-skipped.yml` | fall; units france army par, turkey army smy; ownership par france; smy turkey | spring 1902 movement, same; null; adjustment |
| 25 | `25-won-position-again.yml` | fall; units germany army nap; owners germany first17; ownership nap germany | position same; winner germany; null |

For example, file 10 in full:

```yaml
summary: "Germany owns eighteen supply centers at the end of a fall: it has won alone, no adjustment phase follows, and the standoff is dropped"
given:
  season: fall
  year: 1901
  phase: retreat
  units: []
  owners:
    germany: [ank, bel, ber, bre, bud, bul, con, den, edi, gre, hol, kie, lon, lvp, mar, mos, mun, nap]
  standoffs: [bur]
expect:
  position:
    season: fall
    year: 1901
    phase: retreat
    units: []
    owners:
      germany: [ank, bel, ber, bre, bud, bul, con, den, edi, gre, hol, kie, lon, lvp, mar, mos, mun, nap]
  winner: germany
  skipped: null
```

and file 12 (the capture-before-count case):

```yaml
summary: "Germany owned eighteen centers before the fall, but a French army now stands in one of them: it is taken, Germany is at seventeen and nobody has won"
given:
  season: fall
  year: 1901
  phase: retreat
  units:
    - {power: france, type: army, at: nap}
  owners:
    germany: [ank, bel, ber, bre, bud, bul, con, den, edi, gre, hol, kie, lon, lvp, mar, mos, mun, nap]
expect:
  position:
    season: fall
    year: 1901
    phase: adjustment
    units:
      - {power: france, type: army, at: nap}
    owners:
      germany: [ank, bel, ber, bre, bud, bul, con, den, edi, gre, hol, kie, lon, lvp, mar, mos, mun]
    ownership: {nap: france}
  winner: null
  skipped: null
```

Check each file's expectations by hand from the rule (the counts in the table were worked out with the home centers of the map data) before running; a fixture the gem fails shows either a fixture mistake or a bug, and the rule decides which. File 17 is the winner who also has disbands due (19 armies on 18 centers) beside a second power owed builds. File 08's France is crowded (no free home center) while Italy has Naples free, which is what makes the adjustment phase played.

**Verify:** `bundle exec rspec spec/trucebearer/adjudicator/next_phase_fixtures_spec.rb` green, then the whole suite. **Commit:** "Add the next-phase scenario fixtures and their loader (#38)".

## Phase 6: The whole-year reference and the walks

**Implements:** FR-1 (checked). **Satisfies:** AC-9.1 to AC-9.5, AC-6.3.

The generator below was prototyped against a stand-in step written from the rule (the reference of this phase): 150 walks ran in 2.5 seconds, reached a winner 25 times, a 17-center near miss 50 times, an adjustment skipped for nothing due 50 times, one skipped for lack of a free home center 55 times, a pending retreat 13 times, and every walk that found no winner reached the spring of 1903. The 100 odd positions covered every combination of phase, season, stale unit and standoffs that the generator makes (a stale unit always comes with standoffs, and a movement position gets neither) at least three times.

**Red first.** Create `spec/trucebearer/adjudicator/next_phase_walk_spec.rb`:

```ruby
# frozen_string_literal: true

require "trucebearer/adjudicator"
require_relative "../../support/board"
require_relative "../../support/next_phase_reference"
require_relative "../../support/next_phase_walks"

# Whole years on random boards, against an independent reference (Story 9 of spec 038).
RSpec.describe "TA.next_phase on whole years" do
  threshold = TA::Map.classic.supply_centers.size / 2 + 1
  walks = NextPhaseWalks.walks(count: 150, seed: 3810)   # each: an array of [given, step, from] (from: the phase adjudicated)
  odd = NextPhaseWalks.odd_positions(count: 100, seed: 3811)

  it "gives, at every step, what the reference gives (AC-9.1)" do
    expect(walks.size).to eq(150)
    walks.each_with_index do |triples, index|
      triples.each_with_index do |(given, step, _), at|
        expected = NextPhaseReference.step(given)
        expect(step.position.to_h).to eq(expected[:position]), "walk #{index} step #{at}"
        expect(step.winner).to eq(expected[:winner]), "walk #{index} step #{at}"
        expect(step.skipped).to eq(expected[:skipped]), "walk #{index} step #{at}"
      end
    end
  end

  it "keeps the invariants of a year (AC-9.2)" do
    walks.each_with_index do |triples, index|
      triples.each do |given, step, _|
        after = step.position
        fall_end = given.season == :fall && given.phase == :retreat && given.dislodged_units.empty?
        expect(after.units).to eq(given.units), "walk #{index}"
        expect(after.ownership.values.tally.count { |_, n| n >= threshold }).to be <= 1, "walk #{index}"
        if fall_end
          changed = after.ownership.reject { |center, power| given.ownership[center] == power }
          expect(changed).to all(satisfy { |center, power| given.units.any? { |u| u.power == power && u.location.province == center } }), "walk #{index}"
        else
          expect(after.ownership).to eq(given.ownership), "ownership changed outside the end of a fall, walk #{index}"
        end
        expect(after.year - given.year).to eq(given.phase == :adjustment || step.skipped == :adjustment ? 1 : 0), "walk #{index}"
        expect(TA::NextPhase.from_h(step.to_h)).to eq(step)
        expect(TA::Position.from_h(after.to_h)).to eq(after)
        expect(TA.next_phase(after)).to eq(step) if step.winner
      end
    end
  end

  it "takes the phases and seasons only as D3 allows, and goes on to the spring of 1903 unless a power wins (AC-9.2)" do
    walks.each_with_index do |triples, index|
      triples.each do |given, step, _|
        shape = [step.position.season, step.position.phase]
        ok = if given.phase == :adjustment then shape == [:spring, :movement]
             elsif !given.dislodged_units.empty? then step.position == given
             elsif given.season == :spring then shape == [:fall, :movement]
             else [[:fall, :retreat], [:fall, :adjustment], [:spring, :movement]].include?(shape)
             end
        expect(ok).to be(true), "walk #{index}: #{given.season} #{given.phase} to #{shape.inspect}"
      end
      last = triples.last[1]
      expect(last.winner || (last.position.year >= 1903)).to be_truthy, "walk #{index}"
    end
  end

  it "reaches every kind of step at least five times (AC-9.3)" do
    seen = NextPhaseWalks.kinds(walks.flatten(1))
    %i[retreat_pending retreat_unneeded adjustment_played skipped_nothing_due skipped_no_free_home winner seventeen_after_capture].each do |kind|
      expect(seen[kind]).to be >= 5, "#{kind}: #{seen[kind]}"
    end
  end

  it "steps an adjudicated adjustment phase on to the spring of the next year (AC-9.4)" do
    played = walks.select { |triples| triples.any? { |_, step, _| step.position.phase == :adjustment } }
    expect(played.size).to be >= 20
    played.each do |triples|
      given = triples.find { |_, step, _| step.position.phase == :adjustment }[1].position
      adjudicated = TA.adjudicate(given, [])
      over = TA.next_phase(adjudicated.position)
      expect([over.position.season, over.position.year, over.position.phase]).to eq([:spring, given.year + 1, :movement])
      expect(over.position.units).to eq(adjudicated.position.units)
    end
  end

  it "answers each odd hand-made position as the reference does, and raises only for a movement position (AC-9.5, AC-6.3)" do
    expect(odd.size).to eq(100)
    expect(odd.count { |p| p.phase == :retreat && p.season == :fall && p.dislodged_units.empty? }).to be >= 5
    expect(odd.count { |p| p.phase == :retreat && p.dislodged_units.empty? && !p.standoffs.empty? }).to be >= 3
    expect(odd.count { |p| p.phase == :adjustment && !p.dislodged_units.empty? }).to be >= 10
    odd.each_with_index do |position, index|
      if position.phase == :movement
        expect { TA.next_phase(position) }.to raise_error(TA::InvalidInput), "odd #{index}"
      else
        step = TA.next_phase(position)
        expected = NextPhaseReference.step(position)
        expect([step.position.to_h, step.winner, step.skipped]).to eq([expected[:position], expected[:winner], expected[:skipped]]), "odd #{index}"
      end
    end
  end
end
```

Run: fails to load (the support files don't exist).

**Green.** Create `spec/support/next_phase_reference.rb`:

```ruby
# frozen_string_literal: true

require_relative "board"

# A slow, independent reference for the step between phases (spec 038). It writes the rule of D3 to D7 again
# from the position and the map data. It doesn't call TA.next_phase, TA.capture_centers, TA.adjustment_counts,
# TA.legal_builds or Map#victory_centers: it counts centers from `ownership` and units from `units`, finds a free
# home center from the map, and takes the threshold as half of the supply centers, plus one.
module NextPhaseReference
  MAP = TA::Map.classic
  THRESHOLD = MAP.supply_centers.size / 2 + 1

  module_function

  # {position: <hash form>, winner:, skipped:} for a retreat or adjustment position.
  def step(position)
    hash = position.to_h
    case position.phase
    when :adjustment
      done(hash, "spring", position.year + 1, "movement", hash["ownership"], nil, nil)
    when :retreat
      return { position: hash, winner: nil, skipped: nil } unless position.dislodged_units.empty?
      return done(hash, "fall", position.year, "movement", hash["ownership"], nil, nil) if position.season == :spring

      fall(position, hash)
    end
  end

  def fall(position, hash)
    owner = position.ownership.dup
    position.units.each { |unit| owner[unit.location.province] = unit.power if MAP.supply_centers.include?(unit.location.province) }
    ownership = owner.sort.to_h { |center, power| [center.to_s, power.to_s] }
    leader, count = owner.values.tally.max_by { |_, n| n }
    return done(hash, "fall", position.year, "retreat", ownership, leader, nil) if count && count >= THRESHOLD

    if due?(position, owner)
      done(hash, "fall", position.year, "adjustment", ownership, nil, nil)
    else
      done(hash, "spring", position.year + 1, "movement", ownership, nil, :adjustment)
    end
  end

  # Some power must disband, or is owed a build and owns a home center that no unit stands in.
  def due?(position, owner)
    Board.powers.any? do |power|
      centers = owner.values.count(power)
      units = position.units.count { |unit| unit.power == power }
      centers < units ||
        (centers > units && MAP.home_centers(power).any? { |home| owner[home] == power && position.units.none? { |unit| unit.location.province == home } })
    end
  end

  def done(hash, season, year, phase, ownership, winner, skipped)
    { position: hash.merge("season" => season, "year" => year, "phase" => phase, "ownership" => ownership,
                           "dislodged_units" => [], "standoffs" => []),
      winner: winner, skipped: skipped }
  end
end
```

The reference returns a pending retreat position's own hash form untouched (its dislodged units and standoffs included). `Hash#==` ignores key order, so the sorted ownership matches `Position#to_h`.

Create `spec/support/next_phase_walks.rb`:

```ruby
# frozen_string_literal: true

require_relative "board"
require_relative "random_boards"
require_relative "retreat_boards"
require_relative "adjustment_boards"

# Seeded whole-year walks for spec 038, Story 9. A walk starts in the spring of 1901 and goes through the phases with
# orders, calling TA.adjudicate and then TA.next_phase after each, until a winner is found or the spring of 1903 begins.
# The starts are biased so that the sample reaches every kind of step: two boards in six hold a power at 17 or 18
# centers with an army on each (so a near miss and a winner), one in six crowds every home center (builds owed and
# nowhere to put them), one in six is built around a fight (so that units are dislodged and a retreat phase is
# pending), and the rest are plain random boards of at most 12 units (cheap to adjudicate).
module NextPhaseWalks
  MAP = TA::Map.classic
  POWERS = MAP.powers.map(&:id).freeze
  CENTERS = MAP.supply_centers.freeze
  NEUTRAL = CENTERS.select { |center| MAP.province(center).home.nil? }.freeze
  FIGHTS = %i[head_to_head supporter_attacked beleaguered circle].freeze

  module_function

  # `count` walks, each an array of [given, step, from]: the position passed to TA.next_phase, its answer, and the
  # phase of the position that was adjudicated to make `given`.
  def walks(count:, seed:)
    rng = Random.new(seed)
    Array.new(count) { |index| walk(rng, index) }
  end

  def walk(rng, index)
    position, kind, first = start(rng, index)
    triples = []
    40.times do
      orders = first || orders_for(rng, position, kind)
      first = nil
      from = position.phase
      given = TA.adjudicate(position, orders).position
      step = TA.next_phase(given)
      triples << [given, step, from]
      break if step.winner

      position = step.position
      break if position.phase == :movement && position.year >= 1903
    end
    triples
  end

  # Boards of kind :hold give no orders (every unit holds); the others get random legal orders.
  def orders_for(rng, position, kind)
    case position.phase
    when :movement then kind == :hold ? [] : RandomBoards.chosen_orders(rng, position, position.units)
    when :retreat then RetreatBoards.orders_for(rng, position)
    else AdjustmentBoards.orders_for(rng, position)
    end
  end

  # [position, kind, first orders or nil]
  def start(rng, index)
    case index % 6
    when 1, 4 then near_win(rng, index)
    when 2 then crowded(rng)
    when 5 then fight(rng)
    else plain(rng, index)
    end
  end

  def army(power, province) = TA::Unit.new(power: power, type: :army, location: TA::Location.new(province: province))

  def spring(units, ownership)
    TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement, units: units, ownership: ownership,
                     dislodged_units: [], standoffs: [])
  end

  # One power holds 17 or 18 centers with an army on each; the others hold a few home centers with armies on them. All hold.
  def near_win(rng, index)
    power = POWERS.sample(random: rng)
    centers = (MAP.home_centers(power) + (CENTERS - MAP.home_centers(power)).shuffle(random: rng)).first(index.odd? ? 17 : 18)
    ownership = centers.to_h { |center| [center, power] }
    units = centers.map { |center| army(power, center) }
    (POWERS - [power]).each do |other|
      (MAP.home_centers(other) - centers).sample(rng.rand(0..2), random: rng).each do |home|
        ownership[home] = other
        units << army(other, home)
      end
    end
    [spring(units, ownership), :hold, nil]
  end

  # Every power owns its home centers with an army on each, and a neutral center besides (most of the time). All hold.
  def crowded(rng)
    ownership = {}
    units = []
    neutral = NEUTRAL.shuffle(random: rng)
    POWERS.each do |power|
      MAP.home_centers(power).each do |home|
        ownership[home] = power
        units << army(power, home)
      end
      ownership[neutral.pop] = power if rng.rand < 0.7
    end
    [spring(units, ownership), :hold, nil]
  end

  # A board built around a fight, so that units are dislodged; its own first orders.
  def fight(rng)
    board, orders = RandomBoards.board(rng, FIGHTS.sample(random: rng))
    ownership = CENTERS.select { rng.rand < 0.5 }.to_h { |center| [center, POWERS.sample(random: rng)] }
    [spring(board.units, ownership), :random, orders]
  end

  def plain(rng, index)
    base = AdjustmentBoards.board(rng, index).first
    [spring(base.units.sample([base.units.size, 12].min, random: rng), base.ownership), :random, nil]
  end

  # Hand-made odd positions: every phase and season in turn, any units and ownership, and, in a retreat or
  # adjustment position, sometimes a stale dislodged unit and sometimes standoffs.
  def odd_positions(count:, seed:)
    rng = Random.new(seed)
    all = MAP.provinces.map(&:id)
    Array.new(count) do |index|
      base = AdjustmentBoards.board(rng, index).first
      phase = %i[movement retreat adjustment][index % 3]
      stale = phase != :movement && (index / 6).even?
      dislodged = stale ? [stale_unit(rng, base)].compact : []
      standoffs = phase != :movement && (stale || index % 5 < 2) ? (all - base.units.map { |unit| unit.location.province }).sample(rng.rand(1..2), random: rng) : []
      TA::Position.new(map: "classic", season: %i[spring fall][(index / 3) % 2], year: 1901 + index, phase: phase,
                       units: base.units, ownership: base.ownership, dislodged_units: dislodged, standoffs: standoffs)
    end
  end

  # A unit of the position as a dislodged unit, its attacker coming from a province next to it (a dislodged unit may
  # share its province with the unit on the board); nil when the position has no unit.
  def stale_unit(rng, position)
    unit = position.units.sample(random: rng)
    return nil unless unit

    from = MAP.provinces.map(&:id).find do |id|
      MAP.adjacent?(unit.type, unit.location, TA::Location.new(province: id, coast: unit.type == :fleet ? MAP.coasts(id).first : nil))
    end
    from && TA::DislodgedUnit.new(unit: unit, attacker_from: from, by_convoy: false)
  end

  # How many steps are of each kind, for the quota of AC-9.3. `from` tells a retreat phase that was never needed (the
  # movement result held no dislodged unit) from one that was played.
  def kinds(triples)
    tally = Hash.new(0)
    triples.each do |given, step, from|
      tally[:retreat_pending] += 1 if step.position.phase == :retreat && !step.winner
      tally[:retreat_unneeded] += 1 if from == :movement && given.dislodged_units.empty?
      tally[:adjustment_played] += 1 if step.position.phase == :adjustment
      tally[:winner] += 1 if step.winner
      next unless given.season == :fall && given.phase == :retreat && given.dislodged_units.empty?

      tally[:seventeen_after_capture] += 1 if step.position.ownership.values.tally.values.max.to_i == 17 && !step.winner
      next unless step.skipped == :adjustment

      owed = POWERS.any? { |power| step.position.ownership.values.count(power) > step.position.units.count { |unit| unit.power == power } }
      tally[owed ? :skipped_no_free_home : :skipped_nothing_due] += 1
    end
    tally
  end
end
```

Both generators were run with a stand-in step before the plan was written (see the note at the top of this phase); the implementer reruns the quotas with the real step and, if a quota is short, changes the bias (the share of boards of a kind, the 17 or 18 target), never a threshold of the spec. `TA.adjudicate` raised for none of the generated orders in the prototype: `RandomBoards.chosen_orders` filters its foreign holds against the orders it gave, and `RetreatBoards.orders_for` gives one order per dislodged unit and one hold for an idle unit.

**Verify:** `bundle exec rspec spec/trucebearer/adjudicator/next_phase_walk_spec.rb` green and the whole file takes no more than about 6 seconds (time it with `time bundle exec rspec spec/trucebearer/adjudicator/next_phase_walk_spec.rb`: the walks are built when the file loads, so `--profile` would miss most of the time); if it is slower, lower the unit cap in `plain` (12), not the number of walks. The whole suite green. **Commit:** "Walk whole years on random boards against a reference (#38)".

## Phase 7: The record and the examples

**Implements:** FR-5, the rest of Story 10. **Satisfies:** AC-10.1 to AC-10.4, and AC-10.5, AC-10.6 for the pull request.

**Red first.** Create `spec/trucebearer/adjudicator/next_phase_examples_spec.rb` with every example of the new `## The next phase` section of `docs/interface.md` (the three of the spec's "Interface" section and the ones Phase 7 adds), built as the document builds them:

```ruby
# frozen_string_literal: true

require "json"
require "trucebearer/adjudicator"
require_relative "../../support/board"

# Every Ruby example in docs/interface.md under "## The next phase" (AC-10.1), built as the document builds it.
RSpec.describe "docs/interface.md examples: the next phase" do
  let(:board) do
    ->(units, owned) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :adjustment, units: units, ownership: owned, dislodged_units: [], standoffs: []) }
  end
  let(:army) { ->(power, province) { TA::Unit.new(power: power, type: :army, location: L.new(province: province)) } }
  let(:france) { board.([army.(:france, :par), army.(:france, :pic)], { par: :france }) }
  let(:germany) { board.([army.(:germany, :pru), army.(:germany, :sil)], { kie: :germany, mun: :germany, war: :germany }) }
  let(:balanced) { board.([army.(:france, :par)], { par: :france }) }
  # The same positions at the end of a fall's retreat phase.
  let(:over) { ->(position) { TA::Position.new(map: "classic", season: :fall, year: 1901, phase: :retreat, units: position.units, ownership: position.ownership, dislodged_units: [], standoffs: []) } }

  it "gives the adjustment phase, or skips it" do
    step = TA.next_phase(over.(france))
    expect([step.position.phase, step.skipped, step.winner]).to eq([:adjustment, nil, nil])
    expect(TA.next_phase(over.(germany)).position.phase).to eq(:adjustment)
    step = TA.next_phase(over.(balanced))
    expect([step.position.season, step.position.year, step.position.phase, step.skipped]).to eq([:spring, 1902, :movement, :adjustment])
  end

  it "has a hash form that round-trips" do
    step = TA.next_phase(over.(balanced))
    expect(step.to_h.keys).to eq(%w[format position winner skipped])
    expect(TA::NextPhase.from_h(JSON.parse(JSON.generate(step.to_h)))).to eq(step)
  end

  it "reads the threshold from the map, and names the winner" do
    expect(TA::Map.classic.victory_centers).to eq(18)
    owned = TA::Map.classic.supply_centers.first(18).to_h { [_1, :germany] }
    step = TA.next_phase(over.(board.([], owned)))
    expect([step.winner, step.position.phase, step.skipped]).to eq([:germany, :retreat, nil])
    expect(TA.next_phase(step.position)).to eq(step)
  end

  it "raises for a movement position and for a value that is not a position" do
    expect { TA.next_phase(TA::Map.classic.starting_position) }.to raise_error(TA::InvalidInput)
    expect { TA.next_phase(nil) }.to raise_error(TA::InvalidInput)
  end

  it "plays the flow: a retreat position with a dislodged unit comes back, an adjusted year goes on" do
    movement = TA::Position.new(map: "classic", season: :spring, year: 1901, phase: :movement,
                                units: [army.(:austria, :vie), army.(:germany, :boh), army.(:germany, :tyr)], ownership: {}, dislodged_units: [], standoffs: [])
    moved = TA.adjudicate(movement, [O::Hold.new(power: :austria, at: :vie), O::Move.new(power: :germany, at: :boh, destination: L.new(province: :vie)),
                                     O::SupportMove.new(power: :germany, at: :tyr, from: :boh, to: :vie)])
    expect(TA.next_phase(moved.position).position).to eq(moved.position)
    after = TA.next_phase(TA.adjudicate(moved.position, []).position)
    expect([after.position.season, after.position.phase]).to eq([:fall, :movement])
    adjusted = TA.adjudicate(TA.next_phase(over.(france)).position, [])
    expect(TA.next_phase(adjusted.position).position.year).to eq(1902)
  end
end
```

Run it before the document exists: it passes (the gem already does this), so the red for this phase is the spec of the document itself: add to the same file

```ruby
  it "is documented: the section exists, and the old promises are gone (AC-10.2)" do
    text = File.read(File.expand_path("../../../docs/interface.md", __dir__))
    expect(text).to include("## The next phase")
    expect(text).not_to match(/until #38 arrives/i)
    expect(text).not_to match(/is #38's|which #38 calls|\(#38\) calls/)
    expect(text).to include("`Map#victory_centers`")
  end
```

which fails until the document is written.

**Green.** Edit the documents (no code):

1. `docs/interface.md`:
   - **Releases table:** add `| The next phase | 0.3.0 |`.
   - **Map:** a `### Map#victory_centers` section after `Map#supply_centers`: "*Arrives in 0.3.0.* Returns an `Integer`: how many supply centers win the game alone, more than half of them. 18 for the classic map. It comes from the map data." with the example `map.victory_centers # => 18`. The Releases table gets a row for it too (the Map section says 0.1.0 as a whole).
   - **New `## The next phase` section** after `## Adjustments` (before "Change rules"): the table of D3 (the five rows), the flow ("after every `TA.adjudicate`, pass the position of its result to `TA.next_phase`, and play the phase of the position that comes back; never pass a pending adjustment position"), `TA::NextPhase` with its hash form and impossible objects, the skip rule stated plainly as a refinement of the wording of spec 037 ("builds above 0" in `TA.adjustment_counts` is not enough: a power owed builds with no free home center doesn't keep the phase alive, since nothing could be ordered; a power with disbands due always does), the solo victory (threshold, once a year, after the ownership change, before adjustments, no adjustment phase, the final position and its idempotence), and what it leaves out (draws, year limits, eliminations). The examples are the ones of `next_phase_examples_spec.rb`, character for character where possible.
   - **Value objects:** list `TA::NextPhase` among the stored objects (the sentence that lists them) and its `format`.
   - **Errors:** (the heading's "arrives" note names the 0.3.0 additions too) add `TA.next_phase` to the entry points that raise for an argument of the wrong class, add a bullet "from 0.3.0, a movement-phase position given to `TA.next_phase`", and reword the sentence "Once positions and orders have been built without raising, checking, … raise nothing else" to name that one raise.
   - **Replace the four #38 sentences:** "The next position" (line 989): the real next phase is `TA.next_phase` (see "The next phase"); the app no longer builds it itself. "Adjudicating a retreat phase" (line 1128): the last two sentences now point to `TA.next_phase`, which reads that position as "retreat over" and does the ownership change after a fall. "Ownership after a fall" (line 1181): "which `TA.next_phase` calls once the fall's retreat phase is over, and then it decides whether the adjustment phase is needed: a power with disbands due always keeps it, and a power owed builds keeps it only when `TA.legal_builds` lists one (an adjustment phase in which nothing could be ordered is skipped)", which is the wording of spec 037 refined by spec 038 D6. "Adjudicating an adjustment phase" (line 1225): "the next position is the spring of the next year, which `TA.next_phase` works out". Then `grep -n "#38" docs/interface.md` leaves nothing that gives work to #38.
2. `docs/ruleset.md`: rows at lines 52 and 56 say that `TA.next_phase` applies the ownership change and reads the count (they currently say "#38 owns the moment" and "so #38 can ask"). New rows: the solo victory (a rulebook rule: 18 of 34, more than half, the number is map data; **checked at the end of a fall after the ownership change and before the adjustment phase, the maintainer's ruling for #38; no adjustment phase is played in a won game**); when an adjustment phase is skipped (our own contract choice, a refinement of the wording of spec 037: disbands due, or builds due with a free home center, and why); how each phase is read (our own contract choice: the table of D3); the final position of a won game and its idempotence (our own contract choice); and that draws, year limits and eliminations are not rules the gem decides. Each says "DATC: no case".
3. `CHANGELOG.md` → Unreleased → Added: one entry for the next phase (#38) naming `TA.next_phase`, `TA::NextPhase` (hash form, `format` 1), `Map#victory_centers` and the `victory_centers` key of the map data, the skip rule, the solo victory and its timing, and what is left out; amend the three Unreleased lines that name #38 as the one to call (`TA.capture_centers` "for the next-phase step (#38) to call", the retreat entry "ready for the next-phase step", and the "Changed" line "that #38 calls it") to say that `TA.next_phase` does. Nothing goes under "Changed": every change is an addition to a 0.3.0 that no release carries yet, so no "Interface change" Issue is needed, and the pull request description says why.
4. `adjudicator/AGENTS.md`: in "The gem knows", add "working out the next phase and a solo victory" after "adjustment counts"; in the Layout row for `data/maps/`, add "the victory threshold".

**Verify:** `bundle exec rspec` (the whole suite) green; counts recorded for the pull request. `grep -rn "#38" docs/interface.md CHANGELOG.md docs/ruleset.md` shows no sentence that still gives work to #38. **Commit:** "Record the next phase in the interface, the ruleset and the changelog (#38)".

## Requirements coverage

| Requirement | Phase |
|---|---|
| FR-1 `TA.next_phase` (D3, D5, D6, D7, D10, D11) | 3, 4; checked by 5 and 6 |
| FR-2 `TA::NextPhase` (D2, D9) | 2 |
| FR-3 `Map#victory_centers` (D4) | 1 |
| FR-4 Fixtures | 5 |
| FR-5 Documents | 7 |
| Story 1, Story 2, Story 4, Story 6 | 3 |
| Story 3, Story 5 | 4 (AC-5.7, AC-5.8: 1) |
| Story 7 | 2, and AC-7.4 in 3 |
| Story 8 | 5 |
| Story 9 | 6 |
| Story 10 | 7 |

## Commands that prove each "Done when" item

| Item | Command (from `adjudicator/`) |
|---|---|
| The next-phase step and the solo victory, test first | `bundle exec rspec spec/trucebearer/adjudicator/next_phase_spec.rb spec/trucebearer/adjudicator/next_phase_value_spec.rb spec/trucebearer/adjudicator/map_victory_spec.rb` |
| Every hand-off exercised | `bundle exec rspec spec/trucebearer/adjudicator/next_phase_spec.rb -e "AC-2" -e "AC-3.8" -e "AC-4"` (retreat over, `capture_centers` then counts, adjustment over) |
| Fixtures and the whole-year reference | `bundle exec rspec spec/trucebearer/adjudicator/next_phase_fixtures_spec.rb spec/trucebearer/adjudicator/next_phase_walk_spec.rb` |
| Documents updated | `bundle exec rspec spec/trucebearer/adjudicator/next_phase_examples_spec.rb` and `grep -n "#38" docs/interface.md CHANGELOG.md docs/ruleset.md` |
| Everything passes | `bundle exec rspec` (no linter in this gem) |

## Notes for the pull request

- The pull request touches only paths under `adjudicator/`; the description follows `.github/pull_request_template.md`, says "Closes #38", records the implementation review, says that no "Interface change" Issue is opened because every change is an addition, and lists what is owed to the coordinator (the #144 comment, the `repo` Issue for the `docs/architecture.md` boundary list).
- The known red app spec (`rules_engine_adjudicate_spec.rb:43`, #135, #144) is in `web/` and out of scope here.
