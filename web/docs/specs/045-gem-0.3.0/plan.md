# Plan 045: Upgrade to adjudicator-v0.3.0

**Spec:** `spec.md` (1.0.0, approved at Gate A)
**Branch:** `web/45-gem-0.3.0`
**Status:** Draft v1.1, after the Opus plan review (round 1: 3 blocking, 11 non-blocking, all taken), for Gate B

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
- One commit per step, plain imperative message, ending with the `Co-Authored-By:` trailer for the model that runs this session.
- `bundle exec rspec` is never run twice at once. A phase ends with its own files green; the whole suite is run at the end of Phases 1, 3, 4 and 6.
- No spec writes the bare token `TA`, a gem constant or a gem class name (the boundary spec scans `spec/`). Gem data comes from `RulesHelpers` and hash forms.
- A new changelog row in specs 019, 022, 023 and 025 must **not** contain the text "spec 029", "spec 027", "spec 028" or "spec 121": `spec_amendments_spec.rb` finds the rows of those specs in those files by text (`amendment_row` takes "the first row that mentions it"), and new rows sit above the old ones. Each new row says "spec 045" and none of the four.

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
- D3 says a build order sent in a movement phase would get "couldn't be read" with six classes. It would not: `Seat#read_order` loads a hash through `from_h`, which accepts all nine, and the order is refused by the check as `wrong_phase` already. D3 is corrected to say so, and AC-4.4's red is the sentence only (see Phase 3).
- AC-4.2 and D8: the results come from `RulesEngine.adjudicate` on real retreat and adjustment positions, stored by a new helper `revealed_phase_with_result` in `spec/support/results_fixtures.rb`; `revealed_phase_with` is unchanged. The "builder takes the phase" wording goes.

Commit: "Patch spec 045 after reading the code it changes".

## Phase 1: The pin (Story 1)

**Satisfies:** AC-1.1, AC-1.2. **Files:** `spec/config/gemfile_pin_spec.rb`, `Gemfile`, `Gemfile.lock`.

0. **The first test written (spec AC-2.1).** Before the pin moves, add the two AC-2.1 examples of Phase 2 to `rules_engine_adjudicate_spec.rb` (the retreat and adjustment example, and the wrong-class one) with the `dislodged:` helper, and run that file under 0.2.0: the retreat-and-adjustment example is **red** because `RulesEngine.adjudicate` raises `InvalidInput` for a position outside the movement phase. Do not commit it yet: it is committed with the pin in step 5, so no commit is red. (The old example at line 43 stays until step 5.)
1. **Red.** In `gemfile_pin_spec.rb` change `tag: "adjudicator-v0\.2\.0"` to `tag: "adjudicator-v0\.3\.0"`. Run `bundle exec rspec spec/config/gemfile_pin_spec.rb`: the first example fails (the Gemfile still says 0.2.0).
2. **Green.** In `Gemfile` line 37 change the tag to `adjudicator-v0.3.0`. Run the same spec: green.
3. **Lock.** `bundle install` (not frozen; the tag is fetched over https, which is approved). `Gemfile.lock` changes its `revision:`, `tag:` and `trucebearer-adjudicator (0.3.0)` lines and nothing else. Check with `git diff --stat Gemfile.lock` and `git diff Gemfile.lock`; if any other gem moved, undo and report. Proof: `BUNDLE_FROZEN=true bundle install` succeeds and `bundle exec ruby -e 'require "trucebearer/adjudicator"; puts Trucebearer::Adjudicator::VERSION'` prints `0.3.0` (run in `web/`, only as a shell check, not in a spec). The AC-2.1 examples are now green.
4. **Whole suite**, to see what 0.3.0 breaks. Expected red: exactly `spec/models/rules_engine_adjudicate_spec.rb:43` ("raises InvalidInput for a position outside the movement phase"). Anything else red is a surprise: stop, find the cause (`sdd-superpowers:systematic-debugging`), and amend the spec before going on.
5. **Delete and commit.** Delete the old example at line 43 (the one red of step 4), then run the files of steps 0 and 1 and the whole suite once more: 0 failures. Commit: "Pin adjudicator-v0.3.0 and expect a result for a retreat and an adjustment position" (the Gemfile, the lock, the pin spec, the helper and the AC-2.1 examples).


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

**AC-2.1 (written first, in Phase 1 step 0; it replaces the example at line 43).** In `rules_engine_adjudicate_spec.rb`:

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

Under 0.2.0 the second example is **red** for the right reason (it raises); the pin turns it green with no app change, since the gem does the work. The old example at line 43 is deleted in Phase 1 step 5.

**AC-2.4** (same file), three results from real engine output, one of them a convoy paradox, and one hash that breaks a 0.3.0 rule:

```ruby
it "loads a paradox result, a retreat result and an adjustment result, and refuses an ignored outcome in a movement result (AC-2.4)" do
  to = ->(at, province) { rules_order(:retreat, :austria, at, destination: { "province" => province.to_s, "coast" => nil }) }
  retreat_position = rules_position(units: [ %i[turkey army ser], %i[italy army gre], %i[russia army vie], %i[germany army tyr] ], phase: "retreat",
                                    dislodged: [ %i[austria army ser bul], %i[austria army gre bul], %i[austria army vie gal], %i[italy army tyr mun] ])
  retreat = RulesEngine.adjudicate(retreat_position, [ to.(:ser, :alb), to.(:gre, :alb), to.(:vie, :boh) ]) # two bounce, one succeeds, one is disbanded
  england = rules_position(units: [ %i[england fleet nth] ], ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
  build = ->(at) { rules_order(:build, :england, at, unit_type: "army", coast: nil) }
  adjustment = RulesEngine.adjudicate(england, [ build.(:lon), build.(:lon) ])
  paradox_position = rules_position(units: [ %i[england fleet lon], %i[england fleet wal], %i[france army bre], %i[france fleet eng] ]) # DATC 6.F.14
  paradox = RulesEngine.adjudicate(paradox_position, [ rules_order(:support_move, :england, :lon, from: "wal", to: "eng"), move(:england, :wal, :eng),
                                                       move(:france, :bre, :lon), rules_order(:convoy, :france, :eng, from: "bre", to: "lon") ])
  expect(paradox.paradox).to be(true)
  [ retreat, adjustment, paradox ].each { |adjudication| expect(RulesEngine.load_adjudication(adjudication.to_h)).to eq(adjudication) }

  # A rule only 0.3.0 has: :ignored belongs to an adjustment result (a movement result may not hold it, whatever the order).
  stray = result.to_h
  stray["outcomes"].insert(1, { "order" => { "format" => 1, "type" => "disband", "power" => "england", "at" => "edi" }, "result" => "ignored",
                                "submitted" => true, "dislodged" => false })
  expect { RulesEngine.load_adjudication(stray) }.to raise_error(RulesEngine::InvalidInput, /adjustment phase/)
end
```

**AC-2.3** (`stored_gem_objects_spec.rb`), the column round trip of one result that only 0.3.0 accepts, holding a later `ignored` order and implied disbands:

```ruby
it "stores and reloads an adjustment result with an ignored build and implied disbands, as the hash form of format 1 (spec 045 AC-2.3)" do
  position = rules_position(units: [ %i[england fleet nth], %i[france army par], %i[france army mar] ],
                            ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
  build = rules_order(:build, :england, :lon, unit_type: "army", coast: nil)
  adj = RulesEngine.adjudicate(position, [ build, build ]) # [succeeded, ignored], then France's two implied disbands

  expect(adj.outcomes.map(&:result)).to eq(%i[succeeded ignored disbanded disbanded])
  record = model.create!(result: adj)
  expect(model.find(record.id).result).to eq(adj)
  expect(JSON.parse(raw(record, "result"))).to eq(adj.to_h)
  expect(raw(record, "result")).to include('"format":1')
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

and in `stored_gem_objects_spec.rb` extend its `order_hashes` the same way and rename "each of the six order types" to "each of the nine order types" (AC-4.2 of spec 019, amended in Phase 5). The nine hashes are the loader's existing six plus `{"type"=>"retreat","power"=>"austria","at"=>"ser","destination"=>{"province"=>"alb","coast"=>nil}}`, `{"type"=>"disband","power"=>"england","at"=>"lon"}` and `{"type"=>"build","power"=>"england","at"=>"lon","unit_type"=>"army","coast"=>nil}`, each with `"format"=>1`.

Run both files: the new "as it is" example is **red** for the retreat, disband and build objects (`ORDER_CLASSES` has six, so `load_order` raises `InvalidInput` for an object of another class). Green after the one change in `app/models/rules_engine.rb`:

```ruby
ORDER_CLASSES = [ TA::Order::Hold, TA::Order::Move, TA::Order::MoveViaConvoy, TA::Order::SupportHold, TA::Order::SupportMove,
                  TA::Order::Convoy, TA::Order::Retreat, TA::Order::Disband, TA::Order::Build ].freeze
```

**AC-2.5.** The unchanged specs `phase_reveal_real_engine_spec.rb`, `phase_reveal_spec.rb` and `rules_engine_next_phase_spec.rb` are run and pass, untouched. `next_movement_position` is not edited in this phase (Phase 5 edits only its comment).

Run: the files of this phase, green. Commits: "Check the 0.3.0 results through the loader and the column" (AC-2.3, AC-2.4), "Accept retreat, disband and build orders in the engine door" (the AC-2.2 specs and `ORDER_CLASSES`). The AC-2.1 examples were committed in Phase 1 step 5.

## Phase 3: Words and sentences (Story 4)

**Satisfies:** AC-4.1, AC-4.2, AC-4.3, AC-4.4. **Files:** `spec/helpers/outcome_helper_spec.rb`, `app/helpers/outcome_helper.rb`, `spec/views/glyph_partials_spec.rb`, `spec/requests/styleguide_spec.rb`, `spec/models/seat_orders_spec.rb`, `app/models/seat.rb`, `spec/support/results_fixtures.rb`, `spec/requests/results_spec.rb`.

**Prerequisite edit that stays green.** `styleguide_spec.rb` line 162: the every-tag check becomes a subset check, so adding words does not break it:

```ruby
tags = section.css(".outcome-tag").map(&:text).uniq
expect(tags).to include("Succeeded", "Bounced", "Support cut", "Dislodged", "Not a legal order")
expect(OutcomeHelper::OUTCOME_WORDS.values).to include(*tags)
```

**AC-4.2 first (red).** `results_fixtures.rb` gets one helper beside `revealed_phase_with` (which is unchanged):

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
it "draws a retreat-phase result, each row with the word of its result (spec 045 AC-4.2)" do
  retreat = rules_position(units: [ %i[turkey army ser], %i[italy army gre], %i[russia army vie], %i[germany army tyr], %i[germany army bur] ],
                           phase: "retreat",
                           dislodged: [ %i[austria army ser bul], %i[austria army gre bul], %i[austria army vie gal], %i[italy army tyr mun], %i[france army bur mun] ])
  to = ->(at, province) { rules_order(:retreat, :austria, at, destination: { "province" => province.to_s, "coast" => nil }) }
  orders = [ to.(:ser, :alb), to.(:gre, :alb), to.(:vie, :boh), rules_order(:disband, :france, :bur) ]
  revealed_phase_with_result(game, RulesEngine.adjudicate(retreat, orders))
  each_view do |name, session|
    expect(session.response.status).to eq(200), name
    tags = page(session).css(".result-row").to_h { |row| [ row["data-province"], row.css(".outcome-tag").map(&:text) ] }
    expect(tags).to eq("ser" => [ "Bounced" ], "gre" => [ "Bounced" ], "vie" => [ "Succeeded" ], "bur" => [ "Disbanded" ], "tyr" => [ "Disbanded" ]), name
  end
end

it "draws an adjustment-phase result with succeeded, ignored and refused builds and two disbands (spec 045 AC-4.2)" do
  adjustment = rules_position(units: [ %i[england fleet nth], %i[france army par], %i[france army mar] ],
                              ownership: { lon: :england, lvp: :england, edi: :england }, season: "fall", phase: "adjustment")
  build = ->(at) { rules_order(:build, :england, at, unit_type: "army", coast: nil) }
  orders = [ build.(:lon), build.(:lvp), build.(:edi), build.(:wal), rules_order(:disband, :france, :par) ]
  revealed_phase_with_result(game, RulesEngine.adjudicate(adjustment, orders))
  each_view do |name, session|
    expect(session.response.status).to eq(200), name
    words = page(session).css(".result-row").map { |row| row.css(".outcome-tag").map(&:text) }.flatten
    expect(words).to eq([ "Succeeded", "Succeeded", "Not carried out", "Not a legal order", "Disbanded", "Disbanded" ]), name
  end
end
```

(Verified against the gem while planning: the retreat orders give `[bounced, bounced, succeeded, disbanded (submitted BUR), disbanded (implied TYR)]`, and the adjustment orders give `[succeeded, succeeded, ignored, void, disbanded (submitted PAR), disbanded (implied MAR)]`. A page groups rows by power in the gem's power order, and a group's rows keep the engine's order, so the adjustment words are England's four and then France's two. If a page draws a group first that this expects second, the expected list is corrected to the page's order after checking the stored result, never the page changed to suit the example.) Run `bundle exec rspec spec/requests/results_spec.rb -e "spec 045 AC-4.2"`: **red**, an `ActionView::Template::Error` wrapping a `KeyError` from `OutcomeHelper#outcome_words` for `disbanded` and `ignored` (test mode re-raises rescuable errors, so the example sees an exception and not a 500 page).

**AC-4.1 (red, then green).** `outcome_helper_spec.rb`: the example "maps exactly the nine documented symbols and the dislodged flag" is **replaced** (a second example with the old key list would fail), and the word table gains the two:

```ruby
it "maps exactly the eleven documented symbols and the dislodged flag" do
  expect(OutcomeHelper::OUTCOME_WORDS.keys).to match_array(
    %w[void held no_route bounced succeeded unmatched cut disrupted given disbanded ignored dislodged])
end
# in "words each one": add "disbanded" => "Disbanded", "ignored" => "Not carried out"
```

and `glyph_partials_spec.rb` line 20 (the list of kinds shown as a word alone) becomes `%w[no_route held given unmatched disrupted void disbanded ignored]`. Red for both. Green after `outcome_helper.rb`:

```ruby
OUTCOME_WORDS = {
  "succeeded" => "Succeeded", "bounced" => "Bounced", "no_route" => "No route", "held" => "Held", "given" => "Given",
  "cut" => "Support cut", "unmatched" => "Not used", "disrupted" => "Convoy disrupted", "void" => "Not a legal order",
  "disbanded" => "Disbanded", "ignored" => "Not carried out", "dislodged" => "Dislodged"
}.freeze
```

`OUTCOME_GLYPHS` is untouched (four glyphs, spec 082 D7). The AC-4.2 examples are now green.

**AC-4.3 and AC-4.4 (red, then green).** `seat_orders_spec.rb`: the example "has one for every reason the gem reports…" (lines 78 to 90) is **replaced** by the one below:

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
    expect(Seat::REASONS.fetch(reason)).not_to include("%{") if without_unit.include?(reason) # names no unit: nothing to fill in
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

Red: the key list is 17 and the `wrong_phase` literal differs. AC-4.4 compares the refusal with `REASONS.fetch(:wrong_phase)`, so it is **green already after the pin** (the build order is loaded from its hash and refused by the check as `wrong_phase`, with or without the new class list); the literal in AC-4.3's example is what pins the new sentence, and AC-4.4 keeps the refusal honest. Green after `seat.rb`:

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

Run the files of this phase (`outcome_helper_spec`, `glyph_partials_spec`, `styleguide_spec`, `seat_orders_spec` and `results_spec`), then the **whole suite**: green. Commits, each after its red run: "Give the two new results words" (`outcome_helper.rb`, its spec, the glyph list, the styleguide subset check, the fixture helper and the AC-4.2 examples, which are green only with the words), and "Give the new rejection reasons sentences and say what wrong_phase means now" (`seat.rb` and `seat_orders_spec.rb`).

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

**AC-3.3 (red, then green).** The paradox sentence. In `results_partials_spec.rb`, the example at line 79 (`shows the paradox banner only when…`) keeps its structure and adds, after `odd` is drawn:

```ruby
paradox_sentence = "Warning: The rules engine found a convoy paradox in this phase and settled it with the Szykman rule: each convoying fleet caught in it counts as holding. If your table settles paradoxes another way, settle this phase by hand."
banner = draw(odd).at_css("[data-paradox].banner--warning")
expect(banner.text.squish).to eq(paradox_sentence)
expect(banner.text).not_to include("can't be trusted")
```

(a local, not a constant). In `results_spec.rb`, the example at line 145 (`shows one paradox banner…`) adds, inside its `each_view`, `expect(page(session).at_css("section[data-results] [data-paradox]").text).not_to include("can't be trusted"), name` and the same words scan as the AC-7.3 example (`expect(page(session).css("section[data-results]").text).not_to match(/official|licensed|authorized|confirmed|verified|\bfinal\b|real results/i), name`), so the new sentence is scanned; the AC-7.3 example itself is not touched.

Red: the old sentence differs. Green after `_section.html.erb`:

```erb
<%= render "shared/banner", kind: "warning", marker: "paradox",
      text: "The rules engine found a convoy paradox in this phase and settled it with the Szykman rule: each convoying fleet caught in it counts as holding. If your table settles paradoxes another way, settle this phase by hand." %>
```

**AC-3.4.** The whole suite: every results, secrecy and system spec passes; the existing specs edited in this feature are the ones named in the phases above and nothing else.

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
# … one each for 022 (1.11.0: asserts AC-5.6, D3, next_movement_position, #46 and "next_phase"; the boundary spec scans spec files for the gem's short constant, so none may contain it, even in a comment),
# 025 (1.4.0: D6, AC-7.4, AC-1.4, AC-8.1, eleven, Dislodged), 029 (1.0.2: Known limits, 0.2.0),
# 023 (1.3.0: six order shapes; a minor, because an existing example requires a 1.x.0 version line) and 082 (1.1.2: other eight kinds)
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
| `023 spec.md` | 1.3.0; a row: "the six order shapes are all there is" means the six of the movement phase; the gem has nine classes, the other three are #46 |
| `082 spec.md`, `docs/design-system.md` | a row; "the other six kinds" → "the other eight kinds" (`no_route`, `held`, `given`, `unmatched`, `disrupted`, `void`, `disbanded`, `ignored`) |

(No new row in 019, 022 or 025 writes "spec 029".) Then the two comments: `rules_engine.rb`'s comment on `next_movement_position` ("It stays until 1.0 uses what gem 0.3.0 works out") becomes "It stays until #46 builds the phase sequence on the gem's next-phase step (spec 045 D1)"; `phase_results.rb`'s first-lines comment "So a result from gem 0.2.0 draws the same" becomes "So a result from any gem release draws the same".

Run `spec/docs`, `spec/models/rules_engine_*`, `spec/models/phase_results_spec.rb`: green. Commits: one per group of edits ("Record spec 045's changes in specs 019 to 082", "Say in two comments that #46 owns the phase sequence").

## Phase 6: Verification, then the pull request

**Satisfies:** every "Done when" item.

| Proof | Command (in `web/` unless noted) |
|---|---|
| Pin | `grep adjudicator Gemfile Gemfile.lock`; `BUNDLE_FROZEN=true bundle install` |
| Full suite (secrecy sweeps and the boundary spec included) | `bundle exec rspec` → expect 1368 + the examples added, 0 failures; the counts go in the report |
| Style | `bin/rubocop` → no offenses (rubocop, brakeman and the audit are local proof: the Web CI workflow runs rspec only) |
| Security | `bundle exec brakeman -q --no-pager --exit-on-warn` (`bin/brakeman` adds `--ensure-latest`, which needs the network) → no warnings; and `bin/bundler-audit`, because the lockfile changes |
| Boundary | `bundle exec rspec spec/models/rules_engine_boundary_spec.rb` |
| Early Warning | after the first push: `gh workflow run early-warning.yml --ref web/45-gem-0.3.0`, then `gh run watch`; the run is linked in the PR. It runs the app's specs against the gem's code in the checkout |
| Sweep for forbidden words | the suite's `spec/styles/words_spec.rb` and the AC-7.3 scan (in the full suite) |

Then, in this order: implementation review by a read-only Opus subagent (findings and how they were handled go in the PR body); `sdd-superpowers:session-wrap`; push over https (`git push https://github.com/plainprogrammer/trucebearer.git web/45-gem-0.3.0`); a draft PR following `.github/pull_request_template.md` ("Closes #134", not #135 or #144; the item-by-item table of spec D2 as a short list; the deviations; ends with the generated-by line); dispatch Early Warning and wait for CI; `gh pr ready`, `gh pr edit --add-assignee @me`. Then two comments, one on #135 and one on #144, each listing what remains and naming #46, as D2 says.

## Self-review

- **Spec coverage.** Story 1 → Phase 1; Story 2 → Phase 2; Story 3 → Phase 4; Story 4 → Phase 3; Story 5 → Phase 5. FR-1 → Phase 2 (and the boundary spec in Phase 6); FR-2 → Phases 3 and 4; FR-3 → Phase 3. D2's table is executed by the specs above and by the two Issue comments of Phase 6. D7 is Phase 6. No gaps.
- **Placeholders.** One deliberate elision in Phase 3's `seat.rb` snippet ("the 16 other sentences … unchanged"), because the file is edited in place and those lines do not change; the implementer reads them from the file. No "TBD".
- **Consistency.** `revealed_phase_with_result`, `row_of_045` and the nine new sentences are each defined in one phase and used under the same name. The seven unit-less reasons in AC-4.3 match spec D5. The paradox sentence in Phase 4 equals the one in spec D4 (with the banner's "Warning: " lead word).
- **Risks.** (1) The 6.F.16 spec is expected to be green at once; if it is red, the spec's #134 finding is wrong and the spec is amended before code. (2) `bundle install` may move other gems; checked in Phase 1 step 3. (3) The amendment helper collision with "spec 029" is avoided by wording. (4) No file outside `web/` changes.
