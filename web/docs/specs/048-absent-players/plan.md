# Plan 048: Handle absent players

**Spec:** `spec.md` v0.4.0 (Approved). **Branch:** `web/48-absent-players`. **Version:** 0.3.1 (after the second Opus plan review: 1 blocking and 8 non-blocking findings, all taken, on top of 0.2.0's nine and eight from the first; the blocking one is resolved by amending the boundary guard, at the coordinator's direction, not by a comment).

## Goal

Build decision #34 as the spec words it: a power nobody holds reads "Absent" in the status list; the reveal screen and the results say what civil disorder does in every phase type; the host can step into, and later reissue, a power nobody holds, and the table is told "Entered by the host." after the reveal; the host page carries the stand-in note; `.seat-status__absent` is built, in `/styleguide` and in the catalog.

No gem change: `RulesEngine.adjudicate` already does every default. Every phase below is test first (RSpec red, then green). Never two test runs at once in this worktree.

## The shape, in one paragraph

A power nobody holds gets a `Seat` row only when the host first steps into it: `token_digest` null, `held_since` null (the *unheld seat*). `held_since` is the time the seat first had a token (join, start, or a reissue of an unheld seat); it is what the results read to say who held a power at a reveal. Absence is never stored: `Phase#seat_statuses` and `#pending` read it live, and a new `Absence` reader (beside `PhaseResults`, which stays hash-only) reads it for a revealed phase from the seats, the submissions, the stored position and the stored result.

## Files

Create:

| File | One responsibility |
|---|---|
| `db/migrate/20261201130000_add_held_since_to_seats.rb` | Null token, `held_since`, backfill, check constraint |
| `app/models/absence.rb` | What a revealed phase says about each absent or host-entered power (D1, D2, D6, D8) |
| `app/helpers/absence_helper.rb` | The notes' words, and the groups with no rows (Words table) |
| `app/views/results/_absence_note.html.erb` | One note's markup |
| `app/views/hosts/_seat_row.html.erb` | One row of the host page's Seats list (replaces an inline block, to keep the edit to `hosts/show` small, as #47 also edits it) |
| `spec/models/seat_held_spec.rb`, `spec/models/game_step_in_spec.rb`, `spec/models/absence_spec.rb` | Model specs |
| `spec/requests/absent_status_spec.rb`, `absent_reveal_spec.rb`, `absent_results_spec.rb`, `absent_step_in_spec.rb`, `absent_host_page_spec.rb` | Request specs, by story |
| `spec/system/absent_players_spec.rb` | 360-pixel layout (AC-6.7); the media-tagged flow is added here when PR #163 has merged |

Change (each as a small named edit, because #47 edits several of these files):

`app/models/seat.rb` (`held?`, `held` scope), `app/models/game.rb` (`start!`, `take_seat!`, `seat_for`, `reissue_seat!`, new `step_in!`), `app/models/phase.rb` (`Status#absent`, `Pending#stepped_in`, `submitted_seat_ids`), `app/models/duties.rb` (`expected?`), `app/controllers/step_ins_controller.rb`, `app/controllers/reissues_controller.rb` (no logic change; views only), `app/views/step_ins/{show,_bar,_entry}.html.erb`, `app/views/reissues/show.html.erb`, `app/views/reveals/show.html.erb`, `app/views/shared/_seat_status.html.erb`, `app/views/results/{_section,_group}.html.erb`, `app/views/hosts/show.html.erb`, `app/views/styleguide/show.html.erb`, `app/assets/stylesheets/components.css`, `docs/design-system.md`, `CHANGELOG.md`, `spec/support/secrecy_routes.rb` (wording of five `why`s), and the amended specs listed in Phase 6.

## Phase 1: The held seat (Spec FR-2, FR-4; AC-1.5, AC-4.9, AC-4.13, AC-4.14)

**Test first** (`spec/models/seat_held_spec.rb`), all red until the migration and model exist:

```ruby
require "rails_helper"
require_relative "../support/rules_helpers"

RSpec.describe "Held seats" do
  include RulesHelpers

  let(:game) { Game.start!(power: "england").game }

  it "sets held_since when a seat is made by start! and by take_seat!" do
    expect(game.seats.find_by(power: "england").held_since).to be_within(5.seconds).of(Time.current)
    seat, = game.take_seat!("france")
    expect(seat).to be_held
    expect(seat.token_digest).to be_present
  end

  it "has an unheld seat with neither a token nor held_since, and the table's check constraint refuses one with only one" do
    seat = game.seats.create!(power: "turkey", token_digest: nil, held_since: nil)
    expect(seat).not_to be_held
    expect { game.seats.create!(power: "italy", token_digest: "x", held_since: nil) }.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "allows several unheld seats in one game (SQLite's unique index allows several nulls)" do
    game.seats.create!(power: "turkey"); game.seats.create!(power: "italy")
    expect(game.seats.where(token_digest: nil).count).to eq(2)
  end

  it "never matches a token to an unheld seat" do
    game.seats.create!(power: "turkey")
    expect(game.seat_for("")).to be_nil
    expect(game.seat_for(nil)).to be_nil
  end

  it "reissues an unheld seat: token, held_since, orders and submission of the open phase gone, a reissue row, one snapshot" do
    seat = game.seats.create!(power: "turkey")
    phase = game.open_phase
    seat.save_orders!(phase, { "ank" => json_of(rules_order(:hold, :turkey, :ank)) }, submit: true)
    expect(game).to receive(:broadcast_seat_status).once.and_call_original
    token = game.reissue_seat!(seat)
    seat.reload
    expect(seat).to be_held
    expect(Token.match?(token, seat.token_digest)).to be(true)
    expect(seat.orders_for(phase)).to be_empty
    expect(seat.submitted?(phase)).to be(false)
    expect(game.reissue_history.map(&:seat)).to eq([ seat ])
  end

  it "reissues a held seat as before: held_since unchanged, a snapshot only when a submission was removed (AC-4.14)" do
    seat, = game.take_seat!("france")
    first = seat.held_since
    expect(game).not_to receive(:broadcast_seat_status)
    game.reissue_seat!(seat)
    expect(seat.reload.held_since).to eq(first)
  end

  it "sends exactly one status snapshot after a join (AC-1.5)" do
    expect(game).to receive(:broadcast_seat_status).once
    game.take_seat!("france")
  end

  it "does not fail a join when the cable call fails (AC-1.5, spec 024 D7)" do
    allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise("down")
    expect { game.take_seat!("italy") }.not_to raise_error
  end

  it "keeps a stale check that works for an unheld seat: a save from the seat's own row passes, FR-2" do
    seat = game.seats.create!(power: "turkey")
    expect(seat.save_orders!(game.open_phase, { "ank" => json_of(rules_order(:hold, :turkey, :ank)) }).changed).to be(true)
  end

  it "lets the reveal carry out an unheld seat's saved orders, FR-2" do
    seat = game.seats.create!(power: "turkey")
    seat.save_orders!(game.open_phase, { "ank" => json_of(rules_order(:hold, :turkey, :ank)) }, submit: true)
    expect { game.open_phase.reveal! }.not_to raise_error
  end
end
```

The source scan (AC-4.13) goes in `spec/models/seat_write_scan_spec.rb`: `token_digest:` and `held_since` are assigned a value other than nil only in `game.rb` (`start!`, `take_seat!`, `reissue_seat!`) and the migration (`step_in!` makes an unheld seat with both nil; the scan extracts the bodies of `start!`, `take_seat!`, `reissue_seat!` and `step_in!` as `status_broadcast_scan_spec.rb` does, so a new method in `game.rb` cannot write a token and pass; it also asserts no `(token_digest|held_since):\s*nil` and no `update_column`/`update_all` on those columns outside `step_in!`'s `create!`, and no `\b(?:seats|Seat)\.(?:destroy|delete)` anywhere (a bare `delete` would match `cookies.delete`); the migration's raw `DELETE FROM seats` is in `db/`, which the scan does not read; the read `Seat.exists?(id: id, token_digest: token_digest)` at `seat.rb:66` is not a write, so the pattern matches an assignment in a `create!`/`update!`/`create`/`new` call and not an `exists?`/`where`); nothing calls `seats.destroy`/`Seat.destroy`/`delete` outside `dependent: :destroy` on `Game`. `spec/models/status_payload_secrecy_spec.rb:123` (`quiet.size` 5 becomes 6) and `spec/models/seat_status_broadcast_spec.rb:107` (`payloads.size` 2 becomes 3), because a join now sends a snapshot. `spec/models/game_spec.rb:98` (the join-code clash example) creates a seat with a digest and no `held_since`; it gains `held_since: Time.current`, because the check constraint would otherwise raise before the unique index does. The existing scan in `status_broadcast_scan_spec.rb` changes from `"app/models/game.rb" => 3` to `4` (the new `take_seat!` call) and gains an `include("broadcast_seat_status")` check on `def take_seat!`.

**Implementation.**

```ruby
# db/migrate/20261201130000_add_held_since_to_seats.rb
class AddHeldSinceToSeats < ActiveRecord::Migration[8.1]
  def up
    change_column_null :seats, :token_digest, true
    add_column :seats, :held_since, :datetime
    execute "UPDATE seats SET held_since = created_at" # every existing seat was joined or started when it was made
    add_check_constraint :seats, "(token_digest IS NULL) = (held_since IS NULL)", name: "seats_token_with_held_since"
  end

  def down
    remove_check_constraint :seats, name: "seats_token_with_held_since"
    unheld = "(SELECT id FROM seats WHERE token_digest IS NULL)" # an unheld seat has no token to keep; its dependents go first (foreign keys)
    %w[step_ins reissues saved_orders submissions].each { |table| execute "DELETE FROM #{table} WHERE seat_id IN #{unheld}" }
    execute "DELETE FROM seats WHERE token_digest IS NULL"
    remove_column :seats, :held_since
    change_column_null :seats, :token_digest, false
  end
end
```

(The `down` deletes the dependents first, by raw SQL, as the code above shows, because `step_in_boundary_spec.rb` scans `db/` and fails on the constants `StepIn` and `Reissue`. It runs only in development.)

```ruby
# app/models/seat.rb
scope :held, -> { where.not(held_since: nil) }
def held? = held_since.present? # an unheld seat has no token (spec 048 D1, D7)

# app/models/game.rb
game = create!(...); game.seats.create!(power: power, token_digest: Token.digest(seat_token), held_since: Time.current)  # start!
seats.create!(power: power, token_digest: Token.digest(token), held_since: Time.current)                                  # take_seat!
def seat_for(token) = seats.to_a.find { |seat| seat.held? && Token.match?(token, seat.token_digest) }

def reissue_seat!(seat)
  token = Token.generate
  became_held = !seat.held?
  withdrew = transaction do
    phase = phases.lock.find_by(revealed_at: nil) || raise(Over)
    seat.update!(token_digest: Token.digest(token), held_since: seat.held_since || Time.current)
    withdrawn = seat.clear_orders!(phase)
    Reissue.record!(phase: phase, seat: seat)
    withdrawn
  end
  broadcast_seat_status if withdrew || became_held
  token
end
```

`take_seat!` calls `broadcast_seat_status` after its transaction (inside the existing rescue that `broadcast_seat_status` already has; a cable failure cannot fail the join, spec 024 D7). `take_seat!`'s caller and tests that count broadcasts (`seat_status_broadcast_spec.rb`) are updated for the one new snapshot per join.

**Verify:** `bundle exec rspec spec/models/seat_held_spec.rb spec/models/seat_write_scan_spec.rb spec/models/status_broadcast_scan_spec.rb spec/models/game_spec.rb spec/models/seat_status_broadcast_spec.rb spec/requests/reissue_spec.rb`; then `bin/rails db:migrate` leaves `db/schema.rb` with the new column and the nullable digest, and `db:rollback` then `db:migrate` round-trips on a game with an unheld seat.

## Phase 2: The status list says "Absent" (Story 1; AC-6.1 to AC-6.3, D3, D10)

**Test first** (`spec/requests/absent_status_spec.rb` and `spec/helpers/seat_status_helper_spec.rb`):

```ruby
it "says Absent for an unheld power in a movement phase, with the glyph before the word, and Not submitted for a held one (AC-1.1)" do
  created = create_game(power: "england")
  created.game.take_seat!("france")
  created.session.get "/games/#{created.game.public_id}/host"
  rows = Nokogiri::HTML5(created.session.response.body).css(".seat-status__row").to_h { |row| [ row["data-power"], row ] }
  absent = rows["turkey"].at_css(".seat-status__state.seat-status__absent")
  expect(absent.text).to eq("Absent")
  expect(absent.at_css("svg.glyph--absent")).to be_present
  expect(rows["france"].at_css(".seat-status__state").text).to eq("Not submitted")
end
```

plus one example for AC-1.5's second half (a subscribed page: after a join the same request's row reads "Not submitted"), and one each for AC-1.2 (retreat and adjustment idle, "Nothing to do", no glyph), AC-1.3 (movement power with no units, unheld: "Absent"), AC-1.4 (host-submitted unheld seat reads "Submitted"), AC-1.6 (the channel payload and catch-up in `status_payload_secrecy_spec.rb`: the allowed words list gains "Absent"; `svg.glyph--absent` only on an "Absent" row; no digits), and a scan (AC-6.3) in `spec/views/glyph_partials_spec.rb`: the pattern `:absent\b|"absent"` (the partial holds the name in an array literal, so `glyph(:absent)` would never match) occurs in `app/{views,helpers}` only in `shared/_seat_status.html.erb` and `styleguide/`, and the partial does contain it.

**Existing specs this phase amends** (each is found by running the named file; the edit is stated):

| Spec | Edit |
|---|---|
| `spec/requests/glyph_pages_spec.rb:15` | spec 082's AC-4.3: the swept seat and host pages now draw `glyph--absent` for an unseated power; the check becomes "only on an Absent row" |
| `spec/views/glyph_partials_spec.rb` | one new example: the partial draws `absent` for a status with `absent: true`; its lines 82 and 106 are unchanged |
| `spec/requests/phase_pages_spec.rb:52`, `spec/channels/seat_status_subscription_spec.rb:34`, `spec/models/seat_status_broadcast_spec.rb:117` | rows of unseated powers read "Absent", not "Not submitted"; the expected counts change accordingly |
| `spec/requests/styleguide_spec.rb:222` | `contain_exactly` gains the fifth list (`sg-seat-status-absent`) |
| `spec/models/status_payload_secrecy_spec.rb:88,112` | the raw-markup regex and the class check accept `seat-status__state seat-status__absent`; `glyph_by_word` gains "Absent" with `absent` (the `quiet.size` 5 to 6 edit at line 123 and `seat_status_broadcast_spec.rb:107`'s `payloads.size` 2 to 3 are Phase 1's, because the extra snapshot comes from the join) |
| `spec/requests/seat_status_pages_spec.rb:48`, `spec/channels/seat_status_subscription_spec.rb:26` | France has no seat, so its row reads "Absent" |
| `spec/requests/styleguide_spec.rb:41,219-224` | the glyph count 26 becomes 33; 4 lists and ids become 5; `[7,7,7,7]` gains a 7; the "Nothing to do" check at line 224 points at `#sg-seat-status-idle`, not `lists.last` (now the Absent list) |
| `spec/models/phase_spec.rb:91` | `Phase::Pending.new` gets its `stepped_in` default (below) |
| `spec/requests/styleguide_spec.rb`, `spec/docs/design_system_spec.rb` | new examples: the Absent row with the glyph and class (AC-6.1); the catalog row says `#48` and "built" (AC-6.2) |

**Implementation.**

```ruby
# app/models/phase.rb
Status = Data.define(:power, :submitted, :idle, :absent) do
  def initialize(power:, submitted:, idle: false, absent: false) = super
end
Pending = Data.define(:power, :seated, :stepped_in) do
  def initialize(power:, seated:, stepped_in: false) = super
end

def submitted_seat_ids = submissions.pluck(:seat_id).to_set # the one reader of submissions outside Seat (status_broadcast_scan_spec)

def seat_statuses
  seats = game.seats.index_by(&:power)
  done = submitted_seat_ids
  duties = Duties.for_all(position)
  RulesEngine.powers.map do |power|
    id = power.id.to_s
    seat = seats[id]
    submitted = !seat.nil? && done.include?(seat.id)
    idle = duties.fetch(id).idle?
    Status.new(power: id, submitted: submitted, idle: idle, absent: !idle && !submitted && !seat&.held?)
  end
end

def pending
  seats = game.seats.index_by(&:power)
  done = submitted_seat_ids
  duties = Duties.for_all(position)
  RulesEngine.powers.filter_map do |power|
    id = power.id.to_s
    seat = seats[id]
    next if duties.fetch(id).idle?
    next if seat && done.include?(seat.id)

    Pending.new(power: id, seated: !!seat&.held?, stepped_in: !!seat && seat.step_in_times(self).any?)
  end
end
```

(`Phase` does not name `StepIn`, which `step_in_boundary_spec.rb` forbids; it asks the seat, which already has `step_in_times`.)

```erb
<%# app/views/shared/_seat_status.html.erb: one more branch, in the order of D3 %>
<% word, glyph_name = if status.idle then [ "Nothing to do", nil ]
                      elsif status.submitted then [ "Submitted", :submitted ]
                      elsif status.absent then [ "Absent", :absent ]
                      else [ "Not submitted", :not_submitted ] end -%>
<li class="seat-status__row" data-power="<%= status.power %>"><%= power_badge(status.power) %> <span class="seat-status__state<%= " seat-status__absent" if status.absent %>"><%= glyph(glyph_name) if glyph_name %><%= word %></span></li>
```

`/styleguide` adds `seat_status(sample_powers.map { |p| Phase::Status.new(power: p, submitted: false, absent: %w[russia turkey].include?(p)) }, id: "sg-seat-status-absent")` after the idle sample. `components.css` is **not** edited in this phase: the stylesheets total 32,754 bytes against the 32 KB cap (`stylesheet_rules_spec.rb:84`), so the class is markup only, which D10 allows. After #161 merges (34 KB cap), and only then, Phase 8 re-measures and adds this one rule after `.seat-status__state` if there is room:

```css
  .seat-status__absent { color: var(--color-text-muted); }
```

The partial's header comment ("chosen by the submitted flag alone") is rewritten to say the order of D3, in words that avoid "saved orders" and "orders_for" (`status_broadcast_scan_spec.rb:96-107` reads that file whole, comments included). `docs/design-system.md`: the "Absent seat state" row moves from "1.0 screens" to the built catalog ("#48 (built)", description of the four-state order of D3), the `absent` glyph row says where it is drawn, the Seat status row says four states. `spec/docs/design_system_spec.rb` and `spec/styles/stylesheet_rules_spec.rb` are run and amended only where they list the catalog.

**Verify:** `bundle exec rspec spec/requests/absent_status_spec.rb spec/helpers spec/models/phase_spec.rb spec/models/status_payload_secrecy_spec.rb spec/models/seat_status_broadcast_spec.rb spec/channels spec/views spec/assets spec/styles spec/docs spec/requests/styleguide_spec.rb spec/requests/seat_status_pages_spec.rb spec/requests/glyph_pages_spec.rb spec/requests/phase_pages_spec.rb`.

## Phase 3: Step in, reissue and the host page (Stories 4 and 5; D7, D9)

**Test first** (`spec/models/game_step_in_spec.rb`, `spec/requests/absent_step_in_spec.rb`, `spec/requests/absent_host_page_spec.rb`). The model spec drives `Game#step_in!` through its four cases and the race:

```ruby
require "rails_helper"

RSpec.describe "Game#step_in!" do
  let(:game) { Game.start!(power: "england").game }
  let(:phase) { game.open_phase }

  it "makes an unheld seat and a step-in row for a power with no seat, given the marker (AC-4.3)" do
    entry = game.step_in!(phase, "france", unheld: true)
    expect(entry.status).to eq(:recorded)
    expect(entry.row.seat).not_to be_held
    expect(game.seats.where(power: "france").count).to eq(1)
  end

  it "uses the same seat on a second step-in (AC-4.4)" do
    2.times { game.step_in!(phase, "france", unheld: true) }
    expect([ game.seats.where(power: "france").count, game.step_in_history.size ]).to eq([ 1, 2 ])
  end

  it "finds the seat another request made first when its insert hits the unique index (AC-4.4)" do
    game.seats.create!(power: "france")                  # the other request's seat is already there
    calls = 0
    allow(game.seats).to receive(:find_by).and_wrap_original do |original, *args|
      calls += 1
      calls == 1 ? nil : original.call(*args)            # our lookup, made just before the other request's insert, saw nothing
    end
    expect(game.step_in!(phase, "france", unheld: true).status).to eq(:recorded)   # the insert raised RecordNotUnique, the retry found the seat
    expect(game.seats.where(power: "france").count).to eq(1)
  end

  it "writes nothing when a joiner took the seat first and the marker says the host read the unheld words (AC-4.5)" do
    game.take_seat!("france")
    expect(game.step_in!(phase, "france", unheld: true).status).to eq(:taken)
    expect(game.step_in_history).to be_empty
  end

  it "writes nothing when the marker is missing for an unheld seat or no seat (AC-4.5)" do
    expect(game.step_in!(phase, "france", unheld: false).status).to eq(:unheld_form)
    expect(game.seats.where(power: "france")).to be_empty
  end

  it "steps into a held seat without the marker exactly as spec 026 does (AC-4.10)" do
    game.take_seat!("france")
    expect(game.step_in!(phase, "france", unheld: false).status).to eq(:recorded)
  end
end
```

The request specs cover: the host page's step-in list with the unheld row (AC-4.1) and its intro; the confirmation page (GET writes nothing; unheld text; the joining sentence only with joining open and no seat yet; the hidden `unheld=1`; the same buttons) (AC-4.2); the full flow to the orders page and the bar words (AC-4.3); join refusals for a power with an unheld seat (AC-4.6); the host submitting, the "Submitted" row and the history row (AC-4.7); reissue of an unheld seat through the pages (AC-4.9, with its own confirmation copy); the enumerated sign-in attempts (AC-4.11); the own-power, bad-power, revealed and over answers (AC-4.12); the Seats list rows in an open phase and an over game (AC-5.2, AC-5.3) and the stand-in note (AC-5.1).

**Implementation.**

```ruby
# app/models/game.rb
StepInEntry = Data.define(:status, :row) # :recorded, :taken (a joiner won), :unheld_form (no marker for an unheld power)

# The host's confirmed step-in (spec 048 D7, D8). Looked up inside the transaction, so a join cannot slip in between.
def step_in!(phase, power, unheld:)
  tries = 0
  begin
    transaction(requires_new: true) do
      seat = seats.find_by(power: power)
      next StepInEntry.new(:taken, nil) if seat&.held? && unheld
      next StepInEntry.new(:unheld_form, nil) if !seat&.held? && !unheld

      seat ||= seats.create!(power: power, token_digest: nil, held_since: nil)
      StepInEntry.new(:recorded, StepIn.record!(phase: phase, seat: seat))
    end
  rescue ActiveRecord::RecordNotUnique
    retry if (tries += 1) < 2
    raise
  end
end
```

```ruby
# app/controllers/step_ins_controller.rb
before_action :find_power_and_seat, only: %i[show create]

def create
  entry = @game.step_in!(@phase, @power, unheld: params[:unheld] == "1")
  case entry.status
  when :recorded
    remember_step_in(@game, entry.row)
    redirect_to game_step_in_orders_path(@game.public_id, @power, @phase.number), status: :see_other
  when :taken
    flash[:banner] = { "kind" => "info", "text" => "Someone took that seat. Confirm again." }
    redirect_to game_step_in_path(@game.public_id, @power, @phase.number), status: :see_other
  else
    redirect_to game_step_in_path(@game.public_id, @power, @phase.number), status: :see_other
  end
end

# A power the game's map has that is not the host's own. A seat may not exist yet (an unheld power); anything else is the stranger response (AC-4.12).
def find_power_and_seat
  @power = params[:power].to_s
  return stranger!(@game) unless RulesEngine.powers.any? { |power| power.id.to_s == @power }

  @seat = @game.seats.find_by(power: @power)
  stranger!(@game) if @seat && @seat == @game.host_seat
end
```

Once `Game#step_in!` writes the `StepIn` row, this controller no longer names the constant, and no comment is added to make a text scan pass: `spec/models/step_in_boundary_spec.rb`'s `include(...)` guard (line 14) is amended to require `app/models/step_in.rb`, `app/models/game.rb` and `app/controllers/concerns/game_access.rb`, with `step_ins_controller.rb` still allowed (the `allowed` list) and no longer required, and spec 026's AC-8.6 gets an amendment row (Phase 6) saying the same. `find_phase_or_redirect` (the before_action that runs after `find_power_and_seat`) builds its "already revealed" redirect from `@power`, not `@seat.power` (`step_ins_controller.rb:38`), so a revealed phase and a power with no seat is the redirect and not an error; AC-4.12 has an example for it. The `show` view and its `confirm` form use `@power` and `@seat&.held?`; the unheld form adds `hidden_field_tag :unheld, "1"` through a new `locals` entry `hidden:` in `shared/_confirm` (a backward-compatible addition: `hidden = local_assigns.fetch(:hidden, {})` and `button_to ..., params: hidden`; the style guide's use passes nothing). Copy is exactly the Words table: `step_ins/show` branches on `@seat&.held?`, the bar on `step_in.seat.held?`, `_entry` lists the host's non-own powers (all six, held ones as today) with `nobody holds it` for the others and its unheld intro when it has one. `reissues/show` branches on `@seat.held?` for its text; `ReissuesController` is unchanged (`find_seat` finds any seat; a power with no seat is the stranger response).

`hosts/show.html.erb` replaces the seat `<li>` block with `render partial: "hosts/seat_row", locals: { id:, seat: @seats[id], game: @game, over: @over }` and adds, after the Seats list and before the step-in entry, the stand-in note (not in an over game):

```erb
<%# hosts/_seat_row.html.erb %>
<% held = seat&.held? %>
<li>
  <% if held && !over %><%= link_to safe_join([ power_badge(id), tag.span("Reissue seat") ]), game_reissue_path(game.public_id, id), class: "list__row" %>
  <% elsif held %><div class="list__row"><%= power_badge(id) %> <span>Seated</span></div>
  <% elsif seat && !over %><%= link_to safe_join([ power_badge(id), tag.span("Nobody holds this seat") ]), game_reissue_path(game.public_id, id), class: "list__row" %>
  <% else %><div class="list__row"><%= power_badge(id) %> <span><%= seat.nil? && game.open? ? "Open" : "Nobody holds this seat" %></span></div>
  <% end %>
</li>
```

Amended existing specs in this phase: `spec/requests/step_in_reissue_spec.rb:164-180` (the list's rows are exact, and there is now a list when only the host holds a seat), `step_in_spec.rb` and `step_in_confirm_spec.rb` (an unheld power is no longer the stranger response), `host_spec.rb` (the step-in list now has the unheld rows; the Seats list's "Open" count at line 222 is unchanged while joining is open), `spec/system/step_in_screens_spec.rb` (the rows). `reissue_spec.rb`'s "Open" counts need no change.

**Verify:** `bundle exec rspec spec/models/game_step_in_spec.rb spec/requests/absent_step_in_spec.rb spec/requests/absent_host_page_spec.rb spec/requests/step_in*_spec.rb spec/requests/reissue*_spec.rb spec/requests/host*_spec.rb spec/requests/joining_spec.rb spec/models/step_in_boundary_spec.rb spec/requests/order_secrecy_spec.rb`.

## Phase 4: The reveal screen (Story 2; D5)

**Test first** (`spec/requests/absent_reveal_spec.rb`, plus the amended `reveal_spec.rb` where it says "no one has joined"). For each of a movement, a retreat and an adjustment phase (built with `rules_position` and `phase.update!(position:)` as `retreat_phase_pages_spec.rb` does), a game with France held and not submitted and Turkey unheld:

```ruby
expect(rows).to include("Absent: nobody holds it")   # Turkey
expect(rows).to include("Not submitted")              # France
expect(page.text).to include("A power that sends nothing is in civil disorder: the rules' defaults apply to it.")
expect(page.text).to include(closing)                  # per phase type, the exact string unordered_closing returns
```

AC-2.4 (the two untouched sentences, no new sentence), AC-2.5 (`(the host stepped in)` only with a step-in), AC-2.6 (stranger and over-game answers unchanged).

**Implementation.** `reveals/show.html.erb`: the row text becomes `entry.seated ? "Not submitted" : "Absent: nobody holds it#{' (the host stepped in)' if entry.stepped_in}"` in the existing `list__row`, and the closing `<p>` is preceded by the one new sentence:

```erb
<li><div class="list__row"><%= power_badge(entry.power) %> <span class="text-muted"><%= entry.seated ? "Not submitted" : "Absent: nobody holds it#{" (the host stepped in)" if entry.stepped_in}" %></span></div></li>
...
<p>A power that sends nothing is in civil disorder: the rules' defaults apply to it.</p>
<p><%= unordered_closing(@phase.position.phase) %></p>
```

Amended: `spec/requests/retreat_phase_pages_spec.rb:145` and `adjustment_phase_pages_spec.rb:247` (a held row's text is "England Not submitted", not "England"), and `reveal_spec.rb:29,30,77` ("no one has joined" is "Absent: nobody holds it").

**Verify:** `bundle exec rspec spec/requests/absent_reveal_spec.rb spec/requests/retreat_phase_pages_spec.rb spec/requests/adjustment_phase_pages_spec.rb spec/requests/reveal_spec.rb spec/requests/reveal_post_spec.rb spec/helpers/order_label_helper_spec.rb`.

## Phase 5: The results (Story 3; D1, D2, D6, D8)

**Test first** (`spec/models/absence_spec.rb`, then `spec/requests/absent_results_spec.rb`). The model spec builds revealed phases of each type with the real engine (`spec/support/results_fixtures.rb`, `phase_reveal_real_engine_spec.rb` show how) and asserts `Absence#notes`:

```ruby
it "notes an unheld power's held units in a movement phase, and not a held seat that submitted with no orders (AC-3.1, AC-3.6)" do
  game = Game.start!(power: "england").game
  france, = game.take_seat!("france")
  phase = game.open_phase
  france.save_orders!(phase, {}, submit: true)
  game.open_phase.reveal!
  notes = Absence.new(phase.reload).notes
  expect(notes["turkey"].kind).to eq(:nobody)
  expect(notes["turkey"].defaults).to eq(:held)
  expect(notes).not_to have_key("france")
end
```

Examples, one per AC: held seat with no submission or order (`:silent`, AC-3.2); retreat (`:disbanded`, AC-3.3); adjustment owed 2 builds (`:builds`, 2) and 1 build, and owed 2 disbands (`:disbands`, 2) (AC-3.4, AC-3.5); saved-not-submitted and not-expected powers have no note (AC-3.7); a power taken after the reveal still `:nobody`, by join and by reissue (AC-3.8); the stored `adjudication` replaced with a hash (`phase.update_columns`) changes the notes (AC-3.9); a host-entered unheld power is `:host`, including part-ordered, submitted-with-nothing, and after a later reissue (AC-4.8, AC-3.11); nothing absent gives `{}` (AC-3.10). The request spec checks the words on `/games/:id/phases/:n/results` (seat), `/games/:id/host/phases/:n/results` (host), and the seat and host pages' latest results; and AC-3.10 compares a no-absence page's markup with the same page before this change (the page rendered with `Absence#notes` stubbed to `{}` against the page rendered for real, in a game where every power is held and submitted: the two bodies are equal).

**Implementation.**

```ruby
# app/models/absence.rb
# What a revealed phase says about civil disorder and the host (spec 048 D1, D2, D6, D8). It is read when a page is drawn from the stored
# position and result, the seats and who submitted; nothing about absence is stored. PhaseResults stays hash-only (spec 025 FR-1).
class Absence
  Note = Data.define(:power, :kind, :defaults, :count) # kind :nobody, :silent or :host; defaults :held, :disbanded, :builds or :disbands

  def initialize(phase)
    raise ArgumentError, "absence is read for a revealed phase" if phase.open?

    @phase = phase
  end

  def note_for(power) = notes[power.to_s]
  def notes = @notes ||= build

  private

  def build
    duties = Duties.for_all(@phase.position)
    seats = @phase.game.seats.index_by(&:power)
    done = @phase.submitted_seat_ids
    sent = @phase.adjudication.to_h["outcomes"].select { |outcome| outcome["submitted"] }.to_set { |outcome| outcome.dig("order", "power") }
    RulesEngine.powers.each_with_object({}) do |power, notes|
      id = power.id.to_s
      seat = seats[id]
      held = seat&.held_since.present? && seat.held_since <= @phase.revealed_at
      ordered = (seat && done.include?(seat.id)) || sent.include?(id)
      if ordered
        notes[id] = Note.new(id, :host, nil, nil) unless held
      elsif duties.fetch(id).expected?
        notes[id] = default_note(id, held ? :silent : :nobody, duties.fetch(id))
      end
    end
  end

  def default_note(id, kind, duties)
    case duties.kind
    when :movement then Note.new(id, kind, :held, nil)
    when :retreat then Note.new(id, kind, :disbanded, nil)
    else duties.builds_due.positive? ? Note.new(id, kind, :builds, duties.builds_due) : Note.new(id, kind, :disbands, duties.disbands_due)
    end
  end
end

# app/models/duties.rb, above `private`: a power the results can say was in civil disorder (spec 048 D1): a movement power needs a unit.
def expected? = kind == :movement ? own_units.any? : something_to_order?
```

`app/helpers/absence_helper.rb`:

```ruby
module AbsenceHelper
  def absence_for(results) = (@absences ||= {})[results.phase.id] ||= Absence.new(results.phase)

  # The note's sentences, exactly the Words table of spec 048.
  def absence_sentences(note)
    return [ "Entered by the host." ] if note.kind == :host

    who = note.kind == :nobody ? "Nobody held #{power_name(note.power)}." : "#{power_name(note.power)} sent no orders."
    what = case note.defaults
           when :held then "its units held."
           when :disbanded then "its dislodged units were disbanded."
           when :builds then "it was owed #{note.count == 1 ? '1 build' : "#{note.count} builds"}, and none were made."
           else "it owed #{note.count == 1 ? '1 disband' : "#{note.count} disbands"}, and the engine chose which units to remove."
           end
    [ who, "Civil disorder: #{what}" ]
  end

  # The groups a results section draws: those with rows, and an empty group for a power with a note and no rows (an absent power owed
  # builds). Gem order throughout; in the host's reading view the groups that hold a dislodged unit come first, the rest keeping that order.
  def groups_with_notes(results, absence, reading:)
    ids = RulesEngine.powers.map { |power| power.id.to_s }
    by_power = (reading ? results.reading_groups : results.groups).index_by(&:power)
    all = ids.filter_map { |id| by_power[id] || (PhaseResults::Group.new(power: id, rows: []) if absence.note_for(id)) }
    reading ? all.each_with_index.sort_by { |group, index| [ group.dislodged? ? 0 : 1, index ] }.map(&:first) : all
  end
end
```

`results/_group` reads `local_assigns[:note]` (the style guide renders the group without it). `results/_section.html.erb` swaps its group loop for `groups_with_notes(results, absence_for(results), reading: kind == :host)` and passes `note: absence_for(results).note_for(group.power)` to `results/_group`, which draws `render "results/absence_note", note: note if note` before the rows (a `<p class="text-muted">` per sentence in one wrapper, words only). `results_boundary_spec.rb` still passes (the new files are not in its list and name no saved order). `status_broadcast_scan_spec.rb` still passes because `Absence` reaches submissions only through `Phase#submitted_seat_ids`, and neither its code nor its comments use the word (that scan reads comments too).

**Hand-written results in existing specs.** `revealed_phase_with` (in `spec/support/results_fixtures.rb`) stores outcomes for only some powers over a full starting position, so the other powers would now be "expected" with no submitted outcome and draw an empty group with a note, breaking `host_results_spec.rb:40,44,56`, `spec/views/results_partials_spec.rb:108-110` and any group count. The helper gains `seated: true` (the default): for every power it uses `game.seats.find_by(power: power) || game.take_seat!(power).first` (as `reveal_position!` at `results_fixtures.rb:50` does, because the host's seat exists, several examples take France with `let!`, and a plain loop would raise `SeatTaken`; joining must be open, which no caller contradicts) and submits it with `seat.save_orders!(phase, {}, submit: true)` before the reveal is stored, so no power is absent unless an example asks for it with `seated: false`. Examples that want an absent power say so.

**Verify:** `bundle exec rspec spec/models/absence_spec.rb spec/views spec/requests/absent_results_spec.rb spec/requests/results_spec.rb spec/requests/host_results_spec.rb spec/requests/real_results_spec.rb spec/models/results_boundary_spec.rb spec/models/phase_results_spec.rb spec/requests/over_game_spec.rb`.

## Phase 6: Secrecy classification, spec amendments, documents (AC-6.2, AC-6.4 to AC-6.6, AC-6.8)

**Test first:** extend `spec/docs/spec_amendments_spec.rb` with one example per amended spec (021, 022, 024, 025, 026, 046, 082), each finding its changelog row by the text "spec 048" and checking the AC ids it names (spec 026's row names AC-8.6), as the existing examples do; add an example that `web/CHANGELOG.md`'s Unreleased section names `#48`. Run the secrecy and boundary specs first to see them stay green, then edit only wording.

**Implementation.** Each amended spec gets a version bump and one changelog row naming spec 048 and what it changed (026 also: AC-8.6's required writers of the `StepIn` row are the model, `Game` and `game_access.rb`, the controller allowed but not required; 021: the seat's token is nullable and has `held_since`; 022: the reveal's "no one has joined" row is "Absent: nobody holds it", AC-1.2 and AC-4.13; 024: the status list has an "Absent" state and a join sends a snapshot; 025: the results carry a note per absent or host-entered power; 026: a step-in into a power nobody holds, AC-1.5, the stranger-response row; 046: AC-5.1 and Known limits; 082: AC-4.3 and AC-5.5, `absent` is drawn by the seat status). `spec/support/secrecy_routes.rb` changes the `why` text only of the pages Phase 2 to 5 change (the seat page and the host page, whose status list now has four states; `MOUNT /cable`'s status stream, likewise; the reveal page, the step-in confirmation and the reissue confirmation; the two results pages) to say what they now show; no key is added, because there is no new route (AC-6.5). `CHANGELOG.md` gets an "Added" entry "Absent players (#48)" and a "Changed" line for the reveal and results, in their own lines, which touch no other Unreleased entry.

**Verify:** `bundle exec rspec spec/docs spec/requests/order_secrecy_spec.rb spec/requests/resume_secrecy_spec.rb spec/models/status_payload_secrecy_spec.rb spec/models/rules_engine_boundary_spec.rb spec/release_tools`.

## Phase 7: Phone-width layout and PR media (AC-6.7)

`spec/system/absent_players_spec.rb` (red first, driven through `with_viewport(360)`): create a game, take two seats, close joining, step into Turkey, and assert no sideways scroll and a 44-pixel tap target for: the host page's Seats list and step-in list and the stand-in note, the status list with an "Absent" row, the reveal screen with both row kinds, and the results with a note and an "Entered by the host." group (the page is reached through a real reveal, so the notes are the real engine's). Existing system specs that list step-in rows (`step_in_screens_spec.rb`, `styleguide_layout_spec.rb`) are updated for the new rows.

When the coordinator says PR #163 (the capture helper and `bin/pr-media`) has merged: merge `main`, tag a `media: true` example in this file that walks the three flows (the status list turning "Absent", a step-in into a power nobody holds ending on "Entered by the host." in the results, and the reveal screen's two kinds), run `MEDIA=1 bundle exec rspec spec/system/absent_players_spec.rb`, publish with `bin/pr-media <N>`, and paste the snippet into the PR body before `gh pr ready`. If #163 has not merged when everything else is done, say so in `worker_done`.

## Phase 8: Whole-suite verification

In `web/`: `bundle exec rspec` (system specs included), `bundle exec rubocop`, `bundle exec brakeman`, `bundle exec bundler-audit check --update`; the stylesheet total against the cap at that moment (`spec/styles/stylesheet_rules_spec.rb`): the plan ships markup only, and adds the one `.seat-status__absent` rule only once #161 (34 KB) is in `main` and merged here and the total leaves room. Then the implementation review (Opus, read-only) before the PR is marked ready, `sdd-superpowers:sdd-review` against the spec, and the session wrap.

## Spec coverage

| Spec | Phase |
|---|---|
| Story 1 (AC-1.1 to AC-1.6), D3, D4, D10 | 2 (AC-1.5: 1) |
| Story 2 (AC-2.1 to AC-2.6), D5 | 4 |
| Story 3 (AC-3.1 to AC-3.11), D1, D2, D6, D13 | 5 |
| Story 4 (AC-4.1 to AC-4.14), D7, D8, the unheld seat | 1 (4.9 model, 4.13, 4.14), 3 (the rest) |
| Story 5 (AC-5.1 to AC-5.3), D9 | 3 |
| Story 6 (AC-6.1 to AC-6.8) | 2, 6, 7, 8 |
| FR-1 | 2, 5 (`Phase#seat_statuses`, `Absence`); FR-2 | 1, 3; FR-3 | 3; FR-4 | 1; FR-5 | 3 to 5 (Words) |

## Self-review

- **Gates.** Simplicity: one new model (`Absence`), one helper, three small partials/edits; no gem change; no new route. Anti-abstraction: no wrapper over `Seat`; `Game#step_in!` is the one place the first-step-in race lives. Integration-first: Phase 1 puts the migration, the model and the scans in before any page uses them.
- **Type consistency.** `Status(power, submitted, idle, absent)`, `Pending(power, seated, stepped_in)`, `StepInEntry(status, row)`, `Absence::Note(power, kind, defaults, count)`, `Duties#expected?`, `Phase#submitted_seat_ids`, `Seat#held?`, `Game#step_in!(phase, power, unheld:)` are used with these names in every phase.
- **Risks.** (1) #47 edits `hosts/show`, `results/_section`, `phase.rb`, `game.rb`, `phase_results.rb`, `design-system.md`, `CHANGELOG.md`, `secrecy_routes.rb`: every edit here is a small named addition or a one-line swap; whichever merges second merges main. (2) The stylesheet cap: the CSS rule is optional (D10). (3) `step_in_boundary_spec` and `status_broadcast_scan_spec` scans constrain where `StepIn` and `submissions` may be named; Phase 2 and 5 are written around them (`Seat#step_in_times`, `Phase#submitted_seat_ids`). (4) The migration's `down` deletes unheld seats and their dependents; development only.
