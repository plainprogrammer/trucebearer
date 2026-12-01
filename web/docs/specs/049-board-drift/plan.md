# Plan 049: Notice and fix board drift

**Spec:** `spec.md` 0.3.2 (approved at Gate A). **Branch:** `web/49-board-drift`. Test first, with RSpec, in every phase. Commands run in `web/`; never two test runs at once.

## Goal

Each seat page lists that power's units and supply centers as the app holds them, with a one-tap "This doesn't match the table" flag (optional one-line note). The host page shows a banner for each open flag, with a way into the position editor and a "Dismiss" button. A board edit that touches the flagged power, or a dismissal, ends the flag; the seat is told in words. Flags and their endings are stored in `board_flags`, survive a reveal and a reopening as spec D5 and D10 say, and are readable through `Game#board_flag_history` for #50. Nothing new is sent over the cable and nothing secret is shown.

## Order of work and what each phase proves

| Phase | Delivers | First failing test |
|---|---|---|
| 1. The seat page lists the power's pieces | helper, partial, `Duties` reader, one CSS rule | `spec/requests/board_check_spec.rb` AC-1.1 |
| 2. The record and the flag | migration, `BoardFlag`, `Game#flag_board!`, route, controller, form and the seat's three states, the log filter | `spec/models/board_flag_spec.rb` AC-6.1, then `spec/requests/board_flag_spec.rb` AC-2.1 |
| 3. The host's banner and Dismiss | `Game#dismiss_board_flag!`, route, controller, banner partial, host page | `spec/requests/board_flag_host_spec.rb` AC-3.1 |
| 4. Edits end flags; reopening and history | `PositionEdit#powers`, `edit_position!`, snapshot `drift_flags`, `Game#board_flag_history` | `spec/models/game_board_flag_edit_spec.rb` AC-4.1 |
| 5. Secrecy, scans, the style guide and the documents | route table, secrecy world, scan specs, styleguide, design-system catalog, spec amendments, CHANGELOG | `spec/requests/board_flag_secrecy_spec.rb`, `spec/requests/styleguide_spec.rb` (new section) |
| 6. Screens and media | 360-pixel system spec, media-tagged flow | `spec/system/board_flag_screens_spec.rb` |

**Stylesheet.** `main` is 33,833 bytes of the 34,816 cap (983 free) and #48 adds a rule. This feature adds one rule, `.unit-row--static::after { content: none; }`, about 120 bytes with its header comment, inside D13's 400-byte budget. `.board-check` and `.drift-flag` are hook classes with no rule: they are built from `.stack`, `.list`, `.list__row`, `.unit-row`, `.field`, `.control`, `.button` and `.banner`. Phase 5 measures after merging `main`, and if the sum is over the cap the plan stops and asks the coordinator with the numbers.

**Tripwires to keep green** (`spec/models/saved_order_boundary_spec.rb`, `seat_write_scan_spec.rb`, `status_broadcast_scan_spec.rb`, `rules_engine_boundary_spec.rb`): none of the new files may use the words for the saved-orders model or table, a line with the word for the submissions table, a gem class, or a broadcast call. Comments are scanned too, so they say "orders" and "who has submitted" only where the existing files do.

## Pre-implementation gates

- **Simplicity:** one table, one model, two small controllers, three partials and one helper. No service object.
- **Anti-abstraction:** the two writes are `Game` methods beside `reissue_seat!` and `edit_position!`, which they copy in shape (phase lock first, number compared under it). The note's cleaning lives on `BoardFlag`, the one place that knows the limit.
- **Integration first:** the model and the transaction (Phase 2, Phase 3, Phase 4) are proved on the real schema before the pages that call them are final.

## Phase 1: The seat page lists the power's pieces

**Implements** D1, D12 (the section reads the position only). **Satisfies** AC-1.1 to 1.8.
**Files:** new `app/helpers/board_check_helper.rb`, `app/views/board_flags/_check.html.erb`, `spec/requests/board_check_spec.rb`, `spec/helpers/board_check_helper_spec.rb`; changed `app/views/games/show.html.erb`, `app/models/duties.rb`, `app/assets/stylesheets/components.css`.

### 1.1 The first failing test

```ruby
require "rails_helper"

# Spec 049 Story 1: the seat page lists the power's pieces as the app holds them.
RSpec.describe "Check the board", type: :request do
  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "france") }
  let(:id) { created.game.public_id }
  let(:france) { created.session }

  def page = Nokogiri::HTML5(france.response.body)
  def section = page.at_css("section.board-check")

  it "lists the seat's own units and supply centers, and no other power's (AC-1.1)" do
    france.get "/games/#{id}"

    expect(section.at_css("h2").text).to eq("Check the board")
    expect(section.css(".unit-row__unit").map { |unit| unit.text.squish }).to contain_exactly("Army in Marseilles (MAR)", "Army in Paris (PAR)", "Fleet in Brest (BRE)")
    text = section.text.squish
    expect(text).to include("3 units and 3 supply centers.")
    expect(text).to include("Supply centers: Brest (BRE), Marseilles (MAR), Paris (PAR)")
    expect(text).not_to include("Berlin")
    expect(text).not_to include("London")
  end
end
```

Further examples in the same file, each written before its code (AC-1.2 an added army shows; AC-1.3 a fleet on a coast says "south coast", built by writing the phase's position as `position_editor_spec.rb` does; AC-1.4 a retreat phase and an adjustment phase built as `retreat_phase_pages_spec.rb` and `adjustment_phase_pages_spec.rb` build theirs; AC-1.5 a power with no units and no centers; AC-1.6 an over game as `over_game_spec.rb` builds one; AC-1.7 two seats of one state, one with saved and submitted orders, identical section HTML; AC-1.8 each `.unit-row` holds an `svg` from `unit_icon` and the centers row an `svg` from `supply_center_icon`).

### 1.2 The helper

```ruby
# Words for the seat page's "Check the board" section (spec 049 D1, D14). Everything is read from the position's hash-readable parts the
# position editor's helpers already read; no order, no submitted state and no flag is read here.
module BoardCheckHelper
  # "3 units and 3 supply centers."
  def board_counts(units, centers) = "#{pluralize(units, 'unit')} and #{pluralize(centers, 'supply center')}."

  # "Fleet in Spain (SPA), south coast" and, for a retreat phase's dislodged unit, ", dislodged".
  def board_unit_words(unit, dislodged: false)
    parts = [ "#{unit.type.to_s.capitalize} in ", province_label(unit.location.province) ]
    parts << ", #{OrderLabelHelper::COASTS.fetch(unit.location.coast.to_s)}" if unit.location.coast
    parts << ", dislodged" if dislodged
    safe_join(parts)
  end

  # "Brest (BRE), Marseilles (MAR), Paris (PAR)"
  def board_centers_words(centers) = safe_join(centers.map { |id| province_label(id) }, ", ")
end
```

### 1.3 The `Duties` reader and the partial

`Duties` already holds the power's dislodged units in a private method. Add one public line beside `orderable_units`, and nothing else in the file changes:

```ruby
  # The power's own dislodged units, for the seat page's board list (spec 049 D1); empty outside a retreat phase.
  def dislodged_units = kind == :retreat ? dislodged : []
```

```erb
<%# The seat page's "Check the board" section (spec 049 D1, D2, D6). It reads the position only. locals: position, power, title,
    dislodged (units), flag (a BoardFlag-like row or nil), form_path, id_prefix (optional: the page draws it once, the style guide several times, so every id carries a prefix) %>
<% units = units_of(position, power) %>
<% centers = centers_of(position, power) %>
<% ids = local_assigns.fetch(:id_prefix, "board-check") %>
<section class="board-check stack" aria-labelledby="<%= ids %>-heading">
  <h2 id="<%= ids %>-heading">Check the board</h2>
  <p>This is where <%= power_name(power) %>'s pieces stand in the app for <%= title %>. Compare it with the table.</p>
  <p><%= board_counts(units.size, centers.size) %></p>
  <% if units.empty? && dislodged.empty? %>
    <p>You have no units.</p>
  <% else %>
    <ul class="list">
      <% units.each do |unit| %>
        <li><div class="list__row unit-row unit-row--static"><%= unit_icon(power, unit.type, size: 32, decorative: true) %><span class="unit-row__body"><span class="unit-row__unit"><%= board_unit_words(unit) %></span></span></div></li>
      <% end %>
      <% dislodged.each do |unit| %>
        <li><div class="list__row unit-row unit-row--static"><%= unit_icon(power, unit.type, size: 32, decorative: true) %><span class="unit-row__body"><span class="unit-row__unit"><%= board_unit_words(unit, dislodged: true) %></span></span></div></li>
      <% end %>
    </ul>
  <% end %>
  <% if centers.empty? %>
    <p>You own no supply centers.</p>
  <% else %>
    <ul class="list"><li><div class="list__row"><%= supply_center_icon(power, size: 32, decorative: true) %> <span>Supply centers: <%= board_centers_words(centers) %></span></div></li></ul>
  <% end %>
</section>
```

In `games/show.html.erb`, inside the `else` branch (not over), after `render "phases/status"` and before the host section:

```erb
    <%= render "board_flags/check", position: @phase.position, power: @seat.power, title: @phase.title, dislodged: @duties.dislodged_units, flag: nil, form_path: nil %>
```

(Phase 2 replaces `flag: nil, form_path: nil` with the real locals.) `units_of` and `centers_of` are `PositionEditsHelper`'s, which read `position.units` and `position.ownership` only.

CSS, one rule with its header comment (the per-block measure in `stylesheet_rules_spec.rb` finds a block by its comment) after `.unit-row::after` in `components.css`: a row that is not a link draws no chevron. About 120 bytes with the header.

```css
  /* ---- Board check (#49): a unit row that is not a link draws no chevron ---- */
  .unit-row--static::after {
    content: none;
  }
```

**Verify.** `bundle exec rspec spec/requests/board_check_spec.rb spec/helpers/board_check_helper_spec.rb spec/requests/phase_pages_spec.rb spec/requests/retreat_phase_pages_spec.rb spec/requests/adjustment_phase_pages_spec.rb spec/styles` then `bundle exec rubocop`. **Commit:** "List the seat's own pieces on its page (#49)".

## Phase 2: The record and the flag

**Implements** D2, D3, D6, D7, D9. **Satisfies** AC-2.1 to 2.11, AC-6.1, AC-6.2.
**Files:** new `db/migrate/20261201140000_create_board_flags.rb`, `app/models/board_flag.rb`, `app/controllers/board_flags_controller.rb`, `app/views/board_flags/_form.html.erb`, `spec/models/board_flag_spec.rb`, `spec/models/game_board_flag_spec.rb`, `spec/requests/board_flag_spec.rb`; changed `db/schema.rb`, `app/models/game.rb`, `app/controllers/games_controller.rb`, `app/views/board_flags/_check.html.erb`, `app/views/games/show.html.erb`, `config/routes.rb`, `config/initializers/filter_parameter_logging.rb`, `spec/support/secrecy_routes.rb` (the route's entry, because `order_secrecy_spec.rb` fails the moment a route is not classified).

### 2.1 The first failing test (the model)

```ruby
require "rails_helper"

# Spec 049 D9: a flag row, its one allowed change and its checks.
RSpec.describe BoardFlag do
  let(:game) { Game.start!(power: "france").game }
  let(:seat) { game.seats.first }
  let(:phase) { game.current_phase }

  it "writes a row with no ending (AC-6.1)" do
    flag = described_class.create!(phase: phase, seat: seat, note: "My fleet is in Gascony")

    expect(flag).to be_persisted
    expect(flag.cleared_at).to be_nil
    expect(flag.cleared_by).to be_nil
    expect(flag.kind).to eq(:board_flag)
    expect(flag.power).to eq("france")
  end

  it "refuses a half ending, an unknown ending and a note over 140 characters (AC-6.1)" do
    expect(described_class.new(phase: phase, seat: seat, cleared_at: Time.current)).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, cleared_by: "edit")).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, cleared_at: Time.current, cleared_by: "reveal")).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, note: "x" * 141)).not_to be_valid
    expect(described_class.new(phase: phase, seat: seat, note: "x" * 140)).to be_valid
  end

  it "can be ended once and never changed or deleted otherwise (AC-6.2)" do
    flag = described_class.create!(phase: phase, seat: seat, note: "a")
    expect { flag.update!(note: "b") }.to raise_error(ActiveRecord::RecordInvalid)
    flag.reload.end!("dismissed", Time.current)
    expect(flag.reload.cleared_by).to eq("dismissed")
    expect { flag.update!(cleared_by: "edit") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { flag.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "allows one open row for a seat and a phase, by the index (D7)" do
    described_class.create!(phase: phase, seat: seat)
    expect { described_class.create!(phase: phase, seat: seat) }.to raise_error(ActiveRecord::RecordNotUnique)
    described_class.first.end!("edit", Time.current)
    expect { described_class.create!(phase: phase, seat: seat) }.not_to raise_error
  end

  it "cleans a note to one line and answers nil for a blank one (D2)" do
    expect(described_class.clean_note("  my \n fleet\t is   wrong ")).to eq("my fleet is wrong")
    expect(described_class.clean_note("   ")).to be_nil
    expect(described_class.clean_note(nil)).to be_nil
    expect(described_class.clean_note(%w[a])).to be_nil
  end
end
```

### 2.2 The migration and the model

```ruby
# One "This doesn't match the table" flag from a seat (spec 049 D9). Append-only but for one ending: cleared_at and cleared_by, set once.
class CreateBoardFlags < ActiveRecord::Migration[8.1]
  def change
    create_table :board_flags do |t|
      t.references :phase, null: false, foreign_key: true
      t.references :seat, null: false, foreign_key: true
      t.string :note, limit: 140
      t.datetime :cleared_at
      t.string :cleared_by
      t.datetime :created_at, null: false
      t.check_constraint "(cleared_at IS NULL) = (cleared_by IS NULL)", name: "board_flags_whole_ending"
      t.check_constraint "cleared_by IS NULL OR cleared_by IN ('edit', 'dismissed')", name: "board_flags_known_ending"
      t.check_constraint "note IS NULL OR length(note) <= 140", name: "board_flags_note_is_one_short_line"
      t.index %i[seat_id phase_id], unique: true, where: "cleared_at IS NULL", name: "index_board_flags_one_open"
    end
  end
end
```

```ruby
# A seat's flag that the board in the app does not match the table (spec 049). It holds board facts and the player's own note: no order, no
# count of orders, nothing about who has submitted. Written by Game#flag_board!, ended by Game#edit_position! (an edit that touches the
# power) or Game#dismiss_board_flag!; a reveal never ends it, it only stops the flag being open (D5).
class BoardFlag < ApplicationRecord
  NOTE_LIMIT = 140
  ENDINGS = %w[edit dismissed].freeze

  belongs_to :phase
  belongs_to :seat

  validates :note, length: { maximum: NOTE_LIMIT }
  validates :cleared_by, inclusion: { in: ENDINGS }, allow_nil: true
  validate :ending_is_whole
  validate :only_the_ending_changes, on: :update

  # An ended row is fixed. A row with no ending can be changed only by ending it (the validation above); the app never deletes one.
  def readonly? = (persisted? && cleared_at_in_database.present?) || super
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "a flag is never deleted" }

  def kind = :board_flag
  def power = seat.power
  def open? = cleared_at.nil? && phase.open?

  # The note as stored: one line, single-spaced, or nil when there is nothing in it (spec 049 D2). A non-string is no note.
  def self.clean_note(raw) = raw.is_a?(String) ? raw.squish.presence : nil

  # The flag the seat last raised in the phase, whatever became of it, or nil: what the seat page shows.
  def self.latest_for(seat, phase) = where(seat_id: seat.id, phase_id: phase.id).order(:id).last

  # The flags still open in an open phase, in power order: the host page's banners.
  def self.open_in(phase) = where(phase_id: phase.id, cleared_at: nil).joins(:seat).includes(:seat).order("seats.power")

  # Ends one flag, once (spec 049 D5).
  def end!(by, at) = update!(cleared_at: at, cleared_by: by)

  # Ends every open flag of the phase whose seat holds one of `powers`, all at `at`. The caller holds the phase lock.
  def self.end_open!(phase, powers:, by:, at:) = open_in(phase).where(seats: { power: powers }).each { |flag| flag.end!(by, at) }

  private

  def ending_is_whole = errors.add(:cleared_at, "and cleared_by go together") unless cleared_at.nil? == cleared_by.nil?

  def only_the_ending_changes
    errors.add(:base, "a flag changes only by being ended") unless (changed - %w[cleared_at cleared_by]).empty?
  end
end
```

`bin/rails db:migrate` regenerates `db/schema.rb` (a partial index and two check constraints dump normally on Rails 8.1 and SQLite). The new migration's timestamp follows `20261201120000`.

### 2.3 `Game#flag_board!` (tests first, in `spec/models/game_board_flag_spec.rb`)

```ruby
RSpec.describe "Game#flag_board!" do
  let(:game) { Game.start!(power: "france").game }
  let(:seat) { game.seats.first }

  it "writes one open row for the seat and the open phase (AC-2.1)" do
    flag = game.flag_board!(seat, 1, "My fleet is in Gascony")

    expect(flag).to have_attributes(note: "My fleet is in Gascony", cleared_at: nil, phase: game.current_phase, seat: seat)
  end

  it "refuses a second open flag with the first row, and writes nothing (AC-2.4)" do
    first = game.flag_board!(seat, 1, nil)

    expect { game.flag_board!(seat, 1, "again") }.to raise_error(Game::AlreadyFlagged) { |error| expect(error.flag).to eq(first) }
    expect(BoardFlag.count).to eq(1)
  end

  it "says Revealed for a revealed phase, Gone for a number above the open phase, Over for an over game (AC-2.5)" do
    expect { game.flag_board!(seat, 2, nil) }.to raise_error(Phase::Gone)
    game.current_phase.reveal!
    expect { game.flag_board!(seat, 1, nil) }.to raise_error(Phase::Revealed)
  end
end
```

(The over-game example uses the model of `over_game_spec.rb`. AC-2.8 and AC-2.11 are driven by writing a second open row straight past the check: the example, in the model spec where nothing else calls `BoardFlag.where` first, inserts the first row with `BoardFlag.insert` and stubs the pre-insert lookup only: `calls = 0; allow(BoardFlag).to receive(:where).and_wrap_original { |original, *args, **kwargs| (calls += 1) == 1 ? BoardFlag.none : original.call(*args, **kwargs) }`, so the index raises and the fallback lookup, which names the locked phase, finds the first row; the answer is `Game::AlreadyFlagged` carrying it.)

```ruby
  class AlreadyFlagged < StandardError # the seat has a flag that has not ended (spec 049 D7)
    attr_reader :flag

    def initialize(flag)
      @flag = flag
      super("a flag is already open")
    end
  end

  # The seat's flag that the board in the app does not match the table (spec 049 D2, D3, D7). Under the phase lock, as a save, a reissue and
  # a position edit run: the open phase is read there and its number compared with the one the form named, so a stale form can never flag
  # a later phase. Returns the new row. Raises Phase::Gone (a reopening took the phase back), Phase::Revealed, Over, or AlreadyFlagged.
  def flag_board!(seat, number, note)
    phase_id = nil
    transaction do
      phase = phases.lock.find_by(revealed_at: nil) || raise(Over)
      raise(number > phase.number ? Phase::Gone : Phase::Revealed) unless phase.number == number

      phase_id = phase.id
      open = BoardFlag.where(phase_id: phase.id, seat_id: seat.id, cleared_at: nil).order(:id).last
      raise AlreadyFlagged.new(open) if open

      BoardFlag.create!(phase: phase, seat: seat, note: note)
    end
  rescue ActiveRecord::RecordNotUnique # the index is the backstop for a second writer; the row is looked up in the phase the transaction locked
    raise AlreadyFlagged.new(BoardFlag.where(phase_id: phase_id, seat_id: seat.id, cleared_at: nil).order(:id).last)
  end
```

### 2.4 The route, the controller, the form and the seat's states

```ruby
    # A seat's flag that the board does not match the table (spec 049 D2). The number is the phase the form was drawn for.
    post "phases/:number/board-flag", to: "board_flags#create", as: :game_board_flag, constraints: { number: %r{[^/]+} }
```

```ruby
# A seat's "This doesn't match the table" flag (spec 049 D2, D3). Seat only: the cookie's own seat, never a stepped-in one.
class BoardFlagsController < ApplicationController
  before_action :require_seat
  before_action :no_store

  TOO_LONG = "Keep the note to #{BoardFlag::NOTE_LIMIT} characters.".freeze

  def create
    phase = find_phase(@game)
    return stranger!(@game) unless phase && phase.number <= @game.current_phase.number

    note = BoardFlag.clean_note(note_param)
    return back("danger", TOO_LONG) if note && note.length > BoardFlag::NOTE_LIMIT

    @game.flag_board!(@seat, phase.number, note)
    back
  rescue Phase::Gone
    back("info", "That phase was taken back. Nothing was sent to the host.")
  rescue Phase::Revealed, Game::Over
    back("info", "That phase was already revealed. Nothing was sent to the host.")
  rescue Game::AlreadyFlagged => error
    at = error.flag && " at #{helpers.strip_tags(helpers.table_time(error.flag.created_at))}"
    back("info", "You already told the host#{at}.")
  end

  private

  # A string field of the nested form; anything else is no note. The note is never put in the flash.
  def note_param
    fields = params[:flag]
    fields.respond_to?(:key?) ? fields[:note] : nil
  end

  def back(kind = nil, text = nil)
    flash[:banner] = { "kind" => kind, "text" => text } if kind
    redirect_to game_path(@game.public_id), status: :see_other
  end
end
```

`Phase::Gone` is a subclass of `Phase::Revealed`, so its rescue comes first. `no_store` is Rails's own `ConditionalGet#no_store`, which `GamesController` and `HostsController` already call. A cookie-less request is the stranger response from `require_seat`; a host browser on a foreign seat's cookie is redirected by it to the step-in page.

`GamesController#show` reads the flag, beside `@duties`, only for a game that is not over:

```ruby
      @flag = BoardFlag.latest_for(@seat, @phase)
```

and `games/show.html.erb` passes `flag: @flag, form_path: game_board_flag_path(@game.public_id, @phase.number)`. The form partial:

```erb
<%# The flag form (spec 049 D2): an optional one-line note and the one button. locals: form_path, id_prefix %>
<%= form_with url: form_path, class: "stack" do %>
  <div class="field">
    <label class="field__label" for="<%= id_prefix %>-note">What looks wrong? (optional)</label>
    <%= text_field_tag "flag[note]", nil, id: "#{id_prefix}-note", class: "control", maxlength: BoardFlag::NOTE_LIMIT, autocomplete: "off", "aria-describedby": "#{id_prefix}-note-hint" %>
    <span class="field__hint" id="<%= id_prefix %>-note-hint">One line, up to 140 characters. Don't write your orders here.</span>
  </div>
  <button type="submit" class="button button--secondary">This doesn't match the table</button>
<% end %>
```

and the end of `_check.html.erb` (the flag's three states, spec D6):

```erb
  <% if flag && flag.cleared_at.nil? %>
    <div><%= render "shared/banner", kind: "info", text: safe_join([ "You told the host at ", table_time(flag.created_at), " that this doesn't match the table." ]) %></div>
    <% if flag.note %><p class="text-muted">Your note: "<%= flag.note %>"</p><% end %>
  <% else %>
    <% if flag && flag.cleared_by == "edit" %>
      <div><%= render "shared/banner", kind: "info", text: safe_join([ "The host changed the board at ", table_time(flag.cleared_at), ", after your flag. Check the list again." ]) %></div>
    <% elsif flag %>
      <div><%= render "shared/banner", kind: "info", text: safe_join([ "The host looked at your flag at ", table_time(flag.cleared_at), " and left the board as it is. If it still doesn't match, tell the host." ]) %></div>
    <% end %>
    <%= render "board_flags/form", form_path: form_path, id_prefix: ids %>
  <% end %>
```

The note is escaped by ERB. A banner that is a direct child of a `.stack` loses its spacing to `.banner`'s own `margin: 0`, as the other notices found, so each flag-state banner is wrapped in a bare `<div>` as `positions/_notice.html.erb` does.

The log filter, one word added to the list in `config/initializers/filter_parameter_logging.rb`: `:note`. AC-2.10 is tested from `process_action.action_controller`'s payload (`params` is the filtered copy):

```ruby
  it "filters the note from the log (AC-2.10)" do
    seen = nil
    callback = ->(*, payload) { seen = payload[:params] }
    ActiveSupport::Notifications.subscribed(callback, "process_action.action_controller") do
      france.post "/games/#{id}/phases/1/board-flag", params: { flag: { note: "A PAR - BUR" } }
    end
    expect(seen["flag"]["note"]).to eq("[FILTERED]")
  end
```

**The request spec** `spec/requests/board_flag_spec.rb` (each example before its code): AC-2.1 (row, 303, the open state with the note and no form), AC-2.2 (no note, blank, newlines), AC-2.3 (141 refused as a danger banner, 140 accepted, the text not in the page), AC-2.4 (double post, a new flag after an ending), AC-2.5 (revealed, over game, removed phase driven by `allow_any_instance_of(Game).to receive(:flag_board!).and_raise(Phase::Gone)` (with the rubocop disable `position_editor_spec.rb:478` uses), because `find_phase`'s check would answer the stranger page before the lock is reached, above-latest, unknown and malformed numbers are the stranger response), AC-2.6 (a stranger, a host-only browser, another game's seat, a host browser on a foreign seat cookie), AC-2.7 (a note with markup is escaped on the seat page), AC-2.9 (the host's own seat).

In `spec/support/secrecy_routes.rb`, with the route (so the suite is never red between phases):

```ruby
    "POST /games/:public_id/phases/:number/board-flag" => { shows: :none, revealed: :none, why: "raises the seat's own flag that the board does not match the table, with an optional one-line note; the reply is a redirect to its own page and shows no order (spec 049)" },
```

**Verify.** `bin/rails db:migrate` then `bundle exec rspec spec/requests/order_secrecy_spec.rb spec/models/board_flag_spec.rb spec/models/game_board_flag_spec.rb spec/requests/board_flag_spec.rb spec/requests/board_check_spec.rb spec/models/saved_order_boundary_spec.rb spec/models/status_broadcast_scan_spec.rb` then `bundle exec rubocop`. **Commit:** "Record and raise a board flag (#49)".

## Phase 3: The host's banner and Dismiss

**Implements** D4, D5 (the dismissal), D9 (`dismiss_board_flag!`). **Satisfies** AC-3.1 to 3.8.
**Files:** new `app/controllers/board_flag_dismissals_controller.rb`, `app/views/board_flags/_drift_flag.html.erb`, `spec/requests/board_flag_host_spec.rb`; changed `app/models/game.rb`, `app/controllers/hosts_controller.rb`, `app/views/hosts/show.html.erb`, `config/routes.rb`, `spec/support/secrecy_routes.rb`, `spec/models/game_board_flag_spec.rb`.

### 3.1 The first failing test

```ruby
RSpec.describe "The host's flag banner", type: :request do
  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:host) { created.session }

  def phone(token) = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
  def page(session) = Nokogiri::HTML5(session.response.body)

  it "names the power, the time and the note, and offers the editor and Dismiss (AC-3.1)" do
    france = phone(france_and_token.last)
    france.post "/games/#{id}/phases/1/board-flag", params: { flag: { note: "My fleet is in Gascony" } }

    host.get "/games/#{id}/host"

    block = page(host).at_css(".drift-flag")
    expect(block.at_css(".banner--warning").text.squish).to match(/France says the board doesn't match the table \(flagged at \d{1,2}:\d{2} (AM|PM) [A-Z]+\)\./)
    expect(block.text).to include('Note: "My fleet is in Gascony"')
    expect(block.text).to include("Fixing a unit or supply center of France clears this flag. Dismiss it if the board is right.")
    expect(block.at_css("a[href='/games/#{id}/host/phases/1/position']").text).to eq("Edit the board")
    expect(block.at_css("form button").text.squish).to eq("Dismiss")
  end
end
```

Further examples: AC-3.2 two banners in power order; AC-3.3 none, and none after an ending; AC-3.4 every other viewer's page (England's seat page, a results page, the reveal page) has no trace of France's flag or note; AC-3.5 Dismiss ends it as `dismissed`, banner text, France's page; AC-3.6 an ended flag and an unknown id; AC-3.7 seat, stranger, another game's host, non-digit number and id, revealed, removed, and over game answers; AC-3.8 the A/B sequence.

### 3.2 The method

```ruby
  # The host dismisses an open flag (spec 049 D5, D9). Under the phase lock, with the number compared as flag_board! does. It ends the flag
  # only if that row, by id, belongs to the locked open phase and has not ended; otherwise it writes nothing and returns nil. Returns the
  # ended flag.
  def dismiss_board_flag!(number, id)
    transaction do
      phase = phases.lock.find_by(revealed_at: nil) || raise(Over)
      raise(number > phase.number ? Phase::Gone : Phase::Revealed) unless phase.number == number

      flag = BoardFlag.where(phase_id: phase.id, cleared_at: nil).find_by(id: id)
      flag&.end!("dismissed", Time.current)
      flag
    end
  end
```

### 3.3 Route, controller, partial, host page

```ruby
    # The host dismisses one open flag, by its id (spec 049 D5, D9). The number is the phase the banner was drawn for.
    post "host/phases/:number/board-flags/:id/dismiss", to: "board_flag_dismissals#create", as: :game_dismiss_board_flag,
                                                         constraints: { number: %r{[^/]+}, id: %r{[^/]+} }
```

```ruby
# The host's "Dismiss" on a flag banner (spec 049 D5, D9). Host only; the flag is addressed by its id, never by its power.
class BoardFlagDismissalsController < ApplicationController
  before_action :require_host
  before_action :no_store

  def create
    return stranger!(@game) unless params[:id].to_s.match?(/\A[1-9]\d*\z/)

    phase = find_phase(@game)
    return stranger!(@game) unless phase && phase.number <= @game.current_phase.number
    return game_over! if @game.over?

    flag = @game.dismiss_board_flag!(phase.number, params[:id].to_i)
    back(flag ? "Dismissed #{helpers.power_name(flag.power)}'s flag. The board is unchanged." : "That flag was already cleared.")
  rescue Phase::Gone
    back("That phase was taken back.")
  rescue Phase::Revealed
    back("That phase was already revealed.")
  rescue Game::Over
    game_over!
  end

  private

  def back(text)
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
```

`HostsController#show`: `@flags = @over ? [] : BoardFlag.open_in(@phase)`. In `hosts/show.html.erb`, after the `reopenings/notice` line and inside the `unless @over` branch:

```erb
    <% @flags.each do |flag| %><%= render "board_flags/drift_flag", flag: flag, game: @game, phase: @phase %><% end %>
```

```erb
<%# The host page's block for one open flag (spec 049 D4): a warning banner, the note, what ends it, and the two controls. Its only writer.
    locals: flag, game, phase %>
<% name = power_name(flag.power) %>
<section class="drift-flag stack" aria-label="<%= name %>'s flag">
  <%= render "shared/banner", kind: "warning", text: safe_join([ "#{name} says the board doesn't match the table (flagged at ", table_time(flag.created_at), ")." ]) %>
  <% if flag.note %><p>Note: "<%= flag.note %>"</p><% end %>
  <p class="text-muted">Fixing a unit or supply center of <%= name %> clears this flag. Dismiss it if the board is right.</p>
  <%= link_to "Edit the board", game_position_path(game.public_id, phase.number), class: "button button--secondary" %>
  <%= button_to "Dismiss", game_dismiss_board_flag_path(game.public_id, phase.number, flag.id), class: "button button--secondary" %>
</section>
```

The spec's first hint sentence read "Fixing a {Power} unit ...", which is wrong for a power name ("a France unit"): it is now worded "Fixing a unit or supply center of {Power} clears this flag." and the spec's D4, D14 and AC-3.1 say the same (spec 049 0.3.2, approved with Gate B and committed before Phase 1).

`button_to` makes its own form with the CSRF token and a POST. `section aria-label` carries no id and no markup from the note.

The route's entry in `spec/support/secrecy_routes.rb`, with the route:

```ruby
    "POST /games/:public_id/host/phases/:number/board-flags/:id/dismiss" => { shows: :none, revealed: :none, why: "ends one open flag, by its id, for the host; shows no order (spec 049)" },
```

**Verify.** `bundle exec rspec spec/requests/order_secrecy_spec.rb spec/requests/board_flag_host_spec.rb spec/models/game_board_flag_spec.rb spec/requests/host_spec.rb spec/requests/host_own_seat_spec.rb` then `bundle exec rubocop`. **Commit:** "Show open flags to the host and let the host dismiss them (#49)".

## Phase 4: Edits end flags; the reopening and the history

**Implements** D5 (an edit), D10, D11. **Satisfies** AC-4.1 to 4.7, AC-5.1 to 5.6, AC-6.3 to 6.5.
**Files:** new `spec/models/game_board_flag_edit_spec.rb`, `spec/requests/board_flag_edit_spec.rb` (the pages after an edit), `spec/requests/board_flag_reopen_spec.rb` (the pages after a reveal and a reopening), `spec/models/game_board_flag_reopen_spec.rb` (the snapshot), `spec/models/game_board_flag_history_spec.rb`; changed `app/models/position_edit.rb`, `app/models/game.rb`, `app/models/reopening.rb`, `spec/models/game_reopen_spec.rb` (the two examples that compare the snapshot's keys), `spec/requests/reopen_over_game_spec.rb` if it compares the literal.

### 4.1 The first failing test (an edit ends the flag)

```ruby
RSpec.describe "A board edit ends the flags of the power it touches", type: :model do
  let(:game) { Game.start!(power: "germany").game }
  let!(:france) { game.take_seat!("france").first }
  let!(:england) { game.take_seat!("england").first }
  let(:add_french_army) { { "action" => "unit_added", "power" => "france", "type" => "army", "province" => "bur", "coast" => nil } }

  it "ends the flag as an edit, at the edit record's time (AC-4.1)" do
    flag = game.flag_board!(france, 1, "x")

    row = game.edit_position!(1, add_french_army)

    expect(flag.reload).to have_attributes(cleared_by: "edit", cleared_at: row.created_at)
  end
end
```

Further examples: move and remove; AC-4.2 an owner edit from England to France ends both flags and an owner set to nobody ends only the previous owner's; AC-4.3 an English unit move and a season-and-year edit leave France's flag open; AC-4.4 a refused edit and a no-change edit leave it open; AC-4.5 an edit that fails after the ending is written (a unit move whose `Seat#clear_orders!` raises, `allow_any_instance_of(Seat).to receive(:clear_orders!).and_raise(ActiveRecord::StatementInvalid)`) rolls back the ending, the record and the position together: the flag is open and the position unchanged; AC-4.6 the saved-orders clearing and the status broadcast are as in `game_position_edit_spec.rb` (the same assertions run with an open flag present); AC-4.7 a new flag after an ending leaves the old row unchanged.

### 4.2 The code

`PositionEdit` answers the powers an edit touches:

```ruby
  # The powers this edit touches (spec 049 D5): the unit's power, or both owners of a supply center; none for the season and year.
  def powers
    return [] unless detail.is_a?(Hash)

    case detail["action"]
    when "unit_added", "unit_moved", "unit_removed" then [ detail["power"] ]
    when "owner_set" then [ detail["from"], detail["to"] ].compact
    else []
    end
  end
```

`Game#edit_position!`, one line after `entry = PositionEdit.create!(...)`, inside the same transaction:

```ruby
      BoardFlag.end_open!(phase, powers: entry.powers, by: "edit", at: entry.created_at) # spec 049 D5: stand or fall with the edit
```

`Game#discard_phase!` snapshots and removes the flags with the other records:

```ruby
      "drift_flags" => rows.(BoardFlag).includes(:seat).map { |row| { "power" => row.seat.power, "at" => stamp.(row), "ended_at" => row.cleared_at&.utc&.iso8601(6), "ended_by" => row.cleared_by } }
```

and `[ StepIn, Reissue, PositionEdit, BoardFlag ].each { |model| model.where(phase_id: open.id).delete_all }` (class-level, as the others, so the model's own refusals do not apply). The over-game literal in `reopen_latest!` gains `"drift_flags" => []`. `Reopening#discarded_has_its_shape` requires the new key on every new row:

```ruby
    keys = %w[board_changes drift_flags phase seat_reissues step_ins]
    ok = discarded.is_a?(Hash) && discarded.keys.sort == keys && %w[step_ins seat_reissues board_changes drift_flags].all? { |key| discarded[key].is_a?(Array) }
```

Existing `reopenings` rows (none exist in production yet; the feature is unreleased) are never revalidated because the model is read-only after creation, so a row without the key still reads: the History partial reads only its three old lists. AC-5.3a creates such a row directly with `insert` and reads it.

`Game#board_flag_history`, matched to the shape #50 sent (spec D11), reading no note:

```ruby
  # Every board flag of this game, oldest first (spec 049 D11), in the shape #50's history reads: kind, created_at, phase, id, power, note,
  # host_only?, with the ending as three more facts. The note column is not selected, so no entry can carry it.
  def board_flag_history
    BoardFlag.joins(:phase).where(phases: { game_id: id }).select("board_flags.id, board_flags.phase_id, board_flags.seat_id, board_flags.created_at, board_flags.cleared_at, board_flags.cleared_by")
             .includes(:phase, :seat).order(:created_at, :id)
             .map { |row| BoardFlagEntry.new(row) }
  end
```

```ruby
  # One flag as a history entry (spec 049 D11): the shape #50 reads, and no note. Beside RevealEntry.
  BoardFlagEntry = Data.define(:flag) do
    delegate :id, :phase, :created_at, :cleared_at, :cleared_by, :kind, to: :flag

    def power = flag.seat.power
    def note = nil
    def host_only? = false
    def left_open? = cleared_at.nil? && !phase.open?
  end
```

`BoardFlagEntry` is defined inside `Game`, beside `RevealEntry`, so there is no second constant in `board_flag.rb` for Zeitwerk to find. `game.rb` already names `BoardFlag` for the writers.

**The tests** for the rest: `board_flag_edit_spec.rb` (request) covers the page parts of AC-4.1 to 4.3: the banner gone or kept, France's "The host changed the board at …" sentence with the form back, driven through the editor's routes; `board_flag_reopen_spec.rb` (request) covers AC-5.1 (the next phase shows no flag state and no banner), AC-5.2's pages (an open flag's banner and open state return after a reopening, an ended one stays ended), AC-5.4 (the confirmation's sentence is spec 047's, exactly), AC-5.5 (a phone posting for the removed number is the stranger response) and AC-5.6 (the History row is unchanged); `game_board_flag_reopen_spec.rb` (model) covers AC-5.1's rows (a reveal writes none, `left_open?`), AC-5.2's rows, and AC-5.3 and 5.3a (the snapshot, no note, rows removed, an old-shape row and an over game's literal); `game_board_flag_history_spec.rb` covers AC-6.3 to 6.5 (the order, the shape, `note` nil, `host_only?` false, selecting the note raises `ActiveModel::MissingAttributeError`, `host_history` and `seat_history` unchanged, no saved order read).

**Verify.** `bundle exec rspec spec/models spec/requests/board_flag_edit_spec.rb spec/requests/board_flag_reopen_spec.rb spec/requests/reopening_spec.rb spec/requests/reopen_over_game_spec.rb spec/requests/host_history_spec.rb spec/requests/position_editor_spec.rb` then `bundle exec rubocop`. **Commit:** "End flags with the edits that fix them, and keep them through a reopening (#49)".

## Phase 5: Secrecy, scans, the style guide and the documents

**Implements** D12, D13, FR-6. **Satisfies** AC-7.1 to 7.4, AC-9.1 to 9.4.
**Files:** new `spec/requests/board_flag_secrecy_spec.rb`, `spec/models/board_flag_scan_spec.rb`; changed `spec/support/secrecy_routes.rb` (two `why` texts), `app/helpers/styleguide_helper.rb`, `app/views/styleguide/show.html.erb`, `spec/requests/styleguide_spec.rb`, `spec/styles/stylesheet_rules_spec.rb`, `docs/design-system.md`, `spec/docs/design_system_spec.rb`, `spec/docs/spec_amendments_spec.rb`, `docs/specs/022-phase-lifecycle/spec.md` (1.15.0), `docs/specs/027-position-editor/spec.md` (1.3.0), `docs/specs/047-reopen-phase/spec.md` (1.1.0), `docs/specs/049-board-drift/spec.md` (0.3.2: the hint's words in D4, D14 and AC-3.1), `CHANGELOG.md`.

### 5.1 The first failing tests

The two routes were classified with their phases (2.4, 3.3). This phase edits the `why` text of `GET /games/:public_id` and `GET /games/:public_id/host` in `spec/support/secrecy_routes.rb` to say they now carry the board-check section and the flag banners, and nothing else in the table (AC-7.1).

`spec/requests/board_flag_secrecy_spec.rb`: the seat page's "Check the board" section is identical for a seat that has ordered and one that has not (AC-1.7, run through the sweep world of `order_secrecy_spec.rb`'s helpers); no page of another seat, no results page, no reveal page and no stream message carries a flag or its note (AC-3.4, AC-7.2: `Game#seat_status_message` and `results_refresh_message` are byte-identical with and without an open flag); a flag, a dismissal and an edit that ends a flag call no broadcast (`expect(Turbo::StreamsChannel).not_to receive(:broadcast_stream_to)` around the writes, for the flag and the dismissal; the edit's existing broadcast is unchanged, AC-4.6).

`spec/models/board_flag_scan_spec.rb` (AC-7.3, AC-7.4): a source scan of `app/` for a read of the flag's note, pattern `/flag\.note\b|fields\[:note\]|\["note"\]/` over `app/`, failing with the file list; the allowed files are `app/models/board_flag.rb`, `app/models/game.rb`, `app/controllers/board_flags_controller.rb`, `app/views/board_flags/_drift_flag.html.erb`, `app/views/board_flags/_check.html.erb` and `app/helpers/styleguide_helper.rb` (its sample flags are literals). The narrow pattern skips `order_choices.rb`'s and `_choice.html.erb`'s own unrelated notes; the log filter in `config/` is outside the scanned folder and is covered by AC-2.10's test.

### 5.2 The style guide, the catalog and the budget

`StyleguideHelper` gets sample flags (no database), and `styleguide/show.html.erb` gets two sections (every sample passes its own `id_prefix`, `sg-board-check-form`, `sg-board-check-open` and so on, because the page's "every id is unique" example, `styleguide_spec.rb:47`, would fail on repeats), `data-component="board-check"` (the form; an open flag; a flag ended by an edit; a dismissed one) and `data-component="drift-flag"` (with and without a note), each built through the real partials:

```ruby
  # The partials read a game's public_id, a phase's number, a position and a form path; the samples give them literals, as SAMPLE_GAME and SAMPLE_PHASE do
  # (`SAMPLE_GAME`, `SAMPLE_PHASE`, `RulesEngine.starting_position` for the board-check position, and `form_path: "#sg-board-check"`).
  SAMPLE_FLAG = Struct.new(:created_at, :cleared_at, :cleared_by, :note, :power, :id)
  SAMPLE_OPEN_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), nil, nil, "My fleet is in Gascony", "france", 1).freeze
  SAMPLE_EDITED_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), Time.utc(2026, 12, 1, 20, 50), "edit", nil, "france", 2).freeze
  SAMPLE_DISMISSED_FLAG = SAMPLE_FLAG.new(Time.utc(2026, 12, 1, 20, 42), Time.utc(2026, 12, 1, 20, 50), "dismissed", nil, "france", 3).freeze
```

`spec/requests/styleguide_spec.rb` gets the failing example first, and `board-check` and `drift-flag` are added to its `components` list (checked with `match_array`, line 5): one section each, the form in the first state, the three states' sentences, the banner with and without a note, `.unit-row--static` rows. `docs/design-system.md` replaces the "Drift check | designed with decision #35 | #49" row with two built rows, `Board check` (`.board-check`, partial `board_flags/_check`, helper `BoardCheckHelper`; the seat's section and its flag form and states) and `Drift flag` (`.drift-flag`, partial `board_flags/_drift_flag`), and says `.unit-row--static` is a `.unit-row` with no chevron; `spec/docs/design_system_spec.rb` checks both rows (AC-9.1). `spec/styles/stylesheet_rules_spec.rb` gets a measure of the one rule under its own comment, at most 400 bytes (AC-9.2), and the total-weight example is the check that the cap holds after `main` is merged; the sizes before and after go in the pull request.

### 5.3 The amendments and the CHANGELOG

Each amended spec gets a changelog row naming spec 049 and the version bump, and `spec/docs/spec_amendments_spec.rb` an example that reads it, in the shape of the existing `reopening` examples (`name_row` helper, versions as "at least"): spec 022 1.15.0 (FR-9's route table gains the two routes; the seat page gains the section and the host page the banners); spec 027 1.3.0 (D3: an edit also ends the open flags of the powers it touches, in its own transaction); spec 047 1.1.0 (D2 and D5: the snapshot gains `drift_flags`; D12: the History row does not draw them yet). The CHANGELOG gets this feature's own lines under Unreleased: one under "Added" (the board check and the flag, and that the reveal-screen warning is a follow-up), none in "Changed" or "Fixed". The pull request names the follow-up Issue for the reveal-screen warning.

**Verify.** `bundle exec rspec spec/requests spec/models spec/docs spec/styles spec/helpers spec/views` then `bundle exec rubocop` and `bundle exec brakeman -q` and `bundle exec bundler-audit check --update`. **Commit:** "Show the flag components, scan for the note and record the amendments (#49)".

## Phase 6: Screens and media

**Implements** Story 8, AC-8.1, AC-8.2. **Files:** new `spec/system/board_flag_screens_spec.rb`, `spec/system/board_flag_media_spec.rb`.

`board_flag_screens_spec.rb` (type `:system`, `with_viewport(360)`), written first and failing: the seat page with the section and each of its three states, and the host page with one and two banners, each with no sideways scroll (`document.documentElement.scrollWidth <= clientWidth`), every visible `a`, `button` and `input:not([type=hidden])` in the section at least 44 pixels tall and wide, the note field reached by its label, and the tab order the note field then the button. `board_flag_media_spec.rb` is copied from `spec/system/pr_media_example_spec.rb` (tagged `media: true`): a screenshot of the seat page with the list and form, the open state, the ended state and the host banner, and a short GIF of the loop (France flags, the host's banner appears, the host moves a French unit in the editor, France's page says the host changed the board), run with `MEDIA=1 bundle exec rspec spec/system/board_flag_media_spec.rb`.

**Verify.** `bundle exec rspec spec/system/board_flag_screens_spec.rb` (headless Chrome). After the draft pull request exists: `bin/pr-media --only spec/system/board_flag_media_spec.rb <PR number>`, and paste its Markdown under the template's "Screenshots" section before `gh pr ready`.

## Commands that prove each "Done when" item

| Done when | Proof |
|---|---|
| Every point of decision #35 holds and is tested | Phases 1 to 4's request and model specs (seat list: `board_check_spec`; flag and note: `board_flag_spec`; banner naming the power with the note: `board_flag_host_spec`; fixing through the editor, recorded: `game_board_flag_edit_spec`) |
| The boundary and secrecy specs pass | `bundle exec rspec spec/models/rules_engine_boundary_spec.rb spec/models/saved_order_boundary_spec.rb spec/models/seat_write_scan_spec.rb spec/models/status_broadcast_scan_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/board_flag_secrecy_spec.rb` |
| Full `bundle exec rspec` (system specs included), rubocop, brakeman, bundler-audit pass | `bundle exec rspec`, `bundle exec rubocop`, `bundle exec brakeman -q`, `bundle exec bundler-audit check --update` |
| The styleguide shows the new components | `bundle exec rspec spec/requests/styleguide_spec.rb spec/docs/design_system_spec.rb` |
| PR media is in the PR body | `bin/pr-media --only spec/system/board_flag_media_spec.rb <PR number>` |

## Self-review

- **Spec coverage.** FR-1 Phase 1; FR-2 Phases 2 to 4; FR-3 Phases 1 to 3; FR-4 Phases 2 and 4; FR-5 Phase 4; FR-6 Phase 5. Every AC from 1.1 to 9.4 is named by a phase above.
- **Placeholders.** None: each step shows its code or names the existing spec whose shape it copies.
- **Types.** `flag_board!(seat, number, note)`, `dismiss_board_flag!(number, id)`, `BoardFlag.end_open!(phase, powers:, by:, at:)`, `BoardFlag#end!(by, at)`, `BoardFlag.open_in(phase)`, `BoardFlag.latest_for(seat, phase)`, `BoardFlag.clean_note`, `PositionEdit#powers`, `Duties#dislodged_units`, `Game::AlreadyFlagged#flag`, `BoardFlagEntry` are defined once and used with these signatures in every phase.
- **Coordination.** #50 shares `game.rb`, `hosts/show.html.erb`, `routes.rb`, `secrecy_routes.rb`, `CHANGELOG.md`, `design-system.md`, the style-guide view and helper. Each of my edits there is a contiguous block, and the pull request that merges second merges `main` first. The history reader is matched to the shape #50 sent; its exact names come after #50's Gate B.
