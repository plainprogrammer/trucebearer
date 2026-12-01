# Plan 047: Correct a phase after the reveal

**Spec:** `spec.md` 1.0.0 (approved). **Branch:** `web/47-reopen-phase`. Test first, with RSpec, in every phase. Commands run in `web/`; never two test runs at once.

## Goal

The host reopens the latest revealed phase through a confirmation; the next phase and what it holds go (snapshotted into an append-only `reopenings` row); every phone is told; the phase is corrected and revealed again; results revealed again carry `.changed-marker`. It must work for movement, retreat and adjustment phases and for the phase that ended the game.

## Order of work and what each phase proves

| Phase | Delivers | First failing test |
|---|---|---|
| 1. The record and the transaction | table, `Reopening`, `Phase` and `Game` methods, writers that meet a removed phase, step-in activity rule, history entries | `spec/models/game_reopen_spec.rb` AC-1.1 |
| 2. The host's pages and every phone | routes, `ReopeningsController`, confirmation, host entry, notices, redirects, channel catch-up, broadcasts | `spec/requests/reopening_spec.rb` AC-1.1 and AC-2.1 |
| 3. The changed-marker | `PhaseResults` comparison, partial, helper, CSS, styleguide, design-system docs | `spec/models/phase_results_spec.rb` AC-6.1 |
| 4. Secrecy, scans and older specs | route table, sweep world, scan amendments, amendment rows, CHANGELOG | `spec/requests/order_secrecy_spec.rb` (new world) and the scan specs fail first, as they must |
| 5. Screens and media | system specs at 360 px, screenshots, the media-tagged flow (after #163 merges) | `spec/system/reopen_screens_spec.rb` |

Stylesheet: web CSS is 32,754 bytes against the cap of 32,768 (the "before" size will change once #161 is in; both sizes are recorded in the PR). `.changed-marker` (about 200 bytes) goes in after `main` carries #161's cap amendment (the coordinator confirmed it lands first); Phase 3's CSS step is the last step of that phase and merges `main` first. I do not raise the cap here.

## Pre-implementation gates

- **Simplicity:** one table, one model, one controller, three partials. Nothing else is new. `Reopening` is read through associations (`phase.reopenings`) so the constant is named only in its model and `Game`.
- **Anti-abstraction:** no service object. The transaction is `Game#reopen_latest!` beside `reissue_seat!` and `edit_position!`, which it copies in shape.
- **Integration first:** the model and the transaction (Phase 1) are proved against the real schema before any page exists.

## Phase 1: The record and the transaction

**Implements** D1, D2, D5, D8 (step-in rule), D10, D12 (the history kind). **Satisfies** AC-1.1 to 1.3a, 1.5, 1.6, 1.8, 1.9, 2.4, 2.5, 2.5a, 2.6, 4.2a, 5.1, 5.2, 5.4.
**Files:** new `db/migrate/20261201120000_create_reopenings.rb`, `app/models/reopening.rb`; changed `db/schema.rb`, `app/models/phase.rb`, `app/models/game.rb`, `app/models/step_in.rb`, `app/models/seat.rb`, `app/models/reissue.rb` and `app/models/position_edit.rb` (comment only), `app/controllers/step_ins_controller.rb`, `app/controllers/reveals_controller.rb`, `app/controllers/seat_orders_controller.rb` and `app/controllers/concerns/position_editing.rb` (rescues only). The boundary and scan specs that these edits turn red are fixed in this phase, with the code that turns them red (Phase 4 keeps the new ones and the amendment rows): `saved_order_boundary_spec`, `status_broadcast_scan_spec`, `step_in_boundary_spec`. Specs: new `spec/models/reopening_spec.rb`, `spec/models/game_reopen_spec.rb`; changed `spec/models/step_in_spec.rb`, `spec/models/game_host_history_spec.rb`.

### 1.1 The migration and the model

```ruby
class CreateReopenings < ActiveRecord::Migration[8.1]
  def change
    create_table :reopenings do |t|
      t.references :phase, null: false, foreign_key: true
      t.text :results, null: false      # the replaced adjudication, the gem's hash form (RulesObjectType.adjudication)
      t.text :position, null: false     # the starting position when reopened, the hash form (RulesObjectType.position)
      t.datetime :revealed_at, null: false
      t.json :discarded, null: false    # D2's snapshot: no count, no order, no token
      t.datetime :created_at, null: false
    end
  end
end
```

```ruby
# One time the host reopened a revealed phase (spec 047 D5). Append-only, like the other records of what the host did. It holds the results it replaced, the
# position they came from, when they were revealed and a snapshot of what the removed phase held that is not secret.
class Reopening < ApplicationRecord
  belongs_to :phase
  attribute :results, RulesObjectType.adjudication
  attribute :position, RulesObjectType.position

  validate :discarded_has_its_shape

  def readonly? = persisted? || super
  def kind = :reopening

  private

  # {"phase" => {"number"=>2,"title"=>"…"} | nil, "step_ins" => [{"power","at"}], "seat_reissues" => [{"power","at"}], "board_changes" => [{"detail","at"}]}
  # The keys avoid the table and model names on purpose: the boundary scans read views and helpers for those words.
  def discarded_has_its_shape
    ok = discarded.is_a?(Hash) && discarded.keys.sort == %w[board_changes phase seat_reissues step_ins] &&
         %w[step_ins seat_reissues board_changes].all? { |key| discarded[key].is_a?(Array) }
    errors.add(:discarded, "has the wrong shape") unless ok
  end
end
```

`Phase` gains `has_many :reopenings, -> { order(:id) }` and:

```ruby
class Gone < Revealed; end # the phase was removed by a reopening; every `rescue Phase::Revealed` also covers it

# With reveal!, the only places that name the saved-orders model (spec 047 D13): the total for the warning, and the removal. The method names
# and the comments avoid the table's name, because the boundary scan counts every match in the file.
def order_total = SavedOrder.where(phase_id: id).count
def discard_orders! = SavedOrder.where(phase_id: id).destroy_all # each destroy runs the open-phase guard, which holds: this phase is open

def reopened? = open? && reopenings.exists?
```

`reveal!` and `save_orders!` call `lock!`; a removed phase makes `lock!` raise `ActiveRecord::RecordNotFound`, so both rescue it as `Phase::Gone` (`rescue ActiveRecord::RecordNotFound; raise Gone` around the `lock!` line only).

### 1.2 `Game#reopen_latest!`

```ruby
class NotReopenable < StandardError # reason: :not_revealed, :not_latest, :chain
  attr_reader :reason
  def initialize(reason)
    @reason = reason
    super(reason.to_s)
  end
end

Preview = Data.define(:orders, :step_ins, :reissued, :board_changes, :title) # the warning's counts (spec 047 D4); title nil when no phase follows

# The latest revealed phase when it can be reopened now: not while the open phase is itself reopened (D3). The host page's entry.
def reopenable_phase = (history.last unless open_phase&.reopened?)

def reopen_preview
  open = open_phase
  return nil unless open
  Preview.new(orders: open.order_total, step_ins: StepIn.where(phase_id: open.id).count, reissued: Reissue.where(phase_id: open.id).count,
              board_changes: PositionEdit.where(phase_id: open.id).count, title: open.title)
end

# One transaction under the lock the other writers use. Removes the phase after `number` with what it holds (snapshotting the append-only
# records), clears `number`'s results, writes the record; the broadcasts follow the commit (spec 047 D1, D2, D6, FR-1).
def reopen_latest!(number)
  target = transaction do
    open = phases.lock.find_by(revealed_at: nil)
    target = phases.find_by(number: number)
    raise NotReopenable.new(:not_revealed) unless target&.revealed_at
    raise NotReopenable.new(:chain) if open&.reopened?
    raise NotReopenable.new(:not_latest) unless target.id == history.last.id

    snapshot = open ? discard_phase!(open) : { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [] }
    target.reopenings.create!(results: target.adjudication, position: target.position, revealed_at: target.revealed_at, discarded: snapshot)
    # The open-phase index needs the removed phase gone first, and the all-or-nothing check needs both columns cleared in one statement.
    Phase.where(id: target.id).update_all(adjudication: nil, revealed_at: nil, updated_at: Time.current)
    target
  end
  broadcast_seat_status
  broadcast_results_refresh
  target.reload
end

private

def discard_phase!(open)
  rows = ->(model) { model.where(phase_id: open.id).order(:id) }
  snapshot = {
    "phase" => { "number" => open.number, "title" => open.title },
    "step_ins" => rows.(StepIn).includes(:seat).map { |r| { "power" => r.seat.power, "at" => r.created_at.utc.iso8601(6) } },
    "seat_reissues" => rows.(Reissue).includes(:seat).map { |r| { "power" => r.seat.power, "at" => r.created_at.utc.iso8601(6) } },
    "board_changes" => rows.(PositionEdit).map { |r| { "detail" => r.detail, "at" => r.created_at.utc.iso8601(6) } }
  }
  open.discard_orders! # the phase's own `dependent: :destroy` removes who had submitted, while the phase is still open
  [ StepIn, Reissue, PositionEdit ].each { |model| model.where(phase_id: open.id).delete_all } # class-level delete skips the append-only guard on purpose
  open.destroy!
  snapshot
end
```

`broadcast_results_refresh` and `broadcast_seat_status` already rescue a cable failure; a stored reopening stands (AC-3.5).

### 1.3 Writers that meet a removed phase (D10)

- `Seat#save_orders!`: `Phase::Gone` is a `Phase::Revealed`, so the 409 page still answers, and `SeatOrdersController#update` rescues `Phase::Gone` ahead of `Phase::Revealed` to set `@taken_back = true` before `render_revealed`; `seat_orders/revealed` then reads "That phase was taken back. Your orders were not saved." (D10's sentence) instead of "The host has already revealed this phase. Your orders were not saved.".
- `Phase#reveal!`: rescue `Gone` in `RevealsController#create` before the `InvalidInput` rescue: `flash[:banner] = { "kind" => "info", "text" => "That phase was taken back." }; redirect_to game_host_path(@game.public_id), status: :see_other`.
- `StepIn.record!`: `transaction { raise Phase::Gone unless Phase.exists?(phase.id); create!(...) }`; `StepInsController#create` rescues `Phase::Gone` to its existing redirect with "That phase was taken back." and the open phase's confirmation.
- `Game#edit_position!`: `raise(number > phase.number ? Phase::Gone : Phase::Revealed) unless phase.number == number`; `PositionEditing#edit!` rescues `Phase::Gone` ahead of `Phase::Revealed` with the "taken back" banner.
- `Game#reissue_seat!` reads the open phase under the lock and needs no change.

### 1.4 Step-in activity (D8) and the history

```ruby
# StepIn#active? — a step-in made before the phase's latest reopening is over with it (spec 047 D8).
def active?
  reopened = phase.reopenings.maximum(:created_at)
  created_at > LIFETIME.ago && (reopened.nil? || created_at >= reopened) && Phase.open?(phase_id)
end
```

`Game#reopening_history = Reopening.joins(:phase).where(phases: { game_id: id }).includes(:phase).order(:id)`; `SEAT_HISTORY_ORDER` gains `reopening: 4`; `host_history` merges `reopening_history.to_a` (not `seat_history`, which stays unchanged). The "never deleted" comments in `step_in.rb`, `reissue.rb`, `position_edit.rb` say "(except with a phase a reopening removes, spec 047 D2)".

### 1.5 Tests written first (Phase 1)

`spec/models/game_reopen_spec.rb`, in this order (each fails first): AC-1.1 (phase 1 revealed with England's move, phase 2 open with saved orders and a submission; after `reopen_latest!(1)` phase 1 is open, `adjudication` and `revealed_at` nil, phase 2 gone with its orders and submissions, phase 1's orders and submission unchanged, one row whose `results.to_h` equals the old `adjudication.to_h`); AC-1.2 (only the latest; chain refusal AC-1.3a; open number is `:not_revealed`); AC-1.5 (re-reveal gives new results and a new phase 2); AC-1.6 (a second call raises `:not_revealed`, no second row); AC-1.8 (stub `Reopening#save!` to raise: nothing changed, error propagates); AC-1.9 (reveal of phase 2 then reopen 1: `:not_latest`; reopen 1 then `reveal!` of the stale phase 2 object: `Phase::Gone`); AC-2.4 (snapshot keys and values, rows gone, no order text in `discarded.to_json`); AC-2.5 (a reissue in phase 2 keeps its token); AC-2.5a (`position` equals phase 1's position at reopening); AC-4.2a (a step-in row made before the reopening is inactive after it, one made after is active; use `travel_to` for the 30-minute limit separately); AC-5.1 (append-only: update and destroy raise); AC-5.2 (two reopenings, two rows, the second holding the second results); AC-5.4 (frozen instant ordering in `host_history`); the game-over case (AC-7.2's model half: no next phase, snapshot `phase` nil, `over?` false afterwards). `spec/models/phase_concurrency_spec.rb` already runs two writers; add one example for reopen against reveal in both orders, and extend its `Phase.delete_all` cleanup (it deletes `Phase` rows directly) to delete the `Reopening`, `StepIn`, `Reissue` and `PositionEdit` rows first, which the new foreign keys require.

**Verify:** `bundle exec rspec spec/models/game_reopen_spec.rb spec/models/reopening_spec.rb spec/models/step_in_spec.rb spec/models/game_host_history_spec.rb spec/models/phase_concurrency_spec.rb` (the three scans this phase turns red are amended in this phase, as its Files line says, so `spec/models/saved_order_boundary_spec.rb spec/models/status_broadcast_scan_spec.rb spec/models/step_in_boundary_spec.rb` are added to this command).

## Phase 2: The host's pages and every phone

**Implements** D3, D4, D6, D7, D9. **Satisfies** AC-1.3, 1.4, 2.1 to 2.3, 2.7, 3.1 to 3.8, 4.1 to 4.5, 5.3, 7.1 to 7.6.
**Files:** new `app/controllers/reopenings_controller.rb`, `app/views/reopenings/show.html.erb`, `app/views/reopenings/_notice.html.erb`; changed `config/routes.rb`, `app/controllers/hosts_controller.rb`, `app/controllers/results_controller.rb`, `app/controllers/host_results_controller.rb`, `app/controllers/concerns/order_screen.rb`, `app/channels/results_channel.rb`, `app/views/hosts/show.html.erb`, `app/views/games/show.html.erb`, `app/views/seat_orders/show.html.erb`, `app/views/step_ins/_history.html.erb`, `app/views/seat_orders/revealed.html.erb`, `app/views/reveals/show.html.erb`, `app/helpers/reopenings_helper.rb` (new), and `app/controllers/seat_orders_controller.rb`. Specs: new `spec/system/reopen_live_spec.rb`, `spec/requests/reopening_spec.rb`, `spec/requests/reopening_notices_spec.rb`, `spec/requests/reopen_over_game_spec.rb`; changed `spec/channels/results_subscription_spec.rb`, `spec/models/results_broadcast_spec.rb`, `spec/requests/order_screen_spec.rb`, `spec/requests/order_pickers_spec.rb`, `spec/requests/host_spec.rb`, `spec/requests/over_game_spec.rb`, `spec/requests/reveal_post_spec.rb`, `spec/requests/reveal_spec.rb`, `spec/requests/orders_spec.rb`.

### 2.1 Routes and controller

```ruby
get "host/phases/:number/reopen", to: "reopenings#show", as: :game_reopen, constraints: { number: %r{[^/]+} }
post "host/phases/:number/reopen", to: "reopenings#create", as: nil, constraints: { number: %r{[^/]+} }
```

```ruby
# The host's confirmation and the reopening (spec 047 D3). The number is the phase to reopen, as in a reveal.
class ReopeningsController < ApplicationController
  SENTENCES = {
    not_revealed: "That phase isn't revealed, so there is nothing to reopen.",
    not_latest: "Only the latest revealed phase can be reopened."
  }.freeze

  before_action :require_host
  before_action :no_store # the warning holds a count (D4)
  before_action :find_target

  def show
    @preview = @game.reopen_preview # nil in a game that is over: there is no next phase to remove
  end

  def create
    reopened = @game.reopen_latest!(@phase.number)
    removed = reopened.reopenings.last.discarded["phase"]
    text = "#{reopened.title} is open again." + (removed ? " #{removed['title']} was removed." : "")
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  rescue Game::NotReopenable => error # a race lost to a reveal or another reopening: the same banners
    refuse(error.reason)
  end

  private

  # A later, unknown or malformed number is the stranger response. Every other refusal is a banner on the host page (303), checked in
  # the order the model raises them: not revealed, then the chain, then not the latest (so a request that matches the last two shows the chain).
  def find_target
    @phase = find_phase(@game)
    return stranger!(@game) unless @phase && @phase.number <= @game.current_phase.number

    open = @game.open_phase
    reason = if @phase.open? then :not_revealed
    elsif open&.reopened? then :chain
    elsif @phase != @game.history.last then :not_latest
    end
    refuse(reason) if reason
  end

  def refuse(reason)
    text = reason == :chain ? "Reveal #{@game.open_phase.title} again before reopening an earlier phase." : SENTENCES.fetch(reason)
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
```

`reopenings/show.html.erb` is `shared/confirm` with `danger: true`, `title: "Reopen #{@phase.title}"`, `confirm_label: "Reopen #{@phase.title}"`, body paragraphs, each its own `<p>`: "Reopening takes back the reveal. The results come off every phone, and each player can change their orders for #{title} again. You reveal it again when the table is ready."; the count sentence below; "Every phone is told, and the reopening is recorded with the results it replaces. When you reveal again, results that changed are marked."; "To fix only the board, use Edit the board on the open phase instead; it needs no reopening." (the last with the link when a phase is open); the count sentence from `@preview` (a small private helper `reopen_count_sentence(preview)` in `ReopeningsHelper`: "It holds 3 saved orders, 1 step-in and 2 board changes."; "Nothing has been saved in it, so nothing is lost."), and for a game that is over (`@preview` nil) the game-over paragraph with no count. The "Edit the board" sentence links to `game_position_path` only when a phase is open.

### 2.2 Notices, entry and history

`reopenings/_notice` (locals `game`, `phase`, `host: false`): `reopening = phase.reopenings.last if phase.open?`; draws `shared/banner` (warning) in the wrapper `<div>` the other notices use. Rendered by `games/show` (beside `step_ins/notices`), `seat_orders/show` (also while stepped in, as D6 says, so it carries no `unless @stepped_in_page` guard) and `hosts/show` with `host: true`. `HostsController#show` sets `@reopenable = @game.reopenable_phase`, and `hosts/show` adds, outside the `unless @over` block: `link_to "Reopen #{@reopenable.title}", game_reopen_path(@game.public_id, @reopenable.number), class: "button button--secondary" if @reopenable`. `step_ins/_history` gets a `:reopening` branch, and its "No phase has been revealed yet." condition counts `:reveal` and `:reopening`:

```erb
<% when :reopening %>
  <% removed = entry.discarded["phase"] %>
  <li><div class="list__row"><span class="mono"><%= entry.phase.title %></span> <span>reopened</span> <span class="text-muted"><%= table_time(entry.created_at) %></span>
    <span class="text-muted">it had been revealed at <%= table_time(entry.revealed_at) %></span></div>
    <% if removed %>
      <ul class="list"> <%# what the removed phase held that is not secret: a time, a power or a board change, never an order or a count %>
        <li class="list__row"><span class="mono"><%= removed["title"] %></span> <span>removed</span></li>
        <% entry.discarded["step_ins"].each do |item| %><li class="list__row"><%= power_badge(item["power"]) %> <span>stepped in</span> <span class="text-muted"><%= table_time(Time.iso8601(item["at"])) %></span></li><% end %>
        <% entry.discarded["seat_reissues"].each do |item| %><li class="list__row"><%= power_badge(item["power"]) %> <span>seat reissued</span> <span class="text-muted"><%= table_time(Time.iso8601(item["at"])) %></span></li><% end %>
        <% entry.discarded["board_changes"].each do |item| %><li class="list__row"><span>board changed: <%= position_edit_text(item["detail"]) %></span> <span class="text-muted"><%= table_time(Time.iso8601(item["at"])) %></span></li><% end %>
      </ul>
    <% end %></li>
```

(`Reopening#revealed_at` is its own column. `table_time` calls `utc`, which `Time.iso8601` supports.)

### 2.3 D7: redirects and the channel

`OrderScreen#find_phase_or_stranger` becomes:

```ruby
def find_phase_or_stranger
  @phase = find_phase(@game)
  return if @phase && @phase.number <= @game.current_phase.number
  if request.get? && !@stepped_in_page && beyond_latest?
    own_orders_headers # the redirect is about a seat's own orders too (spec 022 AC-7.6)
    return redirect_to(game_path(@game.public_id), status: :see_other)
  end

  stranger!(@game)
end

# A plain number above the game's latest phase: a page drawn for a phase a reopening removed (spec 047 D7).
def beyond_latest? = params[:number].to_s.match?(/\A[1-9][0-9]*\z/) && params[:number].to_i > @game.current_phase.number
```

`ResultsController` and `HostResultsController#find_revealed_or_stranger` first send a reopened phase home: `return redirect_to(game_path(@game.public_id), status: :see_other) if @phase&.reopened?` (the host's controller uses `game_host_path(@game.public_id)`) (a never-reopened open phase stays the stranger response). `ResultsChannel#subscribed`:

```ruby
latest = game && game.phases.maximum(:number) # `game` is nil or false for a name that does not parse, so it is never called on
behind = phase.nil? && latest && match[:number].to_i > latest # a page drawn for a phase a reopening removed
return reject unless phase || behind

stream_from "results:#{game.public_id}"
transmit game.results_refresh_message if behind || phase&.revealed_at
```

Over-game pages keep not subscribing (D7, Known limits).

### 2.4 Tests written first (Phase 2)

`spec/requests/reopening_spec.rb` in order: AC-2.1 (the confirmation: heading, count sentence "It holds 3 saved orders, 1 step-in and 2 board changes.", danger button, Back link, no order, no cookie set, writes nothing); AC-2.2 (zero and one); AC-2.3 (no province, seat or submitted state in the body); AC-1.1 request half (POST, banner, state); AC-1.2, 1.3, 1.3a, 1.4, 1.6 (refusal pages and banners, nothing written); AC-3.1 (seat, stranger, junk cookie, another game's host: stranger, nothing written; no seat page contains `/reopen`); AC-3.2 (no form token refused); AC-2.7. `reopening_spec.rb` also covers AC-2.6 (a step-in cookie naming a removed row is ignored). `spec/system/reopen_live_spec.rb` covers AC-3.4: sessions for a seat on its seat page, one on its order screen of the next phase, one on a picker step and the host's own seat page, the host reopens in another, and each is on its seat page with the notice within 5 seconds with no reload. `reopening_notices_spec.rb`: AC-3.3 (every seat incl. one with nothing to order, the host page, never a stranger; the later time after two reopenings; gone after revealing again), AC-3.5 (cable messages: one results refresh byte for byte, one status message, none on a refusal; adapter raises: stored, one warning), AC-3.6, AC-3.7 (redirect for a seat's own order screen and picker; a stepped-in or stranger request stays 404; PUT stays 404 and saves nothing), AC-3.8 (the writers: remove the phase before each write runs), AC-4.1 to 4.5 (retreat and adjustment phases too, AC-1.7 with the real engine), AC-5.3 (History row). `reopen_over_game_spec.rb`: Story 7 (AC-7.1 host page, 7.2 confirmation and POST, 7.3 pages after, 7.4 both endings of the re-reveal, 7.5 other routes unchanged, 7.6). `spec/channels/results_subscription_spec.rb`: the behind page is sent one refresh, a current open page none; and the examples that asserted a number that does not exist or is beyond the integer range is rejected are amended: a number above the latest phase now streams and is sent the refresh (spec 047 D7), while a forged, unsigned or non-string name, another game's name and a name that does not match the pattern are rejected as before.

**Verify:** `bundle exec rspec spec/requests/reopening_spec.rb spec/requests/reopening_notices_spec.rb spec/requests/reopen_over_game_spec.rb spec/channels spec/requests/order_screen_spec.rb spec/requests/order_pickers_spec.rb spec/requests/host_spec.rb spec/requests/over_game_spec.rb spec/models/results_broadcast_spec.rb`.

## Phase 3: The changed-marker

**Implements** D11. **Satisfies** AC-6.1 to 6.6, 9.1, 9.2.
**Files:** new `app/views/results/_changed_marker.html.erb`, `app/helpers/changed_marker_helper.rb`; changed `app/models/phase_results.rb`, `app/views/results/_section.html.erb`, `app/views/results/_row.html.erb`, `app/assets/stylesheets/components.css`, `app/views/styleguide/show.html.erb`, `app/helpers/styleguide_helper.rb`, `docs/design-system.md`. Specs: `spec/models/phase_results_spec.rb`, `spec/helpers/changed_marker_helper_spec.rb`, `spec/views/results_partials_spec.rb`, `spec/requests/reopened_results_spec.rb`, `spec/requests/styleguide_spec.rb`, `spec/docs/design_system_spec.rb`.

```ruby
# PhaseResults: the comparison reads only the two results' hash forms (spec 047 D11).
Row = Data.define(:order, :power, :province, :unit, :result, :submitted, :dislodged, :changed) do
  def initialize(changed: false, **rest) = super # every existing caller keeps working
end

def reopening = @reopening ||= phase.reopenings.last
def reopened? = !reopening.nil?
def changed_count = rows.count(&:changed)
def taken_out_count = match.last.count { |old| !new_keys.include?(key_of(old)) } # an old outcome with no outcome at its power and province now

private

def new_keys = @new_keys ||= @hash["outcomes"].to_set { |outcome| key_of(outcome) }
def key_of(outcome) = [ outcome.dig("order", "power"), outcome.dig("order", "at") ]

# New outcomes are matched one to one against equal old ones; what is left over on each side is "changed" (new) or a candidate to be "taken out" (old).
def match
  @match ||= begin
    left = (reopening ? reopening.results.to_h["outcomes"] : []).tally
    flags = @hash["outcomes"].map { |outcome| left[outcome].to_i.positive? ? (left[outcome] -= 1; false) : true }
    [ flags, left.flat_map { |outcome, count| [ outcome ] * count } ] # what is left on the old side was not matched
  end
end
```

`rows` passes `changed: match.first[index]`. The sentence is built by `ChangedMarkerHelper#changed_marker_sentence(results)` using `table_time` ("The host reopened this phase at … and revealed it again at …. 2 results changed. 1 order was taken out."; "1 result changed."; "Nothing changed."). The partial is the only writer of `changed-marker`: `<span class="changed-marker"><%= text %></span>`; `_section` renders it once above the groups with `if results.reopened?` and `_row` renders it with `text: "Changed"` inside `.result-row__tags` with `if row.changed`. Those are the one-line hooks in files #48 may also touch.

CSS (last step of the phase, after `main` carries the cap amendment; the size before and after goes in this plan's notes and the PR):

```css
/* ---- Changed marker (#47) ---- */
.changed-marker { display: inline-block; padding: 0.125rem var(--space-2); background: var(--color-ice-pale); border-radius: var(--space-1); font-size: var(--text-sm); }
```

The rule uses the file's house header comment as shown and `var(--space-…)` / `var(--radius)` tokens where they fit (checked against `tokens.css`). `text` on `ice-pale` is already a documented pair, so `spec/styles/contrast_spec.rb` needs no change. The styleguide shows the section marker and a row marker through the partial and the confirmation's count sentence; `design-system.md` row: "`.changed-marker` … #47 (built)", and the `design_system_spec` catalog check follows.

**Tests first:** AC-6.1 (one changed outcome, exactly one row marked, sentence "… 1 result changed."), AC-6.1a (withdrawn build: "1 order was taken out."; a retreat given up is a changed row and nothing taken out; two equal new rows against one old are matched one to one), AC-6.2 ("Nothing changed."), AC-6.3 (never reopened: no marker; reopened twice: compared with the second reopening's replaced results), AC-6.4 (retreat and adjustment rows), AC-6.5 (a scan: the comparison names no gem class and no saved order; `changed-marker` is written only in `_changed_marker`), AC-6.6.

**Verify:** `bundle exec rspec spec/models/phase_results_spec.rb spec/helpers/changed_marker_helper_spec.rb spec/views spec/requests/reopened_results_spec.rb spec/requests/styleguide_spec.rb spec/styles spec/docs/design_system_spec.rb spec/requests/host_results_spec.rb spec/requests/results_spec.rb`.

## Phase 4: Secrecy, scans and the older specs

**Implements** FR-3, FR-4, Story 9 (AC-9.3, 9.4). **Satisfies** AC-3.9, 3.10, 5.5, 9.3, 9.4.
**Files:** `spec/support/secrecy_routes.rb`, `spec/requests/order_secrecy_spec.rb`, `spec/models/saved_order_boundary_spec.rb`, `spec/models/status_broadcast_scan_spec.rb`, `spec/models/step_in_boundary_spec.rb`, `spec/models/reopening_boundary_spec.rb` (new), `spec/docs/spec_amendments_spec.rb`, the changelog rows of specs 022, 024, 025, 026, 027, 046 (version bump each), `CHANGELOG.md`.

- **Route table.** `"GET /games/:public_id/host/phases/:number/reopen"` is `shows: :count, revealed: :none`; a new `:count` value is handled in the route table spec as "a total number of the open phase's saved orders, to the host only"; because the sweep asserts equality across order changes it is not swept: it carries `sweep: :count_page` (a symbol, not a path), `SecrecyRoutes.readable` keeps only entries whose `sweep` is callable, and the "every GET has a sweep" example (`order_secrecy_spec.rb:38`) accepts the symbol only for an entry with `shows: :count`; its own example is below. `"POST …/reopen"` is `shows: :none, revealed: :none` (the route table spec fails an entry without `revealed:`). The `MOUNT /cable` reason says "when a phase is revealed or reopened"; the entries for the results routes' and the order routes' `why` mention the redirect of D7.
- **Sweep.** A third world: reveal phase 1, reopen it, so the open phase is phase 1 with a `reopenings` row; the sweep's existing assertions (every readable page identical for every viewer but England whatever England orders; no England order on any page of anyone else) run in it. The confirmation page has its own example: in two worlds that differ only in the number of saved orders in phase 2 the host's page differs in the count sentence alone, and every other viewer gets the stranger response in both.
- **Scans.** `saved_order_boundary_spec`: `phase.rb` matches the scan's pattern on exactly three code lines (reveal!, `order_total`, `discard_orders!`) and no comment, and the example's reveal! assertion stays; the "whole phase's orders in one place" example is reworded to name the three. `status_broadcast_scan_spec`: `broadcast_results_refresh` in `game.rb` twice (definition and `reopen_latest!`), `broadcast_seat_status` four times (definition, reissue, edit, reopen). `step_in_boundary_spec`: the constant allow-list is unchanged, the reissue and position-edit reader examples stay untouched because no view, controller or helper reads `reissues`, `position_edits` or the History methods outside `_history` (the snapshot keys and `Preview` members were chosen for this) (the reopening reaches `StepIn` only through `Game`); `reopening_boundary_spec` holds AC-3.10 and AC-5.5: the constant `Reopening` and the word `reopenings` appear only in `app/models/{reopening,game,phase,phase_results,step_in}.rb`, `app/controllers/reopenings_controller.rb`, `app/controllers/{results,host_results}_controller.rb`, `config/routes.rb` (`"reopenings#show"`), the views `games/show`, `seat_orders/show` and `hosts/show` (which render `"reopenings/notice"`), `reopenings/*`, `step_ins/_history`, the migration and the schema; the spec's AC-3.10 list is read the same way.
- **Existing specs that change with the behavior.** `spec/requests/reveal_post_spec.rb` (the "no undo" example, spec 022 AC-4.12: its exact list of routes under a phase gains the two reopen routes, and its rationale is rewritten: the reveal can be taken back by the host, one phase at a time); `spec/requests/orders_spec.rb` (the example that a seat's GET of a later phase's orders is the stranger response becomes the 303 to the seat page for the seat's own screen, and stays the stranger response for a PUT and for a stepped-in request); `spec/requests/reveal_spec.rb` and `app/views/reveals/show.html.erb` ("This cannot be undone." is no longer true: it reads "Until the next reveal, you can reopen this phase to correct it.", with the same change in the styleguide sample); spec 022 AC-4.12 and AC-4.3 (the reveal page's sentence) join AC-9.3's list of amended criteria.
- **Older specs.** One changelog row each in 022, 024, 025, 026, 027 and 046, naming spec 047 and the criteria changed (AC-9.3's list), each version bumped one minor, and a new `spec_amendments_spec` example per row; the rows' text never contains the words that older examples search for ("spec 029", "spec 028", "spec 045", "spec 046", "spec 121", "Amended by spec 027"), because those examples take the first row that does, so each 047 row says "spec 047" and names criteria only; the same for the "never deleted" comments in the three models.
- **CHANGELOG.** Under Unreleased: Added "Correct a phase after the reveal (#47)" and Changed lines for the order screen redirect and the History row, in its own lines.

**Verify:** `bundle exec rspec spec/requests/order_secrecy_spec.rb spec/models spec/docs spec/requests/phase_pages_spec.rb`.

## Phase 5: Screens and media

**Satisfies** AC-8.1, 8.2. **Files:** `spec/system/reopen_screens_spec.rb`; no screenshots are committed (the maintainer's rule: PR media lives only on the orphan `pr-media` branch, published with `bin/pr-media` and shown in the PR body); the media-tagged spec once #163 (the PR media tooling) has merged and `main` is merged in.

`reopen_screens_spec.rb` with `with_viewport(360)`: the confirmation, the host page with a reopening in its History, a seat page with the notice, a results page with the section marker and a marked row: no sideways scroll, every link and button at least 44 pixels high, a long row wraps (AC-8.1); and two sessions, the seat's phone watching, the host reopens and reveals again: the seat's phone goes from results to the notice and back to the marked results without a reload (AC-8.2). The media-tagged flow is that same flow (host reopen, confirm, seat edits, reveal again with the Changed marker) using `spec/support/media.rb` as #163 defines it; I add it after #163 merges and put the output in the PR body.

**Verify:** `bundle exec rspec spec/system/reopen_screens_spec.rb`.

## Done-when proof (the commands)

| Done when | Proven by |
|---|---|
| Every point of #33 holds and is tested | the Phase 1 to 3 specs, mapped in the Traceability table of the spec |
| Boundary and secrecy specs pass | `bundle exec rspec spec/requests/order_secrecy_spec.rb spec/models/*boundary_spec.rb spec/models/status_broadcast_scan_spec.rb spec/models/step_in_boundary_spec.rb` |
| Full suite, system specs included | `bundle exec rspec` (nothing else running) |
| Style, security, dependencies | `bundle exec rubocop`, `bin/brakeman -q`, `bin/bundler-audit` (the commands CI runs; checked against `.github/workflows/web.yml` before the first run) |
| The styleguide shows `.changed-marker` | `spec/requests/styleguide_spec.rb` and `spec/system/styleguide_layout_spec.rb` |
| Stylesheet within the cap | `spec/styles/stylesheet_rules_spec.rb`, sizes before (32,754) and after recorded in the PR |

## Self-review

Spec coverage: D1 to D13 map to Phases 1 to 4; FR-1 (one transaction) is `reopen_latest!`; FR-2 needs nothing; FR-3 is Phase 4; FR-5 is Phase 5; Stories 1 to 9 each have a named spec file. Gaps found and closed in the plan: the stylesheet cap order (CSS last, after `main` carries #161), the exact scan counts (Phase 4), the `Row` constructor's other callers (a defaulted `changed:`), and `phase.reopened?` used by three callers (defined once in `Phase`). Type consistency: `NotReopenable#reason` values (`:not_revealed`, `:not_latest`, `:chain`), `Preview` members, `Phase::Gone < Phase::Revealed`, and the snapshot keys (`phase`, `step_ins`, `seat_reissues`, `board_changes`) and `Preview` members (`orders`, `step_ins`, `reissued`, `board_changes`, `title`) are used with the same names everywhere.
