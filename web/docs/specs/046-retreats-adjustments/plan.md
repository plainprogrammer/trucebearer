# Plan 046: Play retreat and adjustment phases

**Spec:** `web/docs/specs/046-retreats-adjustments/spec.md` (version 1.0.1, approved)
**Branch:** `web/46-retreats-adjustments`
**Version:** 0.3.0 (after round 2 of the Opus plan review, approved; before Gate B)

## Goal

Retreat and adjustment phases are played in the app from order entry to the next phase, the sequence comes from the gem's next-phase step, a solo victory stops the game, and `.adjust-count` is in `/styleguide`. All work is in `web/`. No route, table, column, dependency or color token is added.

## Gates

- **Simplicity.** Two new classes: `Duties` (what a seat has to do, from a position alone) and `BuildChoices` (the picker step for a build). Everything else extends an existing file.
- **Anti-abstraction.** No parallel model: `Duties` reads `RulesEngine` and keeps no state; the stored order, adjudication and position stay the gem's hash forms.
- **Integration-first.** The only contract is `RulesEngine` (Phase 1 writes its specs first). There is no HTTP contract change: the order screen, picker and orders endpoint keep their routes.
- **Boundary.** Only `rules_engine.rb` names the gem; `rules_engine_boundary_spec.rb` stays green at the end of every phase.

## How the work is split

Each phase ends green (`bundle exec rspec` for the files named, then the whole suite before a push), is one reviewable commit group, and can be judged on its own.

| Phase | What | Stories |
|---|---|---|
| 1 | The engine door and the sequence | 1, part of 7 |
| 2 | Duties, and retreat phases end to end | 2, part of 4, 6 (retreat rows) |
| 3 | Adjustment phases end to end | 3, rest of 4, 5, 6 (adjustment rows) |
| 4 | Game over, and the callers of `open_phase` | 7 |
| 5 | The parts, the styleguide, the docs, the older specs, the sweeps | 8, AC-6.6 |

Order: 1, 2, 3, 4, 5. Phase 2 and 3 both change `Seat` and the order screen; 3 builds on 2's `Duties`.

## Conventions (every phase)

- Test first: write the failing spec, run it and see it fail for the right reason, then write the code. Commit per step with a plain imperative sentence and the `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>` trailer.
- One test run at a time in the worktree: `cd web && bundle exec rspec <files>`. **Every phase ends with the whole `bundle exec rspec` green** (system specs included), not only the files it names, because each phase changes behavior other specs read. The specs that an earlier phase's change turns red are named in that phase and fixed in it.
- Specs build positions with `spec/support/rules_helpers.rb` (`rules_position`, `rules_order`, `unit_hash`) and results with `spec/support/results_fixtures.rb`. Real-engine specs use `RulesEngine` itself, never a double.
- Fixtures use the gem's hash form only. A spec file names no gem constant.
- Words are the app's own; rules are cited by number only.

---

## Phase 1: The engine door and the sequence

**Implements:** FR-2, D3, D4 (counts), AC-1.1 to AC-1.9, AC-7.1 (the stop), AC-7.3, AC-7.4, AC-8.4.
**Files:** `app/models/rules_engine.rb`, `app/models/phase.rb`, `app/models/game.rb`; specs `spec/models/rules_engine_spec.rb`, `spec/models/rules_engine_next_phase_spec.rb` (rewritten), `spec/models/phase_reveal_real_engine_spec.rb`, `spec/models/phase_reveal_spec.rb`, `spec/models/phase_concurrency_spec.rb`, `spec/models/game_spec.rb`, `spec/requests/reveal_post_spec.rb`, `spec/support/results_fixtures.rb`, `spec/models/rules_engine_boundary_spec.rb` (unchanged, must stay green), plus the banner partial of 1.4 and the pages that draw it.

### 1.1 The wrappers (contracts first)

Failing specs in `rules_engine_next_phase_spec.rb` (replacing the playtest-rule examples) and `rules_engine_spec.rb`:

```ruby
RSpec.describe RulesEngine, ".next_phase" do
  include RulesHelpers
  it "opens the fall after a spring result with no dislodged unit" do
    result = RulesEngine.adjudicate(RulesEngine.starting_position, [ move(:england, :lon, :nth) ])
    step = RulesEngine.next_phase(result.position)
    expect([ step.position.season, step.position.phase, step.winner, step.skipped ]).to eq([ :fall, :movement, nil, nil ])
  end
  it "keeps a retreat position that holds a dislodged unit as it is" do
    retreat = rules_position(units: [ [ :germany, :army, :vie ] ], phase: "retreat",
                             dislodged: [ [ :austria, :army, :vie, :boh ] ])
    expect(RulesEngine.next_phase(retreat).position).to eq(retreat)
  end
  it "goes from a fall retreat to the adjustment phase when a power has a build and a free home center" do
    over = rules_position(units: [ [ :germany, :army, :pru ] ], ownership: { kie: :germany, mun: :germany, war: :germany },
                          season: "fall", phase: "retreat")
    expect(RulesEngine.next_phase(over).position.phase).to eq(:adjustment)
  end
  it "reports the skipped adjustment phase" do
    balanced = rules_position(units: [ [ :france, :army, :par ] ], ownership: { par: :france }, season: "fall", phase: "retreat")
    step = RulesEngine.next_phase(balanced)
    expect([ step.position.season, step.position.year, step.skipped ]).to eq([ :spring, 1902, :adjustment ])
  end
  it "names a winner and leaves the final fall retreat position" do
    owned = RulesEngine.supply_centers.first(RulesEngine.victory_centers).to_h { |c| [ c.to_sym, :germany ] }
    over = rules_position(units: [], ownership: owned, season: "fall", phase: "retreat")
    step = RulesEngine.next_phase(over)
    expect([ step.winner, step.position.phase ]).to eq([ :germany, :retreat ])
  end
  it "raises InvalidInput for a movement position" do
    expect { RulesEngine.next_phase(RulesEngine.starting_position) }.to raise_error(RulesEngine::InvalidInput)
  end
end
```

`rules_engine_spec.rb` gains: `legal_builds` for Russia on an empty board lists the seven builds interface.md names (`[at, unit_type, coast]` from `to_h`); `adjustment_counts` returns seven `RulesEngine::Count` values sorted by power with `builds`/`disbands` for a France and a Germany board; `victory_centers` is 18.

Code, in `rules_engine.rb` (the `next_movement_position` method and its comment are deleted, and the class comment that mentions it is updated):

```ruby
# What the gem works out after each phase: the next position, a solo winner, and the adjustment phase when it was skipped
# (interface.md "The next phase"). Callers read position, winner and skipped from the result and name no gem class.
def next_phase(position) = TA.next_phase(position)

def legal_builds(position, power) = TA.legal_builds(position, power.to_sym)

# One power's adjustment numbers. The gem's AdjustmentCount has no hash form, so the app keeps these plain values and stores nothing.
Count = Data.define(:power, :centers, :units, :builds, :disbands)
def adjustment_counts(position)
  TA.adjustment_counts(position).map { |c| Count.new(power: c.power.to_s, centers: c.centers, units: c.units, builds: c.builds, disbands: c.disbands) }
end

def victory_centers = TA::Map.classic.victory_centers
```

`rules_engine_spec.rb` also gets the AC-8.4 example: `expect(RulesEngine).not_to respond_to(:next_movement_position)`. `RulesEngine.supply_centers` already exists (the `Editing` module). Run: `bundle exec rspec spec/models/rules_engine_spec.rb spec/models/rules_engine_next_phase_spec.rb spec/models/rules_engine_boundary_spec.rb` (the first two red, then green).

### 1.2 `Game#open_phase`, `over?`, `current_phase`, the winner

Failing specs in `game_spec.rb`:

- `open_phase` is the unrevealed phase; `over?` is false while one exists; after a won fall is revealed through the real engine (`reveal_position!(game, season: "fall", phase: "retreat", ownership: <eighteen centers of one power>, units: [], orders: [])`, which opens no next phase; `revealed_phase_with_result` always opens one, so it is not used here) `open_phase` is nil, `over?` is true and `current_phase` is the last revealed phase.
- `victory` is nil while the game is open; after a won fall it returns the winner's power id and the centers counted in the step's position (a center captured that fall is counted), and gives the same answer on repeated calls (AC-7.3).
- A spring phase and an adjustment phase in which a power holds the threshold (made by `set_owner`) open the next phase and report no winner (AC-7.4).

```ruby
# The phase players are playing, or nil once the game is over (spec 046 D11). Every writer uses this one.
def open_phase = phases.find_by(revealed_at: nil)

# A game with no open phase is over: every reveal opens the next phase in its own transaction except the one that ends the game.
def over? = !phases.exists?(revealed_at: nil)

# The phase a page draws its header from: the open phase, or the last revealed one when the game is over.
def current_phase = open_phase || phases.last

Victory = Data.define(:power, :centers, :threshold)

# Who won and with how many centers, or nil. The next-phase step is a pure function of the stored result, so this is the same on every call.
def victory
  return nil unless over?

  last = phases.last
  step = last.adjudication && RulesEngine.next_phase(last.adjudication.position)
  return nil unless step&.winner

  Victory.new(power: step.winner.to_s, centers: step.position.ownership.count { |_, owner| owner == step.winner }, threshold: RulesEngine.victory_centers)
end

# True on the pages of a spring phase opened after a fall whose adjustment phase the gem skipped (spec 046 D8). Read from the gem again, not stored.
def adjustment_skipped?
  open = open_phase
  return false unless open&.position&.phase == :movement

  previous = history.last
  !!previous&.adjudication && RulesEngine.next_phase(previous.adjudication.position).skipped == :adjustment
end
```

`step.winner` is a symbol; the specs assert the string.

### 1.3 `Phase#reveal!` uses the step

**Fixtures first.** Until Phase 2 and 3, `Seat#save_orders!` refuses a retreat or a build (`own_unit_at` searches `position.units` only), so Phase 1's specs make their positions and orders without it. `spec/support/results_fixtures.rb#reveal_position!` gains the keywords `season:`, `year:`, `ownership:`, `phase:` and `dislodged:` (it builds the position with `rules_position`, which already takes them) and keeps its current defaults, so no existing caller changes. A phase that must hold a retreat or a build is revealed with no saved orders in Phase 1 (the implied disband and the unordered builds are what the gem does with none); the cases with a saved retreat (AC-1.2) and a saved build (AC-1.4 with builds) are written in Phase 2 and Phase 3, where a seat can save them.

Failing specs, `phase_reveal_real_engine_spec.rb` and `phase_reveal_spec.rb` (the existing "opens the next movement phase" examples are rewritten to the gem's sequence): AC-1.1, AC-1.1a (spring movement, with and without a dislodged unit), AC-1.2 and AC-1.4 for the cases with no saved order (a retreat phase revealed with none disbands its unit and opens the fall movement phase from a spring, the adjustment or spring phase from a fall; an adjustment phase opens the spring of the next year), AC-1.3 (a fall center taken is owned in the next position, with no host edit; use `reveal_position!` from `results_fixtures.rb` with a position built through `rules_position`), AC-1.5 (adjustment revealed with no orders: the over-strength power's implied disband is in the stored result and the unit is gone from the next position), AC-1.6 (skipped adjustment: next is spring, `game.adjustment_skipped?` is true), AC-1.7 (the existing failure examples still hold: nothing stored when the engine raises; `reveal_post_spec.rb:112` stubbed `next_movement_position`, so it now stubs `RulesEngine.next_phase` the same way), AC-1.8 (the existing concurrency example, now also over a retreat phase and an adjustment phase made by `reveal_position!`), AC-1.9 (a date edit of that spring phase does not hide `adjustment_skipped?`; a spring phase after an adjustment phase is false), AC-7.1 (a winning fall: adjudication stored, no phase created, `over?`).

Code, in `phase.rb`:

```ruby
orders = SavedOrder.joins(:seat).where(phase_id: id).order("seats.power", :province).map(&:content)
result = RulesEngine.adjudicate(position, orders)  # an adjustment phase nobody entered still runs: that applies civil disorder
step = RulesEngine.next_phase(result.position)     # the winner is read before the phase of the position (spec 046 D3)
changed = Phase.where(id: id, revealed_at: nil).update_all(adjudication: result, revealed_at: Time.current, updated_at: Time.current)
raise Conflict unless changed == 1

game.phases.create!(number: number + 1, position: step.position) unless step.winner
:revealed
```

`reveal_post_spec.rb:218` expected the next phase to hold no dislodged units; it now asserts the next phase is a retreat phase that holds the unit. (Its "Settle it by hand." line at `:216` is changed in Phase 2.6, where the sentence changes.) After the transaction: `game.broadcast_seat_status if status == :revealed && !game.over?` and `game.broadcast_results_refresh` as now. `Game#seat_status_message` renders `open_phase.seat_statuses` and the broadcast is skipped when nil (Phase 4 covers the channel). The comment on `reveal!` and the "Spring becomes fall" comment are rewritten.

### 1.4 The skipped-adjustment line (AC-1.6, AC-1.9)

Failing request specs: `player_spec.rb`, `host_spec.rb` and `order_screen_spec.rb` show an info banner with the marker `skipped-adjustment` and the sentence "No adjustment phase this year: nobody has builds or disbands due." on the seat page, the host page and the order screen of a spring phase opened after a skipped adjustment phase (made with `reveal_position!` on a balanced fall); the same pages show none for a spring opened after an adjustment phase, and a date edit of the open phase (`edit_position!` with `set_date`) leaves the banner in place. New partial `phases/_skipped_note.html.erb`, drawn through `shared/_banner`:

```erb
<%# The one line for a skipped adjustment phase (spec 046 D8). locals: game %>
<% if game.adjustment_skipped? %>
  <%= render "shared/banner", kind: "info", marker: "skipped-adjustment", text: "No adjustment phase this year: nobody has builds or disbands due." %>
<% end %>
```

rendered in `games/show.html.erb`, `hosts/show.html.erb` and `seat_orders/show.html.erb` (not on a stepped-in page, as the other notices).

Done when: the whole `bundle exec rspec` is green. Commit: "Take the next phase from the gem's step and stop at a solo win".

---

## Phase 2: Duties, and retreat phases end to end

**Implements:** Story 2 (AC-2.1 to AC-2.8), AC-4.1, AC-4.4 (retreat), AC-4.5, AC-4.6 (retreat), AC-4.7, AC-5.1, AC-5.2 (retreat), AC-6.1, AC-6.2, AC-6.4, AC-6.5, AC-6.7 (retreat rows), D7, D12, D13, D15.
**Files:** `app/models/duties.rb` (new), `phase.rb` (statuses, pending), `seat.rb`, `order_choices.rb`, `phase_results.rb`, `app/controllers/{order_pickers,seat_orders,games,reveals}_controller.rb`, `app/helpers/{order_label,outcome}_helper.rb`, views `seat_orders/{show,_unit_row,_submit_bar}`, `order_pickers/{show,_draft}`, `games/show`, `reveals/show`, `shared/_seat_status`, `results/{_row,_section}`; specs listed per step.

### 2.1 `Duties`

Failing spec `spec/models/duties_spec.rb` (plain Ruby, positions from `rules_position`):

- Movement: `kind == :movement`, `orderable_units` are the power's units, `idle?` is false even for a power with no unit (spec 046 Known limits).
- Retreat: a power with two dislodged units, one with options and one hemmed in, gives `orderable_units` of the first only and `disband_only_units` of the second; a power with no dislodged unit is `idle?` with the reason `"None of your units was dislodged."`; a power whose only dislodged unit has no option is `idle?` with `"Your army in VIE has nowhere to retreat, so it will be disbanded."`.
- `Duties.for_all(position)` returns the seven powers' duties, computing the adjustment counts once (a spy on `RulesEngine.adjustment_counts` sees one call).
- Adjustment cases are added in Phase 3.

```ruby
# What one power has to do in one position, read from the position alone (spec 046 D4). It reads no order and no submission.
class Duties
  attr_reader :kind, :power

  def self.for(position, power) = new(position, power.to_s, RulesEngine.adjustment_counts(position))
  def self.for_all(position)
    counts = RulesEngine.adjustment_counts(position)
    RulesEngine.powers.to_h { |p| [ p.id.to_s, new(position, p.id.to_s, counts) ] }
  end

  def initialize(position, power, counts)
    @position, @power, @kind = position, power, position.phase
    @count = counts.find { |c| c.power == power }
  end

  # The units the seat can open a picker for.
  def orderable_units
    @orderable_units ||= case kind
    when :movement then own_units
    when :retreat then dislodged.select { |unit| RulesEngine.legal_orders(@position, unit).size > 1 }
    when :adjustment then disbands_due.positive? ? own_units : []
    end
  end

  # Dislodged units whose only legal order is the disband (spec 046 D4).
  def disband_only_units = kind == :retreat ? dislodged - orderable_units : []

  def idle? = kind != :movement && !something_to_order?
  def something_to_order? = orderable_units.any? || build_provinces.any?
  # ... reasons, builds_due, disbands_due, build_provinces, total: added with the phase that needs them
end
```

`reasons` returns the sentences of spec D7 as an array (one per idle unit for the retreat case). `RulesEngine.legal_orders(position, unit)` for a dislodged unit is the `Disband` first and then the retreats (interface.md), so "more than one" means an option exists.

### 2.2 The status list's third state

Failing specs: `phase_spec.rb` ("#seat_statuses" gets idle cases: a retreat phase where only England has a dislodged unit with options marks the other six `idle`, and `submitted` never makes an idle seat read as not idle); `phase.pending` leaves idle seats out; `seat_status_helper_spec.rb` and `spec/views/glyph_partials_spec.rb` (an idle row reads "Nothing to do" with no glyph inside `.seat-status__state`); `status_payload_secrecy_spec.rb` gains AC-4.5 (two games with the same position, seats and submissions and different saved orders send identical broadcast and catch-up messages).

```ruby
# phase.rb
Status = Data.define(:power, :submitted, :idle) do
  def initialize(power:, submitted:, idle: false) = super
end

def seat_statuses
  seats = game.seats.index_by(&:power)
  done = submissions.pluck(:seat_id).to_set
  duties = Duties.for_all(position)
  RulesEngine.powers.map do |power|
    seat = seats[power.id.to_s]
    Status.new(power: power.id.to_s, submitted: !seat.nil? && done.include?(seat.id), idle: duties.fetch(power.id.to_s).idle?)
  end
end
```

`seat_statuses` must still match the scan `status_broadcast_scan_spec.rb` (no `saved_orders`/`SavedOrder`/`orders_for`): it reads only seats, submissions and the position. `pending` skips `idle` powers. `shared/_seat_status.html.erb`:

```erb
<% word, glyph_name = if status.idle then [ "Nothing to do", nil ]
   elsif status.submitted then [ "Submitted", :submitted ] else [ "Not submitted", :not_submitted ] end -%>
... <span class="seat-status__state"><%= glyph(glyph_name) if glyph_name %><%= word %></span>
```

### 2.3 `Seat`: the retreat key and refusals

Failing specs in `seat_orders_spec.rb`, `seat_spec.rb`, `orders_spec.rb` (request), over a retreat position (a game whose open phase position is set with `phase.update_columns(position: rules_position(..., phase: "retreat", dislodged: ...))`):

- AC-2.4/AC-2.5: a legal retreat for a dislodged unit saves under the unit's province; a retreat to the attacker's province, to an occupied province and to a standoff province each refuse with the sentence of its reason and save nothing; the sentences are the existing three.
- AC-2.6: a retreat order for another power's dislodged unit, or for a province whose unit was not dislodged, refuses "No unit of yours is waiting to retreat from VIE."; a movement order refuses with `wrong_phase`.
- AC-2.7: `Seat::REASONS` unit spec: `coast_required`, `coast_not_allowed`, `no_such_unit` formatted with the noun phrases of a move, a retreat and a build read correctly (the three phrases are fixed strings in the spec).
- AC-4.7: `save_orders!(phase, {}, submit: true)` for an idle seat raises `Seat::Refusal` "You have nothing to order in this phase." and creates no submission; the controller answers the refusal (422).
- AC-2.8: editing a saved retreat withdraws the submission.
- AC-1.2 (the saved case): a retreat phase revealed with a saved legal retreat puts the unit at its destination in the next position, from a spring (next: the fall movement phase) and from a fall (next: the adjustment or spring phase the gem names), through `Seat#save_orders!` and the real engine (`phase_reveal_real_engine_spec.rb`).

Code: `own_unit_at` becomes `subject_at(phase, province)`; the key shape check is unchanged and first:

```ruby
def subject_at(phase, province)
  raise Refusal, UNREADABLE unless province.match?(/\A[a-z]{3}\z/) && RulesEngine.province?(province)

  position = phase.position
  case position.phase
  when :retreat
    unit = position.dislodged_units.map(&:unit).find { |u| u.location.province.to_s == province && u.power.to_s == power }
    raise Refusal, "No unit of yours is waiting to retreat from #{province.upcase}." unless unit
    unit
  else # movement; the adjustment rules are added with that phase
    unit = position.units.find { |u| u.location.province.to_s == province && u.power.to_s == power }
    raise Refusal, "You have no unit in #{province.upcase}." unless unit
    unit
  end
end
```

`read_order` refuses every non-build order whose unit is nil (a hold, move or retreat sent for a province with no unit of the seat's) with "You have no unit in X.", so `named` never meets a nil unit. `save_orders!` calls `subject_at` for every key, as it does today, and refuses a Submit for an idle seat inside the lock: `raise Refusal, NOTHING_TO_ORDER if submit && Duties.for(phase.position, power).idle?` placed before any write. `named` in `read_order` supplies both keys the sentences use, `unit` and `Unit` (the second capitalized), with an article helper ("an army", "a fleet"): "the army in LON" for a move, "the dislodged army in VIE" for a retreat and "a fleet in STP" / "an army in STP" for a build. A unit spec covers all three phrases through `Seat::REASONS`. The three sentences become:

```ruby
no_such_unit: "There is no such unit to order.",
coast_not_allowed: "%{Unit} can't name a coast.",
coast_required: "%{Unit} must name a coast.",
```

### 2.4 The retreat picker

Failing specs `order_choices_spec.rb` and `order_pickers_spec.rb` (request, including the crawl helper over a retreat position):

- AC-2.2: first step is "Retreat" (only when an option exists), "Disband" (a form saving the disband order's JSON), "No order (disbands)" only when an order is saved; "Retreat" leads to the destinations the gem lists for that unit; the crawl compares every reachable save value with `RulesEngine.legal_orders`.
- AC-2.3: a fleet whose destination has two coasts gets "Which coast?".
- AC-2.1: a province of a dislodged unit with only a disband answers the stranger page; the picker for a unit that was not dislodged does too.

`OrderChoices` is generalized by the position's phase. `@orders` already comes from `RulesEngine.legal_orders(position, unit)`; `step` dispatches:

```ruby
def step(draft)
  return nil unless draft.keys.all? { |key| DRAFT_KEYS.include?(key) } && draft.values.all?(String)
  case @position.phase
  when :retreat then retreat_step(draft)
  else existing movement code
  end
end

def retreat_step(draft)
  return retreat_action_step if draft.empty?
  case draft.keys.sort
  when %w[kind] then draft["kind"] == "retreat" ? destinations_step(types: %w[retreat], title: "Retreat where?", label: "Retreat") : nil
  when %w[kind to] then draft["kind"] == "retreat" ? which_way_step(draft["to"], label: "Retreat to") : nil
  end
end
```

`OrderChoices` today reads the move types in `destinations` (`order_choices.rb:53`), hard-codes the draft kind `"move"` for the destination and the back link (`:68`, `:93`) and gives a coast word only to a `"move"` (`:76`). They become parameters of one `Flow = Data.define(:kind, :types, :title, :label)`: `MOVE = Flow.new("move", %w[move move_via_convoy], "Move where?", "Move")` and `RETREAT = Flow.new("retreat", %w[retreat], "Retreat where?", "Retreat")`. `destinations(flow)` groups `of_type(*flow.types)` by the destination province (`h["destination"]["province"]` for a `move` and a `retreat`, `h["to"]` for `move_via_convoy`); `destinations_step(flow)`, `which_way_step(flow, province)` and `move_note(h)` use `flow.kind` for the draft and the back link, and `move_note` gives the coast word to a `move` or a `retreat` (so a single-coast fleet retreat names its coast). The movement specs are unchanged and must still pass (`order_choices_spec.rb`). For an adjustment unit, `step` has its own branch:

```ruby
when :adjustment then draft.empty? ? disband_step : nil

def disband_step
  disband = @orders.first.first # the unit's Disband: legal_orders in an adjustment position is that order alone
  choices = [ Choice.new("Disband", nil, nil, nil, save_of(disband)) ]
  choices << Choice.new("No disband (keeps it)", nil, nil, nil, "") if @ordered
  Step.new("Disband this unit?", [], choices, nil)
end
```

`retreat_action_step` builds `Choice`s from the first (Disband) legal order, a "Retreat" draft choice when any retreat order exists, and the clear choice. `OrderPickersController#show` finds the subject with `Duties`:

```ruby
@unit = @duties.orderable_units.find { |u| u.location.province.to_s == @province }
```

where `@duties = Duties.for(@phase.position, @seat.power)` (movement: the same as today's lookup, since `orderable_units` is the power's units).

### 2.5 The retreat screens

Failing specs: `phase_spec.rb` (AC-4.4: a vacant power that has something to order reads "Not submitted", a vacant idle power reads "Nothing to do"), `order_screen_spec.rb` (request): AC-2.4 (after a saved retreat or disband the unit row reads "Retreat to Galicia (GAL)" / "Disband"), AC-2.1 (the unit with options is a `.unit-row` link; the hemmed-in unit is a plain line "will be disbanded", not a link), AC-4.1 (an idle seat: the page says "None of your units was dislodged.", no `.submit-bar`, no picker link), the seat page `player_spec.rb` (an idle seat shows the reason and no "Enter orders"; otherwise "1 of 2 units ordered."), AC-5.1 (`reveal_spec.rb`: only seats with something to order are listed; the closing line by phase, D15: movement "Their unordered units will hold.", retreat "Their dislodged units will be disbanded."), AC-4.6 (`reveal_spec.rb`: when every seat is idle the reveal page says "No power has anything to order in this phase." in place of "Every power has submitted.", and the reveal works; `@nothing_to_order = @phase.seat_statuses.all?(&:idle)` in `RevealsController#show`), AC-5.2 (`step_in_spec.rb`: a stepped-in retreat screen, picker and save).

`SeatOrdersController#load_page` loads `@duties`, counts what is ordered as the saved provinces that are among `@duties.orderable_units` (so an explicit disband sent for a hemmed-in unit never makes "2 of 1 ordered"), `@units = @duties.orderable_units.sort_by(...)`, `@stored`, `@submitted`. `show.html.erb` branches: `@duties.idle?` draws the reasons in a `.prose`-less paragraph list and no submit bar; else the lead sentence is by kind (D15) and rows as today, then `disband_only_units` lines. `_unit_row` shows "disbands" for no order when the kind is retreat (`unit-row__order--none`), and `order_words` for a stored order. `_submit_bar` gets `duties` for nothing new yet.

### 2.6 Retreat results

Failing specs: `phase_results_spec.rb`, `real_results_spec.rb`, `results_spec.rb`, `host_results_spec.rb`, `spec/views/results_partials_spec.rb`, `order_label_helper_spec.rb`:

- AC-6.1 (retreat half), AC-6.2: a retreat row's heading is the dislodged unit ("Army in Vienna (VIE)", with its icon) and the order line "Retreat to Galicia (GAL)" (a fleet adds the coast in words) or "Disband"; the unit that took the province is not the heading.
- AC-6.4: an implied disband has the note "Removed (no order given)"; an implied hold in a movement phase keeps "No valid order, so it held".
- AC-6.7: a bounced retreat has the note "Bounced, so it was disbanded".
- AC-6.5: (the `reveal_post_spec.rb:216` assertion "Settle it by hand." and the sample at `styleguide/show.html.erb:264` change with it) the banner for a unit dislodged in the latest movement phase reads "<Power>'s army in X was dislodged. It retreats or disbands in the next phase." and nothing says "Settle it by hand" (spec 025 AC-7.3's check is amended).

```ruby
# phase_results.rb: the unit of a row of a retreat phase is the dislodged unit
def starting_units
  @starting_units ||= begin
    hash = phase.position.to_h
    source = hash["phase"] == "retreat" ? hash["dislodged_units"].map { |entry| entry["unit"] } : hash["units"]
    source.to_h { |unit| [ unit.dig("location", "province"), unit ] }
  end
end
```

`Row` is unchanged: `result_note` needs only the row's order, result and flags. `order_words` gains `retreat` ("Retreat to <province>" plus ", north coast" for a coast) and `disband` ("Disband"). `results/_row.html.erb` takes the note from a helper `result_note(row)`:

```ruby
def result_note(row)
  if row.order["type"] == "disband" && !row.submitted then "Removed (no order given)"
  elsif row.order["type"] == "retreat" && row.result == "bounced" then "Bounced, so it was disbanded"
  elsif !row.submitted then (row.dislodged ? "No valid order" : "No valid order, so it held")
  end
end
```

Done when: `bundle exec rspec spec/models spec/requests spec/helpers spec/views` is green, then `bundle exec rspec` for the whole suite once. Commit groups: "Add Duties", "Show Nothing to do in the status list", "Let a seat order retreats", "Offer retreats in the picker", "Draw the retreat screens", "Say what a retreat result did".

---

## Phase 3: Adjustment phases end to end

**Implements:** Story 3 (AC-3.1 to AC-3.9), AC-4.2, AC-4.3, AC-4.4 (adjustment), AC-4.6 (adjustment), AC-5.3, AC-5.5, AC-6.1 (adjustment half), AC-6.3, D5, D6, D9, D10, D13, D14, D16.
**Files:** `duties.rb`, `build_choices.rb` (new), `seat.rb`, `order_choices.rb`, `game.rb` (`edit_position!`), `position_edit.rb`, `app/controllers/concerns/position_editing.rb`, `app/helpers/adjust_count_helper.rb` (new), `order_pickers_controller.rb`, `seat_orders_controller.rb`, `games_controller.rb`, views `seat_orders/{show,_unit_row,_build_row,_adjust_count,_submit_bar}`, `order_pickers/{show,_draft,_build_draft}`, `games/show`, `reveals/show`, `results/_row`; `app/assets/stylesheets/components.css`; specs per step.

### 3.1 Duties for adjustments

Failing cases in `duties_spec.rb`: a Russia board with 4 builds and the seven free provinces gives `builds_due == 4`, `build_provinces == %w[mos sev stp war]`, `total == 4`; a France board with a disband due gives `disbands_due == 1`, `orderable_units` both units, `total == 1`; a power with both counts zero is `idle?` with "You have no builds or disbands due."; a power owed one build with no free home center (all home centers occupied) is `idle?` with "You are owed 1 build, but you have no free home center to build in."; `shortfall(chosen)` gives "You will build 1 of 2. A build you don't order is not made." / "You will disband 1 of 2. The rest are made for you." and nil when chosen equals due.

```ruby
def builds_due = @count&.builds.to_i
def disbands_due = @count&.disbands.to_i
def build_provinces
  @build_provinces ||= kind == :adjustment && builds_due.positive? ? RulesEngine.legal_builds(@position, @power).map { |b| b.to_h["at"] }.uniq : []
end
def total = kind == :adjustment ? (builds_due.positive? ? [ builds_due, build_provinces.size ].min : disbands_due) : orderable_units.size
```

`orderable_units` for adjustment already returns own units when disbands are due, and `RulesEngine.legal_orders(position, unit)` gives that unit's `Disband` (used by the picker).

### 3.2 `Seat`: builds and disbands, the caps

Failing specs in `seat_orders_spec.rb` / `orders_spec.rb` over an adjustment position:

- AC-3.5: a seat with one build due saves one build; a second build refuses "You have only 1 build due." and the request saves none of its entries.
- AC-3.7: the same for disbands.
- AC-3.8: a build refused for each gem reason (`not_home_center`, `center_not_owned`, `occupied`, `fleet_not_allowed`, `coast_required`, `coast_not_allowed`) with its sentence; the two coast sentences read correctly for a build ("a fleet in STP").
- A blank on a build province clears its saved build; a disband for a province with no unit of the seat's refuses "You have no unit in …"; a build needs no unit.
- AC-3.9 and AC-1.4 (the saved case): a legal build saved and revealed with the real engine puts the unit in the next position, and the next open phase is the spring of the next year with the built unit on the board.
- AC-2.8 (adjustment): editing an order withdraws the submission.

Code:

```ruby
# in subject_at, the adjustment branch: the key is a province; a unit is found when there is one of the seat's.
when :adjustment
  position.units.find { |u| u.location.province.to_s == province && u.power.to_s == power }   # nil for a build province
```

`read_order` refuses every order but a build when `unit` is nil, with "You have no unit in X."; for a build `named` is `{ unit: "#{article(type)} #{type} in X", Unit: "...".upcase_first }`. After parsing, before any write:

```ruby
def enforce_caps!(phase, stored, parsed)
  return unless phase.position.phase == :adjustment
  duties = Duties.for(phase.position, power)
  projected = stored.merge(parsed.compact).except(*parsed.select { |_, order| order.nil? }.keys)
  builds = projected.values.count { |o| o.to_h["type"] == "build" }
  disbands = projected.values.count { |o| o.to_h["type"] == "disband" }
  raise Refusal, format(REASONS[:too_many_builds], count: duties.builds_due) if builds > duties.builds_due
  raise Refusal, format(REASONS[:too_many_disbands], count: duties.disbands_due) if disbands > duties.disbands_due
end
```

with `too_many_builds: "You have only %{count} build(s) due."`. Because a whole call is one transaction, the refusal leaves nothing saved.

### 3.3 The build and disband pickers

Failing specs `build_choices_spec.rb` (new, plain Ruby), `order_choices_spec.rb`, `order_pickers_spec.rb`:

- AC-3.2: for a power with builds due, `BuildChoices.new(position, "russia", "stp", ordered: false).step({})` offers exactly the builds `legal_builds` gives for STP (army, fleet north coast, fleet south coast), each a save of the build's JSON, plus "No build here" only when ordered; any non-empty draft is nil. The crawl compares every save value with `RulesEngine.legal_builds`.
- AC-3.6: `OrderChoices` for an adjustment unit offers "Disband" and, when ordered, "No disband (keeps it)"; a draft is nil.
- The picker's stranger cases: a province that is not a free home center, or a unit when no disband is due.

```ruby
# app/models/build_choices.rb: the one step of a build: what to build on one home center (spec 046 D9).
class BuildChoices
  def initialize(position, power, province, ordered:)
    @province, @ordered = province, ordered
    @orders = RulesEngine.legal_builds(position, power).select { |order| order.at.to_s == province }
  end

  def step(draft)
    return nil unless draft.empty? && @orders.any?
    choices = @orders.map { |order| OrderChoices::Choice.new(words(order.to_h), nil, nil, nil, JSON.generate(order.to_h)) }
    choices << OrderChoices::Choice.new("No build here", nil, nil, nil, "") if @ordered
    OrderChoices::Step.new("What to build?", [], choices, nil)
  end
  # words: "Army", "Fleet", "Fleet, south coast"
end
```

`OrderPickersController` picks the subject: `@unit` (a unit) or `@build_province` (a province in `@duties.build_provinces`), else the stranger page. `order_pickers/show` renders `_draft` for a unit and `_build_draft` (the province in full, "Build in Saint Petersburg (STP)") for a build.

### 3.4 The adjustment screens and `.adjust-count`

Failing specs: `order_screen_spec.rb` (AC-3.1, AC-3.3, AC-3.4, AC-3.6, AC-4.2, AC-4.3, AC-4.6), `player_spec.rb`, `reveal_spec.rb` (AC-5.1 for adjustment, the closing line), `adjust_count_helper_spec.rb` (new: "Build 2" and "1 chosen"; zero due draws nothing; the partial is the only writer of the class, by a source scan like spec 025 AC-8.2), `step_in_spec.rb` (AC-5.2 adjustment), and system specs in Phase 5 for layout.

`seat_orders/_adjust_count.html.erb`:

```erb
<%# The only writer of .adjust-count (spec 046 D14). locals: kind ("build" or "disband"), due, chosen. Zero due draws nothing. %>
<% if due.positive? %>
  <p class="adjust-count"><span class="adjust-count__kind"><%= kind.capitalize %> <%= due %></span> <span class="adjust-count__chosen"><%= chosen %> chosen</span></p>
<% end %>
```

`_build_row.html.erb` mirrors `_unit_row`: a `.list__row.unit-row` link to `picker_path_for(phase.number, province)`, the ordered type's icon when a build is stored (a neutral "Build here" text otherwise), `order_words` or "no build" as the order line. `show.html.erb` for an adjustment: `_adjust_count`, then for builds the rows of `@duties.build_provinces` and for disbands the rows of `@duties.orderable_units` with the D10 sentence first. The submit bar gets `shortfall` from the duties and shows it above the button when present. `games/show` says "N of M builds chosen." / "N of M disbands chosen." and the idle reasons.

CSS in `components.css`: `.adjust-count { margin: 0; display: flex; flex-wrap: wrap; gap: var(--space-2) var(--space-3); }`, `.adjust-count__kind { font-weight: var(--weight-strong); }`, `.adjust-count__chosen { color: var(--color-text-muted); }`. No color token, no mono face.

### 3.5 Position edits and adjustment results

Failing specs `game_position_edit_spec.rb`, `position_editor_spec.rb`, `position_edit_spec.rb`, `status_broadcast` specs, `results_spec.rb`:

- AC-5.3: in an adjustment phase, a unit edit that fills a free home center removes that province from `Duties#build_provinces` and from the order screen's rows (`position_editor_spec.rb`); in a retreat or adjustment phase any edit broadcasts the status list after commit even when no submission was withdrawn (`seat_status_broadcast_spec.rb` pattern).
- AC-5.5: an owner edit in an adjustment phase clears every seat's orders, the host's banner says "Saved orders for this phase were cleared." and each seat's notice (`board_cleared_at`) appears; in a movement phase an owner edit still reads "Orders are kept." and sets no notice.
- AC-6.1 (adjustment half), AC-6.3: real-engine adjustment results (a succeeded build, an implied disband), and an ignored build written straight to the stored result, draw with each row's words; a build row's heading is "Build in Saint Petersburg (STP)", its line "Build a fleet, south coast", with the type's icon.

```ruby
# position_edit.rb: an owner edit changes the counts of an adjustment phase, so it clears orders there (spec 046 D16).
def clears_orders?(phase_kind = nil)
  detail.is_a?(Hash) && (CLEARING.include?(detail["action"]) || (detail["action"] == "owner_set" && phase_kind == :adjustment))
end
```

`Game#edit_position!` passes the phase's kind, uses `open_phase` and, in a retreat or adjustment phase, always broadcasts after commit. `board_cleared_at` selects rows the same way (it needs each row's phase kind through `row.phase`). `position_editing.rb#edit!` words the banner by `row.clears_orders?(@phase.position.phase)`.

`order_words` gains `build`: "Build an army" / "Build a fleet, south coast". `results/_row` for a build: no unit; heading "Build in <province>", `unit_icon(row.power, order["unit_type"])`.

Done when: `bundle exec rspec` is green. Commits: "Add the build picker and Duties for adjustments", "Cap builds and disbands at what is due", "Draw the adjustment screens and .adjust-count", "Clear orders after an owner edit in an adjustment phase", "Say what an adjustment result did".

---

## Phase 4: Game over, and every caller of the open-phase split

**Implements:** Story 7 (AC-7.2, AC-7.5, AC-7.6, AC-7.7), D11, AC-5.4.
**Files:** `game.rb`, `app/channels/seat_status_channel.rb`, `app/controllers/{games,hosts,reveals,step_ins,seat_links,reissues}_controller.rb`, `concerns/{game_access,order_screen,position_editing,resumable_games}.rb`, views `seat_orders/revealed`, `games/show`, `hosts/show`, `results/_section`, `phases/_status` (guarded), `shared/_game_over` (a partial that writes the one sentence through `shared/_banner`), helper `game_over_helper.rb`.

### Every caller of `current_phase` and of the open phase, and the spec that covers it

| Caller | After this feature | Spec |
|---|---|---|
| `game.rb` `current_phase` (definition) | `open_phase \|\| phases.last` (Phase 1) | `game_spec.rb` |
| `game.rb#seat_status_message` (line 88) | built from `open_phase`; nil → the broadcast is skipped and the channel transmits nothing | `seat_status_broadcast_spec.rb`, `status_payload_secrecy_spec.rb` (an over game: no message), `seat_status_channel` catch-up spec |
| `game.rb#reissue_seat!` | `open_phase`; raises `Game::Over` when nil | `reissue_spec.rb` (a reissue in an over game: no error, banner, nothing changed) |
| `game.rb#edit_position!` | `open_phase`; raises `Game::Over` when nil | `game_position_edit_spec.rb`, `position_editor_spec.rb` |
| `Phase#reveal!` | stops when the step names a winner (Phase 1) | `phase_reveal_real_engine_spec.rb` |
| `reveals_controller.rb` :20, :33 | `find_open_or_redirect` uses `open_phase`: over → host page + "The game is over." banner; the success text names the next phase or the winner | `reveal_post_spec.rb`, `reveal_spec.rb` |
| `step_ins_controller.rb` :32 | over → host page + banner (no redirect to the revealed phase's confirmation) | `step_in_confirm_spec.rb`, `step_in_spec.rb` |
| `seat_links_controller.rb` :10 | an over game: a host browser opening another seat's link is sent to the host page and nothing is stored | `step_in_reissue_spec.rb` / a new `over_game_spec.rb` |
| `game_access.rb#send_to_step_in` :81 | over → delete the foreign seat cookie and go to the host page | `host_own_seat_spec.rb` |
| `games_controller.rb#show` :33 | `current_phase` for the header; over → Game over banner, no order link, no status list | `player_spec.rb`, `over_game_spec.rb` |
| `hosts_controller.rb` :8 | the same; over → no Reveal, no Edit the board, no status | `host_spec.rb`, `over_game_spec.rb` |
| `order_screen.rb#find_phase_or_stranger` :10 | `@phase.number <= current_phase.number` stays correct (the last revealed number); GET → results; PUT → 409 page | `order_screen_spec.rb`, `orders_spec.rb`, `over_game_spec.rb` |
| `seat_orders/revealed.html.erb` :7 | over → "See the results" link to the results page, never to itself | `over_game_spec.rb` (stepped-in 409) |
| `position_editing.rb#find_open_phase` :24 | over → host page + banner | `position_editor_spec.rb` |
| `resumable_games.rb` :24-27 | the game's `current_phase` (the open phase, or the last) so an over game stays listed | `resume_game_spec.rb`, `resume_secrecy_spec.rb`, `over_game_spec.rb` (AC-7.6) |
| `results/_live.html.erb` on the seat and host pages | not rendered when `game.over?`: `ResultsChannel#subscribed` sends a refresh to any subscriber of a revealed phase, so a page of an over game that subscribed would be refreshed on every load | `over_game_spec.rb` (no `turbo-cable-stream-source` for the results stream on either page), `spec/channels/results_subscription_spec.rb` (the channel itself is unchanged) |
| `reissues_controller.rb` `show` and `create` | `before_action :game_over!, if: -> { @game.over? }, only: %i[show create]` (the host page and the banner; the `rescue Game::Over` in `create` stays as a backstop) | `reissue_spec.rb`, `over_game_spec.rb` (the GET and the POST) |
| `phases/_status.html.erb` | not drawn in an over game (the pages guard it) | `over_game_spec.rb` |
| `results/_section.html.erb` | shows the Game over banner above the last phase's rows | `results_spec.rb`, `host_results_spec.rb` |

### 4.1 The specs first

`spec/requests/over_game_spec.rb` (new, AC-7.2, AC-7.5, AC-7.6): build an over game by revealing a won fall with `reveal_position!` over 18 centers (the helper from `results_fixtures.rb`, with `ownership` of eighteen centers for one power; the same real engine path as Phase 1). Then:

- The seat page, host page and last results page show "Game over: Germany won with 18 supply centers" (AC-7.2) and the seat and host pages have no `.submit-bar`, no "Enter orders", no "Reveal orders", no "Edit the board" and no `#seat-status`.
- AC-7.5: every request in the list answers without a loop or an error: the seat's orders GET (303 to the results), a picker GET, an orders PUT (409 page, whose link goes to the results), the reveal GET and POST (303 to the host page with the banner), the step-in GET and POST, a stepped-in orders GET (409 page, link to the results), a seat reissue GET and POST, the position editor's GET and a PATCH, the seat link of a seat that is not the host's with the host cookie. Each is followed to its end with `follow_redirect!` and capped at three hops.
- AC-7.6: `GET /` for a browser with a seat cookie, and for one holding only the host cookie, lists the game with the last phase's header (the host-only card links to the host page).
- AC-7.7: seventeen centers at the end of a fall opens the next phase (`over?` false).

Plus `seat_status_channel_spec`-style: after the winning reveal `SeatStatusChannel` transmits nothing on subscribe, and the reveal sent no seat-status broadcast.

### 4.2 The code

```ruby
# game.rb
class Over < StandardError; end # the game has no open phase

def seat_status_message
  html = ApplicationController.render(partial: "shared/seat_status", locals: { statuses: open_phase.seat_statuses })
  Turbo::StreamsChannel.turbo_stream_action_tag(:update, target: "seat-status", template: html, method: :morph)
end

def broadcast_seat_status
  return if over?
  ...unchanged
end
```

`SeatStatusChannel#subscribed` rejects nothing but transmits only `unless game.over?` (the structure of `seat_status_message` and the scan regexes stay as they are). `reissue_seat!` and `edit_position!` read `phases.lock.find_by(revealed_at: nil) || raise(Over)`. `ReissuesController#show` and `#create` run `game_over!` first (a `before_action` that answers the host page with the banner when `@game.over?`), so neither the GET nor the POST reaches `reissue_seat!`; the `rescue Game::Over` is the backstop for a reveal that lands in between. Controllers rescue `Game::Over`:

```ruby
# a shared helper in GameAccess
def game_over!(game = @game)
  flash[:banner] = { "kind" => "info", "text" => "The game is over." }
  redirect_to game_host_path(game.public_id), status: :see_other
end
```

used by `reveals_controller#find_open_or_redirect` (`return game_over! if @game.over?`), `step_ins_controller#find_phase_or_redirect`, `position_editing#find_open_phase`, `reissues_controller` (`rescue Game::Over`), `seat_links_controller` and `send_to_step_in`. `resumable_games` keeps its query count: it loads each held game's latest phase in one query (the open phase, or, for a game with none, the one of highest number, for example `Phase.where(game_id: ids).group(:game_id).maximum(:number)` and one `where(game_id:, number:)` read), so `resume_secrecy_spec.rb`'s limit of three queries on games, seats and phases holds whatever the cookies; that example gains a cookie of an over game. The Game over sentence is `game_over_text(game)` in `game_over_helper.rb`: "Game over: #{power_name(v.power)} won with #{v.centers} supply centers." written through `shared/_banner` (kind info, marker `game-over`) from `shared/_game_over.html.erb`, drawn on the seat page, the host page and the last phase's `results/_section` (the section already receives `game:`). The reveal's success banner: "#{title} was revealed. It is now #{open.title}." or, when over, "…was revealed. The game is over: #{power} won."

Done when: `bundle exec rspec` is green. Commits: "Split open_phase from current_phase", "Show Game over and stop every page that needs an open phase".

---

## Phase 5: The parts, the styleguide, the docs, the older specs, the sweeps

**Implements:** Story 8 (AC-8.1 to AC-8.4), AC-5.4, AC-6.6, FR-3, FR-5.
**Files:** `app/views/styleguide/show.html.erb`, `app/helpers/styleguide_helper.rb`, `spec/requests/styleguide_spec.rb`, `spec/system/styleguide_layout_spec.rb`, `spec/system/{phase_screens,order_pickers,reveal_results}_spec.rb` (new retreat and adjustment cases), `web/CHANGELOG.md`, `docs/design-system.md`, `spec/docs/design_system_spec.rb`, `spec/support/secrecy_routes.rb`, `spec/requests/order_secrecy_spec.rb`, the amended specs 022, 023, 024, 025, 027, 028, 082 and `spec/docs/spec_amendments_spec.rb`.

### 5.1 The styleguide (AC-8.1)

Failing `styleguide_spec.rb` examples: a section `data-component="adjust-count"` shows `.adjust-count` as "Build 2 / 1 chosen" and "Disband 1 / 0 chosen"; the unit-row section also shows a retreat row (a dislodged unit "disbands"), a build row ("Build a fleet, south coast") and a disband row; the picker section also shows a retreat step and a build step; the seat-status section has a fourth list with a "Nothing to do" row; the results sample has a retreat row, a build row and an implied disband with the new notes. The edits to `styleguide_spec.rb` are named, not left to chance: the component list at its top (a `match_array`) gains `adjust-count`; the seat-status example (`contain_exactly`, `lists.size == 3`, `[7,7,7]`) becomes four lists of seven; the glyph count at `:41` and any count of the results sample are re-derived from the new samples; the sample banner at `show.html.erb:264` that says "Settle it by hand." is reworded with the banner. The built parts are drawn only through their partials and helpers (the existing "every class it uses exists" check covers `.adjust-count`).

`styleguide_helper.rb` gets `sample_retreat_step` and `sample_build_step` built from `OrderChoices` / `BuildChoices` over positions from `rules_position` (no database), and `sample_result_groups` gains the new rows.

### 5.2 System specs (FR-5, layout)

`spec/system/phase_screens_spec.rb`, `order_pickers_spec.rb`, `reveal_results_spec.rb`, `styleguide_layout_spec.rb`: at 320 and 390 pixels, a retreat order screen, a build order screen with `.adjust-count`, the picker for a build and the nothing-to-do page have no sideways scroll, every tap target is 44 pixels, the sticky action area holds the submit bar, and `.adjust-count` text is 16 pixels or more. One end-to-end system spec plays a retreat phase on a phone viewport: a dislodged unit, pick a retreat, submit, the host reveals, the results show "Retreat to …" and the next phase opens (Story 1 and 2 in a browser).

### 5.3 The docs and the amendments (AC-8.2, AC-8.3)

- `docs/design-system.md`: the 1.0 catalog row for `.adjust-count` becomes "(built, #46)"; the unit row and picker rows add "used by retreats, builds and disbands"; the seat-status row and the glyph table say "Nothing to do" is a word with no glyph; `design_system_spec.rb` is updated where it reads the catalog.
- Changelog rows naming spec 046 in specs 022 (D3 and FR-8: the playtest rule is replaced by the gem's step), 023 (the picker serves retreats, builds and disbands), 024 (the third state; `seat_statuses` also reads the position), 025 (the banner sentence, the row words), 027 (D3: an owner edit clears orders in an adjustment phase; every edit broadcasts in a retreat or adjustment phase), 028 (an over game is listed), 082 (the state word with no glyph), each with a version bump, and `spec/docs/spec_amendments_spec.rb` checks every row by its text, as its other examples do. The existing examples there pick the first row that contains "spec 045" or "spec 029" (`row_of_045`, `amendment_row`), so the new rows say "spec 046" and never repeat those two strings; each is a new row with the next higher version at the top of that spec's changelog.
- `spec/support/secrecy_routes.rb`: the `why` of the order routes says retreat orders, builds and disbands are orders; `GET /games/:public_id` and `MOUNT /cable` mention the third state and the game-over page. The route list itself is unchanged (no new route).

### 5.4 The secrecy sweeps (AC-6.6, FR-3)

`order_secrecy_spec.rb` and `spec/support/secrecy_routes.rb`'s sweep contexts gain two game fixtures: a game whose open phase is a retreat phase and one whose open phase is an adjustment phase, each with saved orders for the seats. The same invariance sweep runs over both: no page shows an order of the open phase to anyone but its seat (or the host inside a step-in), the results sweeps show the revealed phase's orders as before, and the status payload carries only the three states.

### 5.5 The changelog

`web/AGENTS.md` ("Releases", merged from #54) says each change is recorded under "Unreleased" in `web/CHANGELOG.md` in the pull request that makes it, and that no version heading is written by hand. One entry under "Added", in the file's own style, one entry per piece: "Retreats, builds and disbands (#46, #135, #144). Players order retreats, builds and disbands on their phones, the phase after each reveal comes from the rules engine, ownership changes at the end of a fall without a hand edit, and a solo victory ends the game with a Game over page. ..." and one under "Changed" for the results wording (a dislodged unit is no longer "settled by hand") and the reveal copy. The entry is committed before the dry run, because `bin/release --dry-run` refuses a dirty working tree; the dry run (and only a dry run) then shows the file still parses. `spec/release_tools/changelog_spec.rb` tests the parser on its own fixtures, not this file.

### 5.6 Final verification (the commands that prove each "Done when" item)

| Done when | Command |
|---|---|
| Retreat and adjustment phases played start to finish, no hand edits | `bundle exec rspec spec/models/phase_reveal_real_engine_spec.rb spec/requests/over_game_spec.rb spec/system/reveal_results_spec.rb` |
| #135 and #144 fully handled | the item tables of spec D2, each row pointing at a passing spec named in "Traceability" below |
| Full suite, system specs included | `cd web && bundle exec rspec` |
| The changelog entry parses | `cd web && bin/release --dry-run minor`, after the changelog commit (dry run only) |
| rubocop | `cd web && bin/rubocop` |
| brakeman | `cd web && bin/brakeman --no-pager` |
| bundler-audit | `cd web && bin/bundler-audit` |
| Boundary and secrecy specs | `bundle exec rspec spec/models/rules_engine_boundary_spec.rb spec/requests/order_secrecy_spec.rb spec/models/status_payload_secrecy_spec.rb spec/models/status_broadcast_scan_spec.rb` |
| The styleguide shows the new components | `bundle exec rspec spec/requests/styleguide_spec.rb spec/system/styleguide_layout_spec.rb` |

Then the implementation review (an Opus subagent, read-only), the session wrap, the push and the draft pull request.

---

## Traceability (stories to phases)

| Spec | Phase |
|---|---|
| Story 1 (AC-1.1 to AC-1.9) | 1 |
| Story 2 (AC-2.1 to AC-2.8) | 2 |
| Story 3 (AC-3.1 to AC-3.9) | 3 |
| Story 4 (AC-4.1 to AC-4.7) | 2 (retreat, the status state, the refusal), 3 (adjustment) |
| Story 5 (AC-5.1 to AC-5.5) | 2 and 3 (AC-5.1, 5.2), 3 (AC-5.3, 5.5), 4 (AC-5.4) |
| Story 6 (AC-6.1 to AC-6.7) | 2 (retreat rows, banner, notes), 3 (build rows), 5 (AC-6.6 sweep) |
| Story 7 (AC-7.1 to AC-7.7) | 1 (the stop, the winner), 4 (the pages and writers) |
| Story 8 (AC-8.1 to AC-8.4) | 5; AC-8.4 from 1 |
| D2 items | the rows of spec D2 name their stories |

## Risks

- **`Duties` in `seat_statuses` runs for seven powers on every status broadcast.** It makes one `adjustment_counts` call (`for_all`) and `legal_orders` only for retreat positions. If a profile ever matters, memoize on the phase; no spec depends on it.
- **A host who edits the board in a retreat phase** can leave a saved retreat that is no longer legal: unit edits clear orders (spec 027), so none survives.
- **Stored games in progress** hold only movement phases and a position the gem still reads; the first reveal after this ships follows the gem.
- **The spec and plan mention exact sentences;** if the plan review or the maintainer changes a word, the specs and the one place that holds it (`Seat::REASONS`, `Duties#reasons`, `result_note`) are the only edits.
