# Plan 045: Upgrade to adjudicator-v0.3.0

**Spec:** `spec.md` (1.0.0, approved at Gate A)
**Branch:** `web/45-gem-0.3.0`
**Status:** Draft, for the Opus plan review and Gate B

## Goal

Move the pin to `adjudicator-v0.3.0` and make the existing movement-phase game correct against what 0.3.0 changed, test first. Nothing here plays a retreat or adjustment phase, and nothing uses `TA.next_phase` (spec D1).

Baseline, measured before any edit with the 0.2.0 pin: `bundle exec rspec` 1368 examples, 0 failures (1 minute 19 seconds).

What was checked against the real gem (`adjudicator/`, run read-only with `ruby -I adjudicator/lib`, no file written) while planning, so the specs below assert facts and not guesses:

- A retreat position with one dislodged unit and no orders adjudicates to one outcome, an implied `Disband` (`disbanded`, `submitted` false), and the position stays in phase `retreat`.
- Four dislodged units (Austria's armies in SER and GRE ordered to ALB, in the same province; Austria's army in VIE ordered to BOH; Italy's army in TYR with no order) give `[bounced, bounced, succeeded, disbanded(submitted false)]`, all with `dislodged` false, and a result position with no dislodged units.
- An adjustment position, France with two armies (PAR, MAR) and no owned centers, with one `Disband` of PAR gives `[disbanded (submitted true), disbanded (submitted false)]`; with no orders at all both are implied.
- England with one fleet (NTH) and three owned centers (LON, LVP, EDI) is owed two builds: `Build` orders for LON, LVP, EDI, WAL give `[succeeded, succeeded, ignored, void]`; two builds in LON give `[succeeded, ignored]`.
- A `Build`, a `Retreat` and a `Disband` checked in a movement position are each `legal: false` with `[:wrong_phase]`.
- Hash forms: `{"type"=>"retreat","power"=>…,"at"=>…,"destination"=>{"province"=>…,"coast"=>nil}}`, `{"type"=>"disband","power"=>…,"at"=>…}`, `{"type"=>"build","power"=>…,"at"=>…,"unit_type"=>"army","coast"=>nil}`, each with `"format"=>1`.

Two facts that change the spec's wording slightly, recorded as a patch (Phase 0):

1. `RulesEngine.load_order` builds an order from a *hash* with the gem's `from_h`, which already accepts all nine classes. `ORDER_CLASSES` only matters when it is handed an order *object* (`return value if kind === value`). So AC-2.2's hash half is already true and its object half is the red example.
2. `revealed_phase_with` fixes the stored result position's phase as `retreat`, and takes a hand-written list of outcomes. AC-4.2 needs results that only an adjustment-phase position can hold, so a second helper stores a result made by the real engine (`revealed_phase_with_result`). The builder is not changed.

## Rules for every phase

- Test first: each phase starts with the failing check named in it, run and seen red for the reason stated, before any code.
- One commit per step, plain imperative message, with the `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>` trailer.
- `bundle exec rspec` is never run twice at once. A phase ends with its own files green; the whole suite is run at the end of Phases 1, 3, 4 and 6.
- No spec writes the bare token `TA`, a gem constant or a gem class name (the boundary spec scans `spec/`). Gem data comes from `RulesHelpers` and hash forms.
- A new changelog row in specs 019, 022 and 025 must **not** contain the text "spec 029": `spec_amendments_spec.rb#amendment_row` finds spec 029's row in those files as "the first row that mentions it".

## Files

| File | Phase | Change |
|---|---|---|
| `docs/specs/045-gem-0.3.0/spec.md` | 0 | 1.0.1 patch row (AC-2.2, AC-4.2, D8) |
| `spec/config/gemfile_pin_spec.rb` | 1 | the tag in the expected line |
| `Gemfile`, `Gemfile.lock` | 1 | the tag; the lock by `bundle install` |
| `spec/support/rules_helpers.rb` | 2 | `rules_position` takes `dislodged:` |
| `spec/models/rules_engine_adjudicate_spec.rb` | 2 | the retreat/adjustment example replaces `:43`; the load examples |
| `spec/models/rules_engine_spec.rb` | 2 | the nine classes, as hashes and as objects |
| `spec/models/stored_gem_objects_spec.rb` | 2 | nine order types; an adjustment result round trip |
| `app/models/rules_engine.rb` | 2, 5 | `ORDER_CLASSES` gets three; comments |
| `spec/helpers/outcome_helper_spec.rb`, `app/helpers/outcome_helper.rb` | 3 | two words |
| `spec/views/glyph_partials_spec.rb` | 3 | the word-alone list gains the two kinds |
| `spec/requests/styleguide_spec.rb` | 3 | the every-tag check becomes a subset check |
| `spec/models/seat_orders_spec.rb`, `app/models/seat.rb` | 3 | 25 reasons, nine new sentences, the build refusal |
| `spec/support/results_fixtures.rb` | 3 | `revealed_phase_with_result` |
| `spec/requests/results_spec.rb` | 3, 4 | retreat and adjustment results draw; the paradox sentence |
| `spec/requests/real_results_spec.rb` | 4 | 6.F.14 asserts outcomes; 6.F.16 is new |
| `spec/views/results_partials_spec.rb`, `app/views/results/_section.html.erb` | 4 | the paradox sentence |
| `app/models/phase_results.rb` | 5 | one comment |
| `docs/specs/019…, 022…, 023…, 025…, 029…, 082…/spec.md`, `docs/design-system.md` | 5 | amendment rows, the "six" edits |
| `spec/docs/spec_amendments_spec.rb` | 5 | six examples |

Never `adjudicator/`, `.github/` or a root file.

## Phase 0: Spec patch

**Implements:** spec 1.0.1. **Files:** `docs/specs/045-gem-0.3.0/spec.md`.

Docs only, so no test. A changelog row `1.0.1`, "Patch while planning", and two edits:

- AC-2.2 gains "and given an order *object* of each of the nine classes When `load_order` runs Then it returns that object, not another" (the hash half is already true, see Goal).
- AC-4.2 and D8: the results come from `RulesEngine.adjudicate` on real retreat and adjustment positions, stored by a new helper `revealed_phase_with_result` in `spec/support/results_fixtures.rb`; `revealed_phase_with` is unchanged. The "builder takes the phase" wording goes.

Commit: "Patch spec 045 after reading the code it changes".

## Phase 1: The pin (Story 1)

**Satisfies:** AC-1.1, AC-1.2. **Files:** `spec/config/gemfile_pin_spec.rb`, `Gemfile`, `Gemfile.lock`.

1. **Red.** In `gemfile_pin_spec.rb` change `tag: "adjudicator-v0\.2\.0"` to `tag: "adjudicator-v0\.3\.0"`. Run `bundle exec rspec spec/config/gemfile_pin_spec.rb`: the first example fails (the Gemfile still says 0.2.0).
2. **Green.** In `Gemfile` line 37 change the tag to `adjudicator-v0.3.0`. Run the same spec: green.
3. **Lock.** `bundle install` (not frozen; the tag is fetched over https, which is approved). `Gemfile.lock` changes its `revision:`, `tag:` and `trucebearer-adjudicator (0.3.0)` lines and nothing else. Check with `git diff --stat Gemfile.lock` and `git diff Gemfile.lock`; if any other gem moved, undo and report. Proof: `BUNDLE_FROZEN=true bundle install` succeeds and `bundle exec ruby -e 'require "trucebearer/adjudicator"; puts Trucebearer::Adjudicator::VERSION'` prints `0.3.0` (run in `web/`, only as a shell check, not in a spec).
4. **Whole suite**, to see what 0.3.0 breaks. Expected red: exactly `spec/models/rules_engine_adjudicate_spec.rb:43` ("raises InvalidInput for a position outside the movement phase"). Anything else red is a surprise: stop, find the cause (`sdd-superpowers:systematic-debugging`), and amend the spec before going on.

Commit: "Pin adjudicator-v0.3.0".

## Phase 2: The engine door (Story 2)

**Satisfies:** AC-2.1, AC-2.2, AC-2.3, AC-2.4, AC-2.5. **Files:** `spec/support/rules_helpers.rb`, `spec/models/rules_engine_adjudicate_spec.rb`, `spec/models/rules_engine_spec.rb`, `spec/models/stored_gem_objects_spec.rb`, `app/models/rules_engine.rb`.

**Helper.** `rules_position` gets a `dislodged:` list of `[power, type, province, attacker_from]`:

```ruby
def rules_position(units:, ownership: {}, season: "spring", year: 1901, phase: "movement", standoffs: [], dislodged: [])
  RulesEngine.load_position(
    "format" => 1, "map" => "classic", "season" => season, "year" => year, "phase" => phase,
    "units" => units.map { |power, type, province, coast| unit_hash(power, type, province, coast) },
    "ownership" => ownership.transform_keys(&:to_s).transform_values(&:to_s),
    "dislodged_units" => dislodged.map do |power, type, province, from|
      { "unit" => unit_hash(power, type, province), "attacker_from" => from.to_s, "by_convoy" => false }
    end,
    "standoffs" => standoffs.map(&:to_s)
  )
end
```

**AC-2.1 (replaces the example at line 43).** In `rules_engine_adjudicate_spec.rb`:

```ruby
it "raises InvalidInput for an argument of the wrong class, or two orders for one province, and nothing for a position's phase (AC-2.1)" do
  expect { RulesEngine.adjudicate(nil, []) }.to raise_error(RulesEngine::InvalidInput)
  expect { RulesEngine.adjudicate(start, nil) }.to raise_error(RulesEngine::InvalidInput)
  twice = [ rules_order(:hold, :england, :lon), move(:england, :lon, :nth) ]
  expect { RulesEngine.adjudicate(start, twice) }.to raise_error(RulesEngine::InvalidInput)
end

it "resolves a retreat position and an adjustment position, with no orders, instead of raising (AC-2.1)" do
  retreat = rules_position(units: [ %i[turkey army ser] ], phase: "retreat", dislodged: [ %i[austria army ser bul] ])
  result = RulesEngine.adjudicate(retreat, [])
  expect(result.position.phase).to eq(:retreat)
  expect(result.outcomes.map { |o| [ o.result, o.submitted ] }).to eq([ [ :disbanded, false ] ])

  adjustment = rules_position(units: [ %i[france army par], %i[france army mar] ], season: "fall", phase: "adjustment")
  adjudicated = RulesEngine.adjudicate(adjustment, [])
  expect(adjudicated.position.phase).to eq(:adjustment)
  expect(adjudicated.outcomes.map(&:result)).to eq(%i[disbanded disbanded])
end
```

Run `bundle exec rspec spec/models/rules_engine_adjudicate_spec.rb`: red at the start only because the old example (line 43) still stands; delete it as part of this step and the two examples above are green with no app change (the gem does the work). That is the point of AC-2.1: it states the new promise in the spec that Early Warning has shown red.

**AC-2.4** (same file), three results as hash forms, from real engine output, and one that breaks a 0.3.0 rule:

```ruby
it "loads a paradox result, a retreat result and an adjustment result, and refuses an ignored outcome in a movement result (AC-2.4)" do
  retreat = RulesEngine.adjudicate(rules_position(units: [ %i[turkey army ser] ], phase: "retreat", dislodged: [ %i[austria army ser bul] ]), [])
  england = rules_position(units: [ %i[england fleet nth] ], ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
  build = ->(at) { rules_order(:build, :england, at, unit_type: "army", coast: nil) }
  adjustment = RulesEngine.adjudicate(england, [ build.(:lon), build.(:lon) ])
  [ retreat, adjustment ].each { |adjudication| expect(RulesEngine.load_adjudication(adjudication.to_h)).to eq(adjudication) }

  bad = result.to_h
  bad["outcomes"].first["result"] = "ignored"
  expect { RulesEngine.load_adjudication(bad) }.to raise_error(RulesEngine::InvalidInput)
end
```

The paradox result's load is covered by `real_results_spec.rb` (Phase 4), which stores a real 6.F.14 result and reloads it.

**AC-2.3** (`stored_gem_objects_spec.rb`), the column round trip of results only 0.3.0 accepts:

```ruby
it "stores and reloads an adjustment result with an ignored build and an implied disband, as the hash form of format 1 (spec 045 AC-2.3)" do
  england = rules_position(units: [ %i[england fleet nth] ], ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
  france = rules_position(units: [ %i[france army par], %i[france army mar] ], season: "fall", phase: "adjustment")
  build = rules_order(:build, :england, :lon, unit_type: "army", coast: nil)
  [ RulesEngine.adjudicate(england, [ build, build ]), RulesEngine.adjudicate(france, [ rules_order(:disband, :france, :par) ]) ].each do |adj|
    record = model.create!(result: adj)
    expect(model.find(record.id).result).to eq(adj)
    expect(JSON.parse(raw(record, "result"))).to eq(adj.to_h)
    expect(raw(record, "result")).to include('"format":1')
  end
end
```

**AC-2.2 red then green.** In `rules_engine_spec.rb` add the three hashes to the loader examples' `order_hashes` (retreat, disband, build, each with `"format" => 1`), and one new example:

```ruby
it "returns an order of each of the nine classes as it is, and nothing else (spec 045 AC-2.2)" do
  expect(order_hashes.map { |h| h["type"] }.uniq.size).to eq(9)
  order_hashes.each do |h|
    order = RulesEngine.load_order(h)
    expect(RulesEngine.load_order(order)).to equal(order)
  end
end
```

and in `stored_gem_objects_spec.rb` extend its `order_hashes` the same way and rename "each of the six order types" to "each of the nine order types" (AC-4.2 of spec 019, amended in Phase 5).

Run both files: the new "as it is" example is **red** for the retreat, disband and build objects (`ORDER_CLASSES` has six, so `load_order` raises `InvalidInput` for an object of another class). Green after the one change in `app/models/rules_engine.rb`:

```ruby
ORDER_CLASSES = [ TA::Order::Hold, TA::Order::Move, TA::Order::MoveViaConvoy, TA::Order::SupportHold, TA::Order::SupportMove,
                  TA::Order::Convoy, TA::Order::Retreat, TA::Order::Disband, TA::Order::Build ].freeze
```

**AC-2.5.** The unchanged specs `phase_reveal_real_engine_spec.rb`, `phase_reveal_spec.rb` and `rules_engine_next_phase_spec.rb` are run and pass, untouched. `next_movement_position` is not edited in this phase (Phase 5 edits only its comment).

Run: the five files above, green. Commits: "Expect a result for a retreat and an adjustment position" (specs and helper), "Accept retreat, disband and build orders in the engine door" (spec + `ORDER_CLASSES`).

## Phase 3: Words and sentences (Story 4)

**Satisfies:** AC-4.1, AC-4.2, AC-4.3, AC-4.4. **Files:** `spec/helpers/outcome_helper_spec.rb`, `app/helpers/outcome_helper.rb`, `spec/views/glyph_partials_spec.rb`, `spec/requests/styleguide_spec.rb`, `spec/models/seat_orders_spec.rb`, `app/models/seat.rb`, `spec/support/results_fixtures.rb`, `spec/requests/results_spec.rb`.

**Prerequisite edit that stays green.** `styleguide_spec.rb` line 162: the every-tag check becomes a subset check, so adding words does not break it:

```ruby
tags = section.css(".outcome-tag").map(&:text).uniq
expect(tags).to include("Succeeded", "Bounced", "Support cut", "Dislodged", "Not a legal order")
expect(OutcomeHelper::OUTCOME_WORDS.values).to include(*tags)
```

**AC-4.2 first (red).** `results_fixtures.rb` gets one helper beside `revealed_phase_with`:

```ruby
# Stores a result the real engine made, for a phase of any kind (spec 045 AC-4.2): the open phase is revealed with it and the next opens.
def revealed_phase_with_result(game, adjudication)
  phase = game.current_phase
  phase.update_columns(adjudication: adjudication, revealed_at: Time.current)
  game.phases.create!(number: phase.number + 1, position: phase.position)
  phase.reload
end
```

In `results_spec.rb`, inside the describe that holds `each_view`:

```ruby
it "draws a retreat-phase result and an adjustment-phase result, each row with the word of its result (spec 045 AC-4.2)" do
  retreat = rules_position(units: [ %i[turkey army ser], %i[italy army gre], %i[russia army vie], %i[germany army tyr] ], phase: "retreat",
                           dislodged: [ %i[austria army ser bul], %i[austria army gre bul], %i[austria army vie gal], %i[italy army tyr mun] ])
  to = ->(at, province) { rules_order(:retreat, :austria, at, destination: { "province" => province.to_s, "coast" => nil }) }
  revealed_phase_with_result(game, RulesEngine.adjudicate(retreat, [ to.(:ser, :alb), to.(:gre, :alb), to.(:vie, :boh) ]))
  each_view do |name, session|
    expect(session.response.status).to eq(200), name
    tags = page(session).css(".result-row").to_h { |row| [ row["data-province"], row.css(".outcome-tag").map(&:text) ] }
    expect(tags).to eq("ser" => [ "Bounced" ], "gre" => [ "Bounced" ], "vie" => [ "Succeeded" ], "tyr" => [ "Disbanded" ]), name
  end
end

it "draws an adjustment-phase result with a succeeded build, an ignored build and a refused build (spec 045 AC-4.2)" do
  england = rules_position(units: [ %i[england fleet nth] ], ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
  build = ->(at) { rules_order(:build, :england, at, unit_type: "army", coast: nil) }
  revealed_phase_with_result(game, RulesEngine.adjudicate(england, [ build.(:lon), build.(:lvp), build.(:edi), build.(:wal) ]))
  each_view do |name, session|
    expect(session.response.status).to eq(200), name
    expect(page(session).css(".result-row").map { |row| row.css(".outcome-tag").map(&:text) }.flatten)
      .to eq([ "Succeeded", "Succeeded", "Not carried out", "Not a legal order" ]), name
  end
end
```

(The implied-disband word is covered at the page level by the retreat example's "tyr" row and the word table in AC-4.1; a second adjustment result with France is not needed.) Run `bundle exec rspec spec/requests/results_spec.rb -e "spec 045 AC-4.2"`: **red**, a `KeyError` from `OutcomeHelper#outcome_words` (status 500) for `disbanded` and `ignored`.

**AC-4.1 (red, then green).** `outcome_helper_spec.rb`: the key list becomes the eleven results plus `dislodged`, and the word table gains the two:

```ruby
it "maps exactly the eleven documented symbols and the dislodged flag" do
  expect(OutcomeHelper::OUTCOME_WORDS.keys).to match_array(
    %w[void held no_route bounced succeeded unmatched cut disrupted given disbanded ignored dislodged])
end
# in "words each one": add "disbanded" => "Disbanded", "ignored" => "Not carried out"
```

and `glyph_partials_spec.rb` line 20 becomes `%w[no_route held given unmatched disrupted void disbanded ignored]`. Red for both. Green after `outcome_helper.rb`:

```ruby
OUTCOME_WORDS = {
  "succeeded" => "Succeeded", "bounced" => "Bounced", "no_route" => "No route", "held" => "Held", "given" => "Given",
  "cut" => "Support cut", "unmatched" => "Not used", "disrupted" => "Convoy disrupted", "void" => "Not a legal order",
  "disbanded" => "Disbanded", "ignored" => "Not carried out", "dislodged" => "Dislodged"
}.freeze
```

`OUTCOME_GLYPHS` is untouched (four glyphs, spec 082 D7). The AC-4.2 examples are now green.

**AC-4.3 and AC-4.4 (red, then green).** `seat_orders_spec.rb`:

```ruby
it "has one for every reason the gem reports, each reading as a sentence, and each about the unit unless it names none (FR-5, spec 045 AC-4.3)" do
  with_unit = %i[no_such_unit foreign_unit own_province not_reachable coast_not_allowed coast_required coast_unreachable not_army
                 not_adjacent no_convoy_route same_province no_unit move_impossible not_fleet_at_sea bad_endpoints not_on_chain
                 attacker_province standoff]
  without_unit = %i[wrong_phase occupied no_builds_due not_home_center center_not_owned fleet_not_allowed no_disbands_due]
  expect(Seat::REASONS.keys).to match_array(with_unit + without_unit)
  expect(Seat::REASONS.size).to eq(25)

  (with_unit + without_unit).each do |reason|
    sentence = format(Seat::REASONS.fetch(reason), unit: "the army in LON", Unit: "The army in LON")
    expect(sentence).to match(/\A[A-Z].*\.\z/), "#{reason}: #{sentence}"
    expect(sentence).not_to include("%{"), reason.to_s
    expect(sentence).to include("army in LON") if with_unit.include?(reason)
  end
  expect(Seat::REASONS.fetch(:wrong_phase)).to eq("That kind of order can't be given in this phase.")
  expect(Seat::REASONS.fetch(:wrong_phase)).not_to match(/movement/i)
end

it "refuses a build order in a movement phase with the phase sentence and stores nothing (spec 045 AC-4.4)" do
  build = rules_order(:build, :england, :lon, unit_type: "army", coast: nil)

  expect(refusal_of({ "lon" => json_of(build) })).to eq(Seat::REASONS.fetch(:wrong_phase))
  expect(SavedOrder.count).to eq(0)
end
```

Red: the key list is 17 and the `wrong_phase` literal differs (AC-4.4 compares the refusal with `REASONS.fetch(:wrong_phase)`, so the literal in AC-4.3's example is what pins the new sentence). Green after `seat.rb`:

```ruby
REASONS = {
  wrong_phase: "That kind of order can't be given in this phase.", no_such_unit: "%{Unit} isn't on the board.",
  # … the 16 other sentences of 0.2.0, unchanged …
  not_on_chain: "%{Unit} isn't part of a convoy route for that move.",
  attacker_province: "%{Unit} can't retreat to the province its attacker came from.",
  occupied: "A unit already stands there.",
  standoff: "%{Unit} can't retreat to a province left empty by a standoff.",
  no_builds_due: "That power has no builds due.",
  not_home_center: "A build must be in one of the power's own home centers.",
  center_not_owned: "That power doesn't own that supply center now.",
  fleet_not_allowed: "A fleet can't be built there.",
  no_disbands_due: "That power has no disbands due."
}.freeze
```

(`seat.rb` is edited in place; the hash keeps its layout, with the new keys on new lines.)

Run the six files of this phase, then the **whole suite**: green. Commits: "Give the two new results words" , "Give the new rejection reasons sentences and say what wrong_phase means now", "Draw retreat and adjustment results without a crash" (the helper and the two examples are in the first commit that makes them green; the test-first order is kept inside the phase by running them red before the change).

## Phase 4: Real results, and the paradox sentence (Story 3)

**Satisfies:** AC-3.1, AC-3.2, AC-3.3, AC-3.4. **Files:** `spec/requests/real_results_spec.rb`, `spec/requests/results_spec.rb`, `spec/views/results_partials_spec.rb`, `app/views/results/_section.html.erb`.

**AC-3.1 (new, DATC 6.F.16).** In `real_results_spec.rb`, beside the 6.F.14 describe (units and orders from the gem's fixture `adjudicator/spec/datc/6.F.16.yml`, written here as data, citing the section number):

```ruby
describe "DATC 6.F.16: a convoy set aside by the paradox rule and not dislodged (spec 045 AC-3.1)" do
  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  before do
    to = ->(province) { { "province" => province, "coast" => nil } }
    reveal_position!(game, units: [ %i[england fleet lon], %i[england fleet wal], %i[france army bre], %i[france fleet eng],
                                    %i[germany fleet nth], %i[germany fleet bel] ],
                           orders: [ [ :support_move, :england, :lon, { from: "wal", to: "eng" } ],
                                     [ :move, :england, :wal, { destination: to.("eng") } ],
                                     [ :move, :france, :bre, { destination: to.("lon") } ],
                                     [ :convoy, :france, :eng, { from: "bre", to: "lon" } ],
                                     [ :support_move, :germany, :nth, { from: "bel", to: "eng" } ],
                                     [ :move, :germany, :bel, { destination: to.("eng") } ] ])
  end

  it "stores the convoy as disrupted and not dislodged, and shows the Convoy disrupted tag alone, with no dislodged banner" do
    convoy = game.history.first.adjudication.to_h["outcomes"].find { |o| o["order"]["type"] == "convoy" }
    expect([ convoy["result"], convoy["dislodged"] ]).to eq([ "disrupted", false ])
    expect(game.history.first.adjudication.position.dislodged_units).to be_empty

    [ "/games/#{id}/host", "/games/#{id}" ].each do |path|
      created.session.get path
      seat = page(created.session)
      expect(tags(seat, "france", "eng")).to eq([ "Convoy disrupted" ]), path
      expect(seat.css("[data-dislodged]")).to be_empty, path
      expect(seat.css("section[data-results] [data-paradox]").size).to eq(1), path
    end
  end
end
```

Run: should be **green at once** against the already-correct display code (`outcome_tags` reads only the flag). That is the finding of spec D2 for #134, so a first run that is red means the spec's claim was wrong: stop, find why, amend the spec. (If it is red because `reveal_position!` cannot take the Germany seat, `take_seat!` creates it; see the helper.)

**AC-3.2 (existing 6.F.14 example amended).** The example "completes the reveal…" gains, after the existing assertions:

```ruby
convoy = game.history.first.adjudication.to_h["outcomes"].find { |o| o["order"]["type"] == "convoy" }
expect([ convoy["result"], convoy["dislodged"] ]).to eq([ "disrupted", true ])
expect(game.history.first.adjudication.to_h["outcomes"].map { |o| o["result"] }).to match_array(%w[succeeded given no_route disrupted])
created.session.get "/games/#{id}/host"
host = page(created.session)
expect(host.css("[data-dislodged]").map(&:text)).to eq([ "Warning: France's fleet in ENG was dislodged. Settle it by hand." ])
expect(tags(host, "france", "eng")).to eq([ "Dislodged", "Convoy disrupted" ])
```

(Before 0.3.0 the outcomes of this case were unspecified, so the spec asserted none; the values are the gem's documented ones for 6.F.14, `interface.md` "Convoy paradoxes".) Green with no app change.

**AC-3.3 (red, then green).** The paradox sentence. In `results_partials_spec.rb`, the example at line 79 (`shows the paradox banner only when…`) keeps its structure and adds:

```ruby
PARADOX_SENTENCE = "Warning: The rules engine found a convoy paradox in this phase and settled it with the Szykman rule: each convoying fleet caught in it counts as holding. If your table settles paradoxes another way, settle this phase by hand.".freeze
# after odd is drawn:
banner = draw(odd).at_css("[data-paradox].banner--warning")
expect(banner.text.squish).to eq(PARADOX_SENTENCE)
expect(banner.text).not_to include("can't be trusted")
```

(a constant inside the spec file's `RSpec.describe`, written `let(:paradox_sentence) { … }` if rubocop objects to a constant in a block.) And in `results_spec.rb`, the example at line 145 (`shows one paradox banner…`) adds `expect(page(session).at_css("section[data-results] [data-paradox]").text).not_to include("can't be trusted"), name`. The words scan of AC-7.3 (`results_spec.rb:159`) is run on a paradox result too: add `paradox: true` to that example's `revealed_phase_with` call so the scan covers the new sentence.

Red: the old sentence differs. Green after `_section.html.erb`:

```erb
<%= render "shared/banner", kind: "warning", marker: "paradox",
      text: "The rules engine found a convoy paradox in this phase and settled it with the Szykman rule: each convoying fleet caught in it counts as holding. If your table settles paradoxes another way, settle this phase by hand." %>
```

**AC-3.4.** The whole suite: every results, secrecy and system spec passes; the only edited existing specs are the ones named above.

Run the whole suite, then commit: "Check a convoy set aside by the paradox rule against real output" (6.F.16 and 6.F.14), "Say what the engine did with a convoy paradox" (the sentence).

## Phase 5: Comments and amendments (Story 5)

**Satisfies:** AC-5.1 to AC-5.6. **Files:** the six spec files, `docs/design-system.md`, `spec/docs/spec_amendments_spec.rb`, `app/models/rules_engine.rb`, `app/models/phase_results.rb`.

**Red first.** Six examples in `spec_amendments_spec.rb`, using a second helper that finds the row by "spec 045" (the existing `amendment_row` is keyed to "spec 029" and is left alone):

```ruby
def row_of_045(path)
  spec = File.read(File.expand_path("../../docs/specs/#{path}/spec.md", __dir__))
  row = spec.lines.find { |line| line.start_with?("| ") && line.include?("spec 045") }
  expect(row).not_to be_nil
  version = row[/\A\| (\d+\.\d+\.\d+) \|/, 1]
  expect(version).not_to be_nil
  expect(Gem::Version.new(spec[/\*\*Version:\*\* (\d+\.\d+\.\d+)/, 1])).to be >= Gem::Version.new(version)
  [ spec, row, version ]
end

it "records spec 045's nine order classes in spec 019's changelog (spec 045 AC-5.1)" do
  _, row, version = row_of_045("019-adjudicator-boundary")
  expect(version).to eq("1.4.0")
  expect(row).to include("AC-2.5").and include("AC-4.2").and include("nine")
end
# … one each for 022 (1.11.0: AC-5.6, D3, next_movement_position, #46, TA.next_phase),
# 025 (1.4.0: D6, AC-7.4, AC-1.4, AC-8.1, eleven, Dislodged), 029 (1.0.2: Known limits, 0.2.0),
# 023 (1.2.1 or the next free version: six order shapes) and 082 (1.1.2: other six kinds)
it "says the design system has eight outcome kinds with a word alone (spec 045 AC-5.5)" do
  text = File.read(File.expand_path("../../docs/design-system.md", __dir__))
  expect(text).to include("the other eight kinds").and satisfy { |t| !t.include?("the other six kinds") }
end
```

All red (no row yet). Then the edits:

| File | Edit |
|---|---|
| `019 spec.md` | version 1.4.0; a row saying AC-2.5 and AC-4.2 ("the six order types", and `load_order`'s six classes) are nine from gem 0.3.0 by spec 045, and that nothing else of the boundary changes |
| `022 spec.md` | 1.11.0; a row: AC-5.6's "the gem may change this at 0.3.0" and D3's "until 1.0 uses what gem 0.3.0 works out" are settled by spec 045: 0.3.0 is in use, `next_movement_position` is unchanged, the move onto `TA.next_phase` is #46 |
| `025 spec.md` | 1.4.0; a row: D6's paradox paragraph and AC-7.4's sentence, D6's `disrupted` row ("so the unit also carries the Dislodged tag" only when `dislodged` is true), the nine-symbol lines (D6, AC-1.4, the error table), AC-8.1's "every tag" → eleven and a subset check |
| `029 spec.md` | 1.0.2 (patch); a row: its three Known limits describe 0.2.0 |
| `023 spec.md` | next patch or minor; a row: "the six order shapes are all there is" means the six of the movement phase; the gem has nine classes, the other three are #46 |
| `082 spec.md`, `docs/design-system.md` | a row; "the other six kinds" → "the other eight" (`no_route`, `held`, `given`, `unmatched`, `disrupted`, `void`, `disbanded`, `ignored`) |

(No new row in 019, 022 or 025 writes "spec 029".) Then the two comments: `rules_engine.rb`'s comment on `next_movement_position` ("It stays until 1.0 uses what gem 0.3.0 works out") becomes "It stays until #46 builds the phase sequence on the gem's next-phase step (spec 045 D1)"; `phase_results.rb`'s first-lines comment "So a result from gem 0.2.0 draws the same" becomes "So a result from any gem release draws the same".

Run `spec/docs`, `spec/models/rules_engine_*`, `spec/models/phase_results_spec.rb`: green. Commits: one per group of edits ("Record spec 045's changes in specs 019 to 082", "Say in two comments that #46 owns the phase sequence").

## Phase 6: Verification, then the pull request

**Satisfies:** every "Done when" item.

| Proof | Command (in `web/` unless noted) |
|---|---|
| Pin | `grep adjudicator Gemfile Gemfile.lock`; `BUNDLE_FROZEN=true bundle install` |
| Full suite (secrecy sweeps and the boundary spec included) | `bundle exec rspec` → expect 1368 + the examples added, 0 failures; the counts go in the report |
| Style | `bin/rubocop` (or `bundle exec rubocop`) → no offenses |
| Security | `bin/brakeman -q` (or `bundle exec brakeman -q`) → no warnings |
| Boundary | `bundle exec rspec spec/models/rules_engine_boundary_spec.rb` |
| Early Warning | after the first push: `gh workflow run early-warning.yml --ref web/45-gem-0.3.0`, then `gh run watch`; the run is linked in the PR. It runs the app's specs against the gem's code in the checkout |
| Sweep for forbidden words | the suite's `spec/styles/words_spec.rb` and the AC-7.3 scan (in the full suite) |

Then, in this order: implementation review by a read-only Opus subagent (findings and how they were handled go in the PR body); `sdd-superpowers:session-wrap`; push over https (`git push https://github.com/plainprogrammer/trucebearer.git web/45-gem-0.3.0`); a draft PR following `.github/pull_request_template.md` ("Closes #134", not #135 or #144; the item-by-item table of spec D2 as a short list; the deviations; ends with the generated-by line); dispatch Early Warning and wait for CI; `gh pr ready`, `gh pr edit --add-assignee @me`. Then two comments, one on #135 and one on #144, each listing what remains and naming #46, as D2 says.

## Self-review

- **Spec coverage.** Story 1 → Phase 1; Story 2 → Phase 2; Story 3 → Phase 4; Story 4 → Phase 3; Story 5 → Phase 5. FR-1 → Phase 2 (and the boundary spec in Phase 6); FR-2 → Phases 3 and 4; FR-3 → Phase 3. D2's table is executed by the specs above and by the two Issue comments of Phase 6. D7 is Phase 6. No gaps.
- **Placeholders.** One deliberate elision in Phase 3's `seat.rb` snippet ("the 16 other sentences … unchanged"), because the file is edited in place and those lines do not change; the implementer reads them from the file. No "TBD".
- **Consistency.** `revealed_phase_with_result`, `row_of_045`, `PARADOX_SENTENCE` and the nine new sentences are each defined in one phase and used under the same name. The seven unit-less reasons in AC-4.3 match spec D5. The paradox sentence in Phase 4 equals the one in spec D4 (with the banner's "Warning: " lead word).
- **Risks.** (1) The 6.F.16 spec is expected to be green at once; if it is red, the spec's #134 finding is wrong and the spec is amended before code. (2) `bundle install` may move other gems; checked in Phase 1 step 3. (3) The amendment helper collision with "spec 029" is avoided by wording. (4) No file outside `web/` changes.
