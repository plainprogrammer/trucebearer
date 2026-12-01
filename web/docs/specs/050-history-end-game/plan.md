# Plan 050: The game history, and ending a game

**Spec:** `spec.md` 1.0.0 (approved; patch 1.0.1 at Gate B, below). **Branch:** `web/50-history-end-game`. Test first, with RSpec, in every phase. Commands run in `web/`; never two test runs at once.

## Goal

A game gets one history page (`/games/:id/history`) that every seat and the host can open: a timeline of revealed phases, each linking to its existing results page, an event log under each phase (step-ins, reissues, board changes, reopenings, draws), the final standings, and the results each reopening replaced. The host can declare a draw (`/games/:id/host/phases/:number/draw`): one append-only `draws` row, the open phase removed after a warning, reversible only by reopening. The host page's History section moves to the history page.

## Order of work and what each phase proves

| Phase | Delivers | First failing test |
|---|---|---|
| 1. The draw record and its transaction | `draws` table, `Draw`, `Game#declare_draw!` (every refusal read uncached under the lock), `draw_refusal`, the draw's withdrawn rule | `spec/models/game_draw_spec.rb` AC-4.1 |
| 2. The event sources and the history page | `HISTORY_SOURCES`, `GameHistory`, `HistoriesController`, timeline and event-log partials, the host page's History moves, links in and back | `spec/requests/history_spec.rb` AC-1.1 |
| 3. The draw's pages, the game-over words and the standings | `DrawsController`, confirmation, host entry, `game_over_text`, `Game#standings`, `.sc-table` partial on three pages, the drawn-game reopening sentence | `spec/requests/draw_spec.rb` AC-4.1 and AC-4.2 |
| 4. The replaced results | `PhaseResults` from a reopening's record, `ReplacedResultsController`, view, row link | `spec/requests/replaced_results_spec.rb` AC-6.1 |
| 5. The three components | CSS (measured), styleguide, design-system rows | `spec/requests/styleguide_spec.rb` (new examples) and the weight spec |
| 6. Secrecy, scans and the older specs | route table, sweep world, boundary scans, amendment rows, CHANGELOG, older specs moved off the host page's History | `spec/requests/order_secrecy_spec.rb` (route table fails first) |
| 7. Screens and media | system specs at 360 px, the media-tagged flow, `bin/pr-media` | `spec/system/history_screens_spec.rb` |

**Stylesheet.** `main` carries 33,833 bytes against the cap of 34,816 (983 free); #48 (PR #167) adds about 65, leaving about 918. A prototype of the three components, sharing `.list`'s box and `.list__row`, measured 792 bytes plus about 60 for the shared selectors, about 850. Phase 5 writes the real rules, runs `wc -c` on all CSS files before and after, and records both numbers in the PR. If the real total does not fit, I stop and ask with the numbers; I do not raise the cap (`spec/styles/stylesheet_rules_spec.rb`, 34 KB).

**Spec patch 1.0.1, recorded at Gate B (no change of behavior), for what the plan decides that the spec text does not say:**
1. D4: a new kind of event is one template per kind (`histories/entries/_<kind>.html.erb`, chosen by the entry's `kind`), not "a branch of the event-log row partial", so #49 adds a file and edits no shared partial. The three additions stay three: a reader in `HISTORY_SOURCES`, a place in `SEAT_HISTORY_ORDER`, a template. The row's `li.event-log__row` is written by `_event_log` alone; a template writes only what is inside it.
2. D11: the history for a viewer is a read model, `GameHistory`, and the viewer check is a concern, `ReadingAccess`; the replaced-results view is `replaced_results/show`; the history page has no step-in bar and shows no game name (spec 121 allows the name on the home and host pages only).
3. AC-4.10 and D7: in a drawn game the seat page, the host page and the last results page say "Game over: the table agreed a draw."; the history says it by the draw's row, and does not draw the line twice.
4. D3: the seat page's history link shows once a phase has been revealed; the last results page's game-over line carries no history link of its own (the page's back link serves, AC-1.8).
5. D5: the confirmation's last line says that reopening the latest phase takes the draw back; the host's link reads "Declare a draw after <title>"; `Game#host_history` also lists draws.
6. Spec 022's FR-9 route table gets the four new routes, as specs 042, 047 and 051 did for theirs (AC-9.3).

## Pre-implementation gates

- **Simplicity:** one table, one model (`Draw`), one read model (`GameHistory`, beside `PhaseResults`), three controllers (`HistoriesController`, `DrawsController`, `ReplacedResultsController`), a handful of partials. No service object, no gem, no JavaScript.
- **Anti-abstraction:** the draw's transaction is `Game#declare_draw!` beside `reopen_latest!` and reuses its private `discard_phase!`; nothing is wrapped. `GameHistory` exists because the page's selection rules (who sees which entry) would otherwise bloat `game.rb`, and it holds no query of its own beyond `Game`'s.
- **Integration first:** the record and the transaction (Phase 1) are proved against the real schema, with the real concurrency pattern of `reopen_latest!`, before any page exists.

## Phase 1: The draw record and its transaction

**Implements** D5 (the transaction, the refusal order), D6 (the record, the withdrawn rule). **Satisfies** AC-4.1, 4.4 (model half), 4.8, 4.9, 4.12 (model half), 5.3, 5.4.
**Files:** new `db/migrate/20261201150000_create_draws.rb`, `app/models/draw.rb`, `spec/models/game_draw_spec.rb`, `spec/models/draw_spec.rb`; changed `db/schema.rb`, `app/models/game.rb`, `app/models/reopening.rb` (the two shape constants), `spec/models/reopening_boundary_spec.rb` (allow `draw.rb`'s `phase.reopenings`).

**Known latent issue, not changed here:** `Game#reopen_latest!` (spec 047) re-runs `phases.find_by(number:)` and `history.last` inside its transaction, which the controller already asked in the same request, so the same cached read applies to it. It is spec 047's code, merged, and out of this Issue's scope; it is named in the pull request and offered to the maintainer as a follow-up.

### 1.1 Tests first

`spec/models/game_draw_spec.rb` (written and run red before any code), in the shape of `game_reopen_spec.rb`:

```ruby
RSpec.describe "Game#declare_draw! (spec 050 D5, D6)" do
  # setup: a game with phase 1 revealed, phase 2 open holding orders from two seats and one step-in (helpers of spec/support/game_flow.rb)
  it "ends the game: the open phase and its orders, submissions and step-ins are gone, one draws row names it (AC-4.1)" do
    draw = game.declare_draw!(1)
    expect(game).to be_over
    expect(game.phases.pluck(:number)).to eq([ 1 ])
    expect(SavedOrder.where(phase_id: phase_two_id)).to be_empty
    expect(draw.discarded["phase"]["number"]).to eq(2)
    expect(draw.discarded["step_ins"].size).to eq(1)
    expect(draw.position).to eq(phase_two_position)
    expect(draw.reopenings_before).to eq(0)
    expect(game.victory).to be_nil
  end

  it "refuses in D5's order and writes nothing (AC-4.4): over, chain, none revealed, not latest" do
    expect(fresh_game.draw_refusal(1)).to eq(:none_revealed)
    expect(game.draw_refusal(0)).to eq(:not_latest)   # a number that is not the latest revealed phase
    # after a reopening of phase 1 while phase 2 is gone: chain
    # after a draw: :over
  end

  it "reads its refusals from the database under the lock, not from the query cache (AC-4.4, AC-4.9)" do
    ActiveRecord::Base.cache do
      game.draw_refusal(1) # warms the cache for open_phase and history, as DrawsController#find_target does in the same request
      ActiveRecord::Base.uncached(dirties: false) do # the removal another thread would make, without clearing this thread's warmed cache
        removed = game.phases.find_by(number: 2)
        [ StepIn, Reissue, PositionEdit ].each { |model| model.where(phase_id: removed.id).delete_all } # as discard_phase! does, so no foreign key stops the destroy
        removed.discard_orders!
        removed.destroy!
      end
      expect { game.declare_draw!(1) }.to raise_error(Game::DrawRefused) { |error| expect(error.reason).to eq(:over) }
    end
    expect(Draw.count).to eq(0)
  end

  it "makes the second of two draws a refusal under the lock and writes one row (AC-4.4)"
  it "rolls everything back when the record's write raises, and swallows nothing (AC-4.8)"
  it "is a draw's withdrawn rule: more reopenings than the row says (AC-5.3), at one frozen instant"
  it "meets a reveal in either order and leaves one open phase or none (AC-4.9)"
end
```
Each `it` above is written out in full before its code (RSpec bodies are in the commit); `draw_spec.rb` covers the shape check (`discarded` keys) and append-only (`update` and `destroy` raise, AC-5.4).

### 1.2 The migration and the model

```ruby
class CreateDraws < ActiveRecord::Migration[8.1]
  def change
    create_table :draws do |t|
      t.references :phase, null: false, foreign_key: true
      t.integer :reopenings_before, null: false   # how many reopenings the phase had when declared (D6)
      t.json :discarded, null: false              # the removed phase's number, title and records, spec 047 D5's shape: no order, no count, no token
      t.text :position, null: false               # the removed phase's position, the hash form (RulesObjectType.position)
      t.datetime :created_at, null: false
    end
  end
end
```

```ruby
# One time the host declared the game a draw (spec 050 D5, D6). Append-only. It holds what the removed phase held that is not secret and its
# position, never an order, a count of orders or a token. A draw is withdrawn when its phase has more reopenings than it had then.
class Draw < ApplicationRecord
  belongs_to :phase

  attribute :position, RulesObjectType.position
  attr_writer :reopenings_now # set by Game when it loads a game's draws, so the history asks no query for each

  validate :discarded_has_its_shape

  def readonly? = persisted? || super
  def kind = :draw
  def host_only? = false

  def withdrawn? = (@reopenings_now || phase.reopenings.count) > reopenings_before
  def rank = (2 * reopenings_before) + 1 # at one instant a draw sorts just before its phase's next reopening (D4)

  private

  # The snapshot's shape is the reopening's (Reopening::DISCARDED_KEYS, one list for both), so a record that gains a key (board drift, #49) changes it once.
  def discarded_has_its_shape
    ok = discarded.is_a?(Hash) && discarded.keys.sort == Reopening::DISCARDED_KEYS && Reopening::DISCARDED_LISTS.all? { |key| discarded[key].is_a?(Array) }
    errors.add(:discarded, "has the wrong shape") unless ok
  end
end
```
`Reopening` gains the two constants (`DISCARDED_KEYS = %w[board_changes phase seat_reissues step_ins].freeze`, `DISCARDED_LISTS = %w[step_ins seat_reissues board_changes].freeze`) and its own validation reads them, so there is one shape.

### 1.3 `Game#declare_draw!` and `draw_refusal`

In `app/models/game.rb`, beside `reopen_latest!` (reusing its private `discard_phase!`, whose snapshot is the shape `Draw` checks):

```ruby
class DrawRefused < StandardError # reason: :over, :chain, :none_revealed or :not_latest (spec 050 D5)
  attr_reader :reason

  def initialize(reason)
    @reason = reason
    super(reason.to_s)
  end
end

def draw_history = Draw.joins(:phase).where(phases: { game_id: id }).includes(:phase).order(:id)

# The latest draw of this game that stands, or nil (spec 050 D6): a draw is withdrawn by a reopening of its phase, and only the latest can stand.
def draw
  entry = draw_entries.last
  entry unless entry.nil? || entry.withdrawn?
end

# The first reason a draw after phase `number` can't be declared now, in D5's order, or nil. declare_draw! reads it again under the lock.
def draw_refusal(number)
  open = open_phase
  return :over unless open
  return :chain if open.reopened?

  latest = history.last
  return :none_revealed unless latest

  :not_latest unless latest.number == number
end

# The latest revealed phase when a draw can be declared after it now: not in a game that is over, and not while the open phase is a reopened one.
def declarable_phase = (history.last if draw_refusal(history.last&.number.to_i).nil?)

def declare_draw!(number)
  row = transaction do
    phases.lock.find_by(revealed_at: nil) # the lock every writer of a phase takes
    # Everything below is read uncached: the controller asked the same questions in this request, and the query cache would answer them again from before
    # the lock, which is the stale read that two taps (or a reveal) could exploit. A locked query skips the cache, a plain one does not.
    self.class.uncached do
      reason = draw_refusal(number)
      raise DrawRefused.new(reason) if reason

      open = open_phase
      target = history.last
      position = open.position
      snapshot = discard_phase!(open)
      Draw.create!(phase: target, reopenings_before: target.reopenings.count, discarded: snapshot, position: position)
    end
  end
  broadcast_results_refresh # every phone reloads (spec 025 D3); an over game has no status list to update, so no status message
  row
end
```
`draw_entries` (the draws with `reopenings_now` set from one grouped count) is defined in Phase 2 with the other sources; Phase 1 adds it first so the withdrawn rule is testable.

### 1.4 Verification

The cache example is run once with `self.class.uncached` removed from `declare_draw!` and must fail (a second `draws` row is not written, but the stale open phase is discarded and the example raises something other than `:over`); then the wrapper goes back. A test that is never red proves nothing.

`bundle exec rspec spec/models/game_draw_spec.rb spec/models/draw_spec.rb spec/models/game_reopen_spec.rb spec/models/reopening_boundary_spec.rb` green; the reopen specs prove nothing of spec 047 changed.

## Phase 2: The event sources and the history page

**Implements** D1, D2, D3, D4 (all), D10. **Satisfies** AC-1.1 to 1.8, 2.1 to 2.8, AC-8.3.
**Files:** new `app/models/game_history.rb`, `app/controllers/histories_controller.rb`, `app/controllers/concerns/reading_access.rb`, `app/views/histories/show.html.erb`, `app/views/histories/_timeline.html.erb`, `app/views/histories/_event_log.html.erb`, `app/views/histories/entries/_step_in.html.erb`, `_reissue.html.erb`, `_position_edit.html.erb`, `_reopening.html.erb`, `_draw.html.erb`, `spec/requests/history_spec.rb`, `spec/models/game_history_spec.rb`; changed `app/models/game.rb`, `step_in.rb`, `reissue.rb`, `position_edit.rb`, `reopening.rb` (each gets `host_only?`; `Reopening` gets `ordinal` and `rank`), `config/routes.rb`, `app/views/hosts/show.html.erb`, `app/views/games/show.html.erb`, `app/views/shared/_game_over.html.erb`, `app/views/results/show.html.erb`, `app/views/host_results/show.html.erb`, `app/controllers/hosts_controller.rb`; removed `app/views/step_ins/_history.html.erb`.

### 2.1 Tests first

`spec/requests/history_spec.rb` (red first): AC-1.1 (phases 1 and 2 revealed, 3 open; newest first; links), AC-1.2, AC-1.3, AC-1.4, AC-1.5, AC-1.6, AC-2.1 to 2.6, 2.8. `spec/models/game_history_spec.rb`: the selection rules (who sees which entry) against a built game, and AC-2.7 with a test source:

```ruby
it "lets a new source join through the three additions (AC-2.7)" do
  flag = Struct.new(:kind, :created_at, :phase, :id, :host_only?, keyword_init: true)
  stub_const("Game::HISTORY_SOURCES", Game::HISTORY_SOURCES + [ :flag_entries ])
  stub_const("Game::SEAT_HISTORY_ORDER", Game::SEAT_HISTORY_ORDER.merge(flag: 9)) # its own place, so no tie decides the order
  Game.class_eval { define_method(:flag_entries) { [ flag.new(kind: :flag, created_at: Time.utc(2026, 12, 1), phase: history.first, id: 1, host_only?: false), flag.new(kind: :flag, created_at: Time.utc(2026, 12, 1), phase: history.first, id: 2, host_only?: true) ] } }
  begin
    expect(GameHistory.new(game, host: false).timeline.last.entries.map(&:id)).to eq([ 1 ]) # a seat gets the first only
    expect(GameHistory.new(game, host: true).timeline.last.entries.map(&:id)).to eq([ 1, 2 ])
  ensure
    Game.class_eval { remove_method(:flag_entries) }
  end
end
```
The rendering half (a template for the new kind) is a request example in `history_spec.rb`: it prepends a temporary view path with `histories/entries/_flag.html.erb` to `HistoriesController` and resets the view paths afterwards. `spec/requests/history_spec.rb` also holds AC-8.3: the same query count at 5 and at 60 revealed phases (a `ActiveSupport::Notifications` counter over `sql.active_record`, ignoring `SCHEMA`); both games hold at least one step-in, one reissue, one board change, one reopening and one draw, because `includes` skips its preload query when there are no rows and the counts would differ for the wrong reason.

### 2.2 The sources, the kind order and the rank

In `game.rb`, `host_history` is rebuilt on a list of sources (the reveals stay a source, so the host page's old rows are all still there; the history page leaves them to the timeline):

```ruby
HISTORY_SOURCES = %i[reissue_history step_in_history board_flag_history position_edit_history reveal_entries reopening_entries draw_entries].freeze
SEAT_HISTORY_ORDER = { reissue: 0, step_in: 1, board_flag: 2, position_edit: 3, reveal: 4, reopening: 5, draw: 5 }.freeze # edited in place (game.rb:166): a draw and a reopening share a place and are told apart by their rank; :board_flag_history is #49's reader (spec 1.0.3), and its flag reads before the edit that ends it

def reveal_entries = history.map { |revealed| RevealEntry.new(phase: revealed) }

# Each reopening carries its number among its phase's reopenings (1 for the first), the rank that orders it against a draw (spec 050 D4) and the number
# the replaced-results link uses (D9). One query.
def reopening_entries
  reopening_history.to_a.group_by(&:phase_id).each_value { |rows| rows.each_with_index { |row, index| row.ordinal = index + 1 } }.values.flatten
end

# The draws, each told how many reopenings its phase has now, from one grouped count.
def draw_entries
  counts = Reopening.joins(:phase).where(phases: { game_id: id }).group(:phase_id).count
  draw_history.to_a.each { |row| row.reopenings_now = counts.fetch(row.phase_id, 0) }
end

def history_entries
  HISTORY_SOURCES.flat_map { |source| send(source).to_a }
                 .sort_by { |entry| [ entry.created_at, entry.phase.number, SEAT_HISTORY_ORDER.fetch(entry.kind), entry.try(:rank).to_i, entry.id ] }
end
alias_method :host_history, :history_entries # spec 026 D11's name, kept: game_host_history_spec reads it
```
`RevealEntry` gains `def host_only? = false`; the three record models and `Reopening` gain `def host_only? = false`; `Reopening` gains `attr_accessor :ordinal` and `def rank = 2 * ordinal.to_i`. (`seat_history` stays: it is specs 026 and 027's named reader, three specs read it (`game_host_history_spec.rb:30`, `game_position_edit_spec.rb:231-242`, `game_spec.rb:209`) and it costs nothing. The comment on `broadcast_results_refresh` and the scan in `status_broadcast_scan_spec.rb` name the draw as a third caller in Phase 6.)

### 2.3 `GameHistory`, the selection rules

```ruby
# What one viewer reads on the history page (spec 050 D1, D2, D4). It selects from Game#history_entries and asks no query of its own.
class GameHistory
  Item = Data.define(:phase, :entries)

  def initialize(game, host:)
    @game = game
    @host = host
  end

  attr_reader :game

  def host? = @host

  # The draw that stands, shown first, outside any phase (D4), or nil.
  def standing_draw = @standing_draw ||= game.draw

  # Entries a viewer may see. The reveals are the timeline's rows, not events; a seat sees no host-only entry and nothing of an open phase;
  # the standing draw is shown above, not under a phase.
  def entries
    @entries ||= game.history_entries.reject do |entry|
      entry.kind == :reveal || standing?(entry) || (entry.host_only? && !host?) || (!host? && entry.phase.open?)
    end
  end

  # The host's block of the open phase: its own events and, when it was reopened, that reopening's row and any withdrawn draw of it.
  def open_block = @open_block ||= host? ? entries.select { |entry| entry.phase.open? } : []

  # The revealed phases, newest first, each with its events oldest first.
  def timeline
    @timeline ||= begin
      by_phase = entries.reject { |entry| entry.phase.open? }.group_by { |entry| entry.phase.id }
      game.history.reorder(number: :desc).map { |phase| Item.new(phase: phase, entries: by_phase.fetch(phase.id, [])) }
    end
  end

  def empty? = timeline.empty? && open_block.empty? && standing_draw.nil?

  private

  # `Game#draw` and `Game#history_entries` each load the draws, so the standing draw is matched by id, never by identity (AC-4.13 proves it is listed once).
  def standing?(entry) = entry.kind == :draw && entry.id == standing_draw&.id
end
```

### 2.4 The route, controller and views

```ruby
get "history", to: "histories#show", as: :game_history   # inside the games scope, next to "host"
```
```ruby
# What every seat and the host may read of the game so far (spec 050 D1). Never a stepped-in page: it has no :power in its path.
class HistoriesController < ApplicationController
  include ReadingAccess

  before_action :require_reader
  before_action :no_store

  def show
    @history = GameHistory.new(@game, host: @host)
    @over = @game.over?
  end
end
```
```ruby
# The viewer of a reading page (spec 050 D1, D9): the host cookie, even when the browser also holds a seat cookie, else a seat cookie, else a stranger.
module ReadingAccess
  private

  def require_reader
    @game = find_game
    @host = !!(@game && host?(@game))
    @seat = @game && seat_of(@game)
    stranger!(@game) unless @host || @seat
  end
end
```
Views: `histories/show` (the heading "Game history", never the game's name; the standing draw's row first, or the game-over line when the game ended by a solo victory, then the standings, the host's open block, `render "histories/timeline"`; carrying the hooks `data-history` on the page's wrapper, `data-open-block`, `data-timeline` on the list and `data-event-log` on each event list, which the moved specs select instead of `[data-seat-history]`), `_timeline` (`ol.timeline`, each phase a `li` holding `a.list__row` to the host's or the seat's results page and a nested `render "histories/event_log", entries:`), `_event_log` (`ul.event-log`, each `li.event-log__row` renders `"histories/entries/#{entry.kind}"` with `entry:` and `host:`; the row's `li` and the nested list are written here only), and one template per kind: step-in "`<power badge> stepped in <time>`", reissue, position edit ("board changed: …", `position_edit_text`), reopening (words, "it had been revealed at", the removed phase's title, and for the host only the removed phase's lines and the "Results it replaced" link of Phase 4), draw (the draw's words, withdrawn marking, the removed lines for the host). The words are the ones the removed `step_ins/_history` used, so the old rows read as before.

### 2.5 The links, and the host page's History moves

- `hosts/show.html.erb`: remove `render "step_ins/history"`, add `link_to "Game history", game_history_path(@game.public_id), class: "button button--secondary"` in the Host section (always). `app/views/step_ins/_history.html.erb` is deleted.
- `games/show.html.erb`: the same link, when `@game.history.exists?`.
- `shared/_game_over.html.erb` takes a `history_link` local (true by default) and adds the link; the history page and the results pages render it with `false` (the results pages' own back link serves, so a page never has two); `results/_section` passes the local through to the partial (`results/_section.html.erb:9`).
- `results/show` and `host_results/show` add a "Game history" back link (AC-1.8). `GameHistory` and the history page never call `load_step_in`, so a stepped-in host sees no step-in bar there.

### 2.6 Verification

`bundle exec rspec spec/requests/history_spec.rb spec/models/game_history_spec.rb spec/models/game_host_history_spec.rb`. The specs that read the host page's History move to `/history` in this phase, each keeping its assertion about the rows (and the host page's own assertion that the section is gone, AC-1.7): `host_history_spec`, `reissue_history_spec`, `reopening_spec`, `step_in_notices_spec`, `position_notice_spec`, `reveal_post_spec`, `results_spec`, `host_results_spec`, `phase_pages_spec`; the system specs `step_in_screens_spec.rb:92-99`, `position_editor_screens_spec.rb:110-114` and `reopen_screens_spec.rb:42`; `order_secrecy_spec.rb:129-143` and `:573-581` (secrecy assertions about the rows: they move to the history page, they are not deleted); and `step_in_boundary_spec.rb:49-55`, which expected `host_history` to be read only by `step_ins/_history.html.erb` and now expects no view, controller or helper to read it (an empty list: the scan globs only `app/{views,controllers,helpers}`) (found with `grep -rln "data-seat-history\|host_history\|History" spec`; the list is re-run before the phase is called done).

## Phase 3: The draw's pages, the game-over words and the standings

**Implements** D5 (routes, pages, banners), D7, D8. **Satisfies** AC-3.1 to 3.5, 4.2, 4.3, 4.5, 4.6, 4.7, 4.9 (page half), 4.10, 4.11 (the system half is Phase 7), 4.12, 4.13, 4.14, 5.1, 5.2.
**Files:** new `app/controllers/draws_controller.rb`, `app/views/draws/show.html.erb`, `app/views/shared/_standings.html.erb`, `spec/requests/draw_spec.rb`, `spec/requests/standings_spec.rb`; changed `config/routes.rb`, `app/models/game.rb` (`standings`), `app/helpers/game_over_helper.rb`, `app/views/hosts/show.html.erb`, `app/views/games/show.html.erb`, `app/views/histories/show.html.erb`, `app/views/reopenings/show.html.erb`, `app/controllers/hosts_controller.rb`.

### 3.1 Tests first

`spec/requests/draw_spec.rb`: AC-4.1 (POST, 303, banner, no count), AC-4.2, AC-4.3, AC-4.4 (the four banners in order and the stranger responses), AC-4.5 (the host page's entry), AC-4.6, AC-4.7 (forgery), AC-4.10 (every route spec 046 AC-7.5 lists in a drawn game), AC-4.12 (the test cable adapter), AC-4.13, AC-5.1, AC-5.2. `spec/requests/standings_spec.rb`: AC-3.1 to 3.5 and AC-4.14. `draw_spec.rb` also holds AC-5.3's page half: a draw withdrawn, the phase revealed again with a corrected order that names a winner, and every page reads "won with" and not "agreed a draw".

### 3.2 Routes and controller

```ruby
get "host/phases/:number/draw", to: "draws#show", as: :game_draw, constraints: { number: %r{[^/]+} }
post "host/phases/:number/draw", to: "draws#create", as: nil, constraints: { number: %r{[^/]+} }
```
```ruby
# The host's confirmation page for ending the game by a draw the table agreed, and the draw itself (spec 050 D5). The number is the latest revealed
# phase, as a reveal's and a reopening's is, so a stale tap can never end the game after a different phase than the one on the host's screen.
class DrawsController < ApplicationController
  SENTENCES = {
    over: "The game is already over.",
    none_revealed: "Reveal a phase before declaring a draw.",
    not_latest: "The game has moved on. Check the host page and try again."
  }.freeze

  before_action :require_host
  before_action :find_target
  before_action :no_store # the warning holds a total of saved orders (spec 047 D4), set after the access checks

  def show
    @preview = @game.reopen_preview
  end

  def create
    @game.declare_draw!(@phase.number)
    flash[:banner] = { "kind" => "info", "text" => "The game ended in a draw." }
    redirect_to game_host_path(@game.public_id), status: :see_other
  rescue Game::DrawRefused => error # a race lost to a reveal, a reopening or another draw: the same banners
    refuse(error.reason)
  end

  private

  # A number that is not plain, or names no phase or one after the current phase, is the stranger response; every other refusal is a banner.
  def find_target
    @phase = find_phase(@game)
    return stranger!(@game) unless @phase && @phase.number <= @game.current_phase.number

    reason = @game.draw_refusal(@phase.number)
    refuse(reason) if reason
  end

  def refuse(reason)
    open = @game.open_phase # nil when a reveal or a draw that ended the game landed since the check
    text = reason == :chain && open ? "Reveal #{open.title} again before declaring a draw." : SENTENCES.fetch(reason == :chain ? :over : reason)
    flash[:banner] = { "kind" => "info", "text" => text }
    redirect_to game_host_path(@game.public_id), status: :see_other
  end
end
```
`draws/show.html.erb` is `shared/confirm` (danger) titled "Declare a draw": the game ends, the results of every phase stay, no phase can be ordered after it, every phone is told, and `"#{@preview.title} will be removed. #{reopen_count_sentence(@preview)}"` (`ReopeningsHelper`, spec 047 D4's words, reused unchanged), and a line that reopening the latest phase takes the draw back.

### 3.3 Host entry, game-over words, standings

- `HostsController#show`: `@declarable = @game.declarable_phase`. `hosts/show`: `link_to "Declare a draw after #{@declarable.title}", game_draw_path(@game.public_id, @declarable.number), class: "button button--secondary" if @declarable`, in the Host section, outside the `unless @over` block (`declarable_phase` is nil in an over game).
- `game_over_helper.rb`: `return "Game over: the table agreed a draw." if game.draw` before the victory read. `histories/show` draws the standing draw's row and does not draw `shared/game_over` when `game.draw` is set (D7), and draws it (history link off) for a solo victory.
- `Game#standings` (a `Data` row `Standing = Data.define(:power, :centers, :units)`):

```ruby
def standings
  return nil unless over?

  last = phases.last
  position = draw&.position || (last&.adjudication && RulesEngine.next_phase(last.adjudication.position).position)
  return nil unless position

  hash = position.to_h # the hash form (spec 050 AC-7.4), whose `ownership` maps a center to its owner and whose `units` excludes the dislodged
  rows = RulesEngine.powers.map { |power| power.id.to_s }.map do |id|
    Standing.new(power: id, centers: hash["ownership"].count { |_, owner| owner.to_s == id }, units: hash["units"].count { |unit| unit["power"] == id })
  end
  rows.each_with_index.sort_by { |row, index| [ -row.centers, index ] }.map(&:first)
end
```
(`units` excludes a retreat position's `dislodged_units`, which the gem holds apart, as spec D7 says.)
- `shared/_standings.html.erb` draws `table.sc-table` (caption "Final standings", header row Power, Supply centers, Units; a row with no center and no unit says "Out"), through `power_badge`. It is rendered by `games/show` and `hosts/show` in their `@over` branches, below the game-over line, and by `histories/show` when over.
- `reopenings/show.html.erb`: the `else` branch becomes `<% elsif @game.draw %>` the draw sentence (spec D8), else the winner sentence.

### 3.4 Verification

`bundle exec rspec spec/requests/draw_spec.rb spec/requests/standings_spec.rb spec/requests/over_game_spec.rb spec/requests/reopen_over_game_spec.rb spec/requests/reopening_spec.rb`.

## Phase 4: The replaced results

**Implements** D9. **Satisfies** AC-6.1 to 6.4.
**Files:** new `app/controllers/replaced_results_controller.rb`, `app/views/replaced_results/show.html.erb`, `spec/requests/replaced_results_spec.rb`, `spec/models/phase_results_replaced_spec.rb`; changed `config/routes.rb`, `app/models/phase_results.rb`, `app/models/phase.rb` (`replaced_by`), `app/views/histories/entries/_reopening.html.erb`, `spec/models/results_boundary_spec.rb` (it globs only `app/views/{results,host_results}`: add `replaced_results` and the controller).

### 4.1 Tests first

`spec/requests/replaced_results_spec.rb`: AC-6.1 (the record's results equal, in hash form, to what phase 1 had when reopened; the position they came from; the two times; no changed marker; the host's view has no dislodged banners), AC-6.2 (two reopenings, two pages), AC-6.3 (`01`, `1.5`, `abc`, a missing reopening, an unknown phase, a stranger, another game's host), AC-6.4 (a phase open again: the stranger response for everyone).

### 4.2 `PhaseResults` from a record

```ruby
def initialize(phase, replaced: nil)
  raise ArgumentError, "results are only for a revealed phase" if phase.open?

  @phase = phase
  @replaced = replaced # a reopening's record: the results it replaced and the position they came from (spec 050 D9)
  @hash = (replaced || phase).then { |source| (replaced ? source.results : source.adjudication).to_h }
end

def reopening # a replaced set carries no changed marker; the memo of the original stays
  return @reopening if defined?(@reopening)

  @reopening = @replaced ? nil : phase.reopenings.last
end
```
`starting_units` reads `(@replaced&.position || phase.position).to_h`. A `phase_results_replaced_spec` proves the rows of a replaced set equal the rows the phase's own results had before the reopening.

### 4.3 The route and controller

```ruby
get "phases/:number/replaced/:reopening", to: "replaced_results#show", as: :game_replaced_results, constraints: { number: %r{[^/]+}, reopening: %r{[^/]+} }
```
```ruby
class ReplacedResultsController < ApplicationController
  include ReadingAccess

  before_action :require_reader
  before_action :find_record_or_stranger
  before_action :no_store

  def show
    @results = PhaseResults.new(@phase, replaced: @record)
  end

  private

  # The number is plain and short (a long one would overflow the bind and be a 500, not the stranger response, AC-6.3).
  def find_record_or_stranger
    @phase = find_phase(@game)
    index = params[:reopening].to_s.match?(/\A[1-9]\d{0,8}\z/) ? params[:reopening].to_i : nil
    @record = @phase && !@phase.open? && index && @phase.replaced_by(index) # the record is reached through Phase, so no controller names `reopenings`
    stranger!(@game) unless @record
  end
end
```
The view is `results/section` (kind `:host` or `:seat` by `@host`, `banners: false`, `game_over: false`) under a paragraph: "These are the results revealed at <time> and replaced when the host reopened the phase at <time>." The reopening row's link is `game_replaced_results_path(game.public_id, entry.phase.number, entry.ordinal)`, drawn only when `entry.phase` is revealed (it always is in a seat's history and in the timeline; the host's open block draws none).

`Phase#replaced_by(index)` is `reopenings.to_a[index - 1]` (spec 047's association, ordered by id, in `phase.rb`, which the boundary scan already allows). The page's view also carries the back link to the history (AC-1.8), and the history link of a reopening row is drawn only for a revealed phase. Phase 4's tests include AC-1.8 and a 20-digit reopening number (the stranger response, not a 500). If #48's `results/_section` has landed on `main` when this merges (it builds absence notes from the phase's current results), the replaced page passes the section a flag that suppresses them, since they would describe the current results and not the replaced ones.

### 4.4 Verification

`bundle exec rspec spec/requests/replaced_results_spec.rb spec/models/phase_results_spec.rb spec/models/phase_results_changes_spec.rb spec/models/phase_results_replaced_spec.rb spec/requests/reopened_results_spec.rb`.

## Phase 5: The three components

**Implements** the design system rows, D2, D4, D7. **Satisfies** AC-9.1, 9.2, 9.5.
**Files:** changed `app/assets/stylesheets/components.css`, `app/views/styleguide/show.html.erb`, `app/helpers/styleguide_helper.rb` (sample data), `docs/design-system.md`, `spec/requests/styleguide_spec.rb`, `spec/docs/design_system_spec.rb`, `spec/styles/stylesheet_rules_spec.rb` (only if the cap moves, which needs the maintainer's word).

### 5.1 Tests first

`spec/requests/styleguide_spec.rb`: a section each for `[data-component=timeline]`, `[data-component=event-log]` (with a nested host-only list) and `[data-component=sc-table]`; a scan that `class="…timeline"`, `event-log` and `sc-table` are written only by `histories/_timeline`, `histories/_event_log` and `shared/_standings` (the pattern of the `changed-marker` scan). `spec/docs/design_system_spec.rb`: the three catalog rows say "(built)" with "#50" and name their partials, and are no longer rows of the 1.0 table.

### 5.2 The CSS

The three components share the list's box and rows rather than restate them: `.timeline` and `.event-log` join `.list` and `.seat-status` in the box and separator selectors; a timeline item holds an `a.list__row` and a nested `.event-log`; an event row is a wrapping flex row; `.sc-table` is a collapsed table with tabular figures and its last column right-aligned. The first draft (792 bytes before the shared selectors; tokens only, no hex, no `px` font size, no `url(`):

```css
  /* ---- Timeline, event log (#50): the list's box; an event row wraps, so a long line never scrolls sideways ---- */
  .event-log__row { display: flex; flex-wrap: wrap; align-items: baseline; gap: var(--space-1) var(--space-3); padding: var(--space-2) var(--space-4); }
  /* ---- Supply-center table (#50): final standings ---- */
  .sc-table { width: 100%; border-collapse: collapse; font-variant-numeric: tabular-nums; }
  .sc-table th, .sc-table td { padding: var(--space-2) var(--space-3); border-bottom: var(--border-width) solid var(--color-border); text-align: start; }
  .sc-table td:last-child { text-align: end; }
```
(The file uses its existing one-declaration-per-line layout; the draft is shown short. Expanded, with the shared selectors, the nested event log inside a timeline item and the host-only nested list, it is about 750 to 850 bytes against about 917 free.) The style guide's own cap is 6 KB (`stylesheet_rules_spec.rb:86`) and its sample additions are checked against it. The scan of who writes `timeline`, `event-log` and `sc-table` allows `histories/_timeline`, `histories/_event_log` and `shared/_standings` only, which is why the per-kind templates write no `event-log` class. Measure: `wc -c app/assets/stylesheets/*.css` before and after; the weight spec and the style guide's cap hold; both numbers go in the PR. If the total passes 34,816, stop and ask.

### 5.3 The style guide and the catalog

`styleguide/show` draws each component through its partial with sample data from `StyleguideHelper` (sample entries are plain structs of the entry shape, never a record). `docs/design-system.md`: the two catalog rows become "Timeline, event log | `.timeline` (partial `histories/_timeline`), `.event-log` (partial `histories/_event_log`) | #50 (built)" and "Supply-center table | `.sc-table` (partial `shared/_standings`; final standings) | #50 (built)", with a sentence each on what they hold.

### 5.4 Verification

`bundle exec rspec spec/requests/styleguide_spec.rb spec/docs/design_system_spec.rb spec/styles`.

## Phase 6: Secrecy, scans and the older specs

**Implements** D10, FR-3. **Satisfies** AC-7.1 to 7.4, AC-9.3, 9.4.
**Files:** changed `spec/support/secrecy_routes.rb`, `spec/requests/order_secrecy_spec.rb`, `spec/models/status_broadcast_scan_spec.rb`, `spec/models/reopening_boundary_spec.rb`, `spec/models/results_boundary_spec.rb`, `spec/docs/spec_amendments_spec.rb`, the specs 022, 024, 025, 026, 027, 046, 047 (`spec.md`, changelog rows and version bumps), the comments in `step_in.rb`, `reissue.rb`, `position_edit.rb`, `web/CHANGELOG.md`; new `spec/models/draw_boundary_spec.rb`, `spec/models/history_boundary_spec.rb`.

### 6.1 Tests first (they fail first, as they must)

- `secrecy_routes.rb` gets the four routes, written first: the route table spec fails until each is classified. Keys and values (the replaced route is `numbered: true`, so the sweep requests it once more with the revealed number):
  - `"GET /games/:public_id/history" => { shows: :none, revealed: :all, sweep: ->(c) { "/games/#{c.id}/history" }, why: … }`
  - `"GET /games/:public_id/phases/:number/replaced/:reopening" => { shows: :none, revealed: :all, numbered: true, sweep: ->(c) { "/games/#{c.id}/phases/#{c.open}/replaced/1" }, why: … }`
  - `"GET /games/:public_id/host/phases/:number/draw" => { shows: :count, revealed: :none, sweep: :count_page, why: … }` and `"POST …/draw" => { shows: :none, revealed: :none, why: … }`
  - The comment on `:count` and the `MOUNT /cable` reason name the draw.
- `order_secrecy_spec.rb`: the draw's confirmation gets its own two-world example (the pattern of the reopening's `:count_page` example): only the count sentence differs, for the host, and every other viewer gets the stranger response in both. Two new worlds (the pattern of "after a reopening (spec 047)"), because a standing draw leaves no open phase to hold England's orders and a sweep of the replaced page needs a revealed phase with a reopening on it:
  - *Events and replaced results* (`let(:open_number) { 2 }`, context `open: 2, revealed: 1`, as the "after one reveal" world does): step-in, reissue and board edit in phase 1; England and France submit; reveal 1; reopen 1; reveal 1 again (phase 1 has one reopening, phase 2 is open); England's orders in phase 2 vary through the usual `set_orders` variants. The sweep, including the replaced page with `c.revealed` and reopening 1 (a 200 for a seat, asserted), compares each viewer with itself across England's variants, and no viewer but England sees England's phase-2 order words.
  - *A withdrawn draw* (`open: 1`, `open_number` 1): the world above, then the draw is declared, then phase 1 is reopened (which withdraws the draw and leaves phase 1 open as a reopened phase), and England's phase-1 orders vary. The same invariance holds, and the history page of every viewer lists the withdrawn draw only where D4 says (the host's open-phase block, not a seat's page).
  - *A standing draw* is checked apart, in a request example, because it leaves no open phase to vary: every readable page answers below 500; no page holds England's removed phase-2 order words (distinct words, as `WORDS2` at `order_secrecy_spec.rb:557-562`); and the draw's confirmation gives a 303 for number 1 (the banner "The game is already over.") and a 404 for the removed number 2.
  The existing assertions that break with the new classifications are updated: `order_secrecy_spec.rb:43-48` (the reopening's route was the only `:count_page` route, and the check reads `counted.first`'s `why`: it now expects two, reopen and draw) and `:63-68` (exactly four routes have `revealed: :all`: it now expects six).
- `spec/models/draw_boundary_spec.rb` (AC-7.3): the constant `Draw` is named only within `app/models/draw.rb`, `app/models/game.rb`, `app/controllers/draws_controller.rb` (allowed, not required: it names `Game::DrawRefused`, which the pattern does not match), `db/schema.rb` and the migration; `broadcast_results_refresh` only in `game.rb` and `phase.rb`; `draw.rb` names no saved-orders model; `GameHistory` and the views name no gem class. `reopening_boundary_spec.rb`'s allowed list gains `app/models/draw.rb` (it names `phase.reopenings`) and loses `app/views/step_ins/_history.html.erb`; `GameHistory`, the history views and the replaced controller reach the record through `Game` and `Phase#replaced_by` and are not added; the spec also asserts no controller or view names the constant `Reopening`.
- `status_broadcast_scan_spec.rb`: the callers of `broadcast_results_refresh` are `game.rb` (definition, reopening, draw) and `phase.rb`.

### 6.2 The amendments

Changelog rows naming spec 050, with a version bump, in each of: 022 (an open phase can also be removed by a draw; the FR-9 route table gains the four routes), 024 (the broadcast scans), 025 (a results page links back to the history; D3 and AC-4.6 callers), 026 (D6, D11 and the "never deleted" sentence: a draw also moves rows), 027 (D4: the host page's History moved), 046 (D11 and AC-7.5: "what is #50's" is built, except playing on after a win; the draw's sentence), 047 (D2, D4, D9, D10, D12, FR-3, Known limits, AC-3.9, AC-3.10, AC-5.3, AC-6.5, AC-8.1, as AC-9.3 lists). `spec/docs/spec_amendments_spec.rb` gets one example per amended spec in the style of the existing ones (find the row by `spec 050`, check the criteria it names). The comments in `step_in.rb`, `reissue.rb` and `position_edit.rb` ("a reopening moves the rows…") add "or a draw".

### 6.3 The CHANGELOG

One entry under Unreleased "Added": "The game history and ending a game (#50)": the history page, the three components, the draw, the standings, the replaced results, and one under "Changed": the host page's History moved to the history page.

### 6.4 Verification

`bundle exec rspec spec/requests/order_secrecy_spec.rb spec/models spec/docs`.

## Phase 7: Screens and media

**Implements** AC-8.1, 8.2, 4.11. **Files:** new `spec/system/history_screens_spec.rb`, `spec/system/history_live_spec.rb`, `spec/system/history_media_spec.rb` (media-tagged, copied from `reopen_media_spec.rb` and `pr_media_example_spec.rb`).

- `history_screens_spec.rb` (red first): at `with_viewport(360)` (and a shorter list of the same checks at 320 and 390, FR-5), a seat's history of a game of many phases with events, the host's history with the removed-phase lines, the draw confirmation and the history of a drawn game with the standings: no sideways scroll, every link and button at least 44 px high, a long row wraps, the standings fit.
- `history_live_spec.rb` (AC-4.11): a seat on its seat page, a seat on its order screen for the removed phase and the host's own seat page, the host declares a draw in a second session, within 5 seconds each is on a page that says the game is over, without a tap (the pattern of `reopen_live_spec.rb`).
- `history_media_spec.rb`: `media: true` screenshots at 360 px (history, event log, the draw confirmation, the drawn game's standings) and one short GIF (declare a draw with a seat watching). After the draft PR exists: `bin/pr-media --only spec/system/history_media_spec.rb <PR number>`, and the printed Markdown goes under "Screenshots" before `gh pr ready`.

## Done-when proof (the commands)

| Done when | Command |
|---|---|
| Every past phase can be browsed with its orders and outcomes, host step-ins, reissues, position edits and reopenings | `bundle exec rspec spec/requests/history_spec.rb spec/requests/replaced_results_spec.rb spec/models/game_history_spec.rb` |
| A game can end by solo victory or agreed draw | `bundle exec rspec spec/requests/draw_spec.rb spec/requests/standings_spec.rb spec/models/game_draw_spec.rb spec/requests/over_game_spec.rb` |
| The boundary and secrecy specs pass | `bundle exec rspec spec/requests/order_secrecy_spec.rb spec/models/draw_boundary_spec.rb spec/models/reopening_boundary_spec.rb spec/models/status_broadcast_scan_spec.rb` |
| The styleguide shows the three components | `bundle exec rspec spec/requests/styleguide_spec.rb spec/docs/design_system_spec.rb` |
| Full suite (system specs included) | `bundle exec rspec` |
| Lint and security | `bin/rubocop` and `bin/brakeman --no-pager` and `bin/bundler-audit` |
| Stylesheet within its cap | `wc -c app/assets/stylesheets/*.css` and `spec/styles/stylesheet_rules_spec.rb` |
| PR media in the PR body | `bin/pr-media --only spec/system/history_media_spec.rb <PR>`; the Markdown is pasted under "Screenshots" |

## Self-review

- Spec coverage: D1 to D4 in Phase 2, D5 to D6 in Phases 1 and 3, D7 and D8 in Phase 3, D9 in Phase 4, D10 and FR-3 in Phase 6, FR-1 in Phase 1, FR-5 and AC-8 in Phase 7, AC-9 in Phases 5 and 6.
- Names used across phases: `Game#declare_draw!`, `draw_refusal`, `draw`, `draw_entries`, `declarable_phase`, `history_entries`, `HISTORY_SOURCES`, `standings`; `Draw#withdrawn?`, `rank`, `reopenings_now=`; `Reopening#ordinal`, `rank`; `GameHistory#entries`, `open_block`, `timeline`, `standing_draw`; `ReadingAccess#require_reader`; `PhaseResults.new(phase, replaced:)`.
- Known risks: #49's plan adds a fifth key to `discard_phase!`'s snapshot: `Reopening::DISCARDED_KEYS` is the one list both records check, so whoever merges second edits one constant, and the removed-phase lines should then list flags too; #48's absence notes in `results/_section` (Phase 4); the move of the host page's History touches about fifteen existing specs (Phase 2.6); `schema.rb` and `CHANGELOG.md` will conflict with #48 and #49 and are resolved by merging `main`, never by rebasing; the migration timestamp `20261201150000` is later than #47's and is renumbered if #48 or #49 lands one later.
