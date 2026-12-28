# Implementation Plan: Clearer play

**Goal:** A turn block that says what is asked now, on the seat and host pages; a clearer order screen; a way back after a reveal.
**Spec:** docs/specs/379-clearer-play/spec.md (1.0.1)
**Created:** 2026-12-28

## Global Constraints

- Work in `web/` only. No new gem, stream, channel, broadcast message, route or timer. The status message's bytes do not change.
- "No one is left to submit" means no status row reads "Not submitted"; it is read from the same seven statuses the list is drawn from.
- A fetch never navigates, reloads the page or shows an error.
- The stylesheet folder stays at or under 34,816 bytes (34,012 before this work). No `!important`, no `url(`, only Baseline widely-available CSS.
- The words are those of the spec's state table. `.callout` keeps its one writer; the turn block has its own class and one writer, `shared/_turn_block`.
- Nothing on a seat's page reveals another seat's state beyond what "Who has submitted" shows that seat.
- Comments and tests give the reason or point at a `docs/` heading; never a spec number. No rulebook or DATC text.
- Test first. Task runs: `bundle exec rspec <files>`. Before each commit: `bundle exec rubocop <changed ruby files>`. After T7: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` (0 failures). The full `bundle exec rspec` needs a slot from the coordinator.
- One commit per task, subject in the repository's style ending `(#379)`, with the Co-Authored-By line.

## Review Focus

1. **The live block goes stale or flickers to the wrong phase.** A second change during a fetch, or the status message of a reveal arriving before the refresh. Pinned in T6: "ends in the state after a change made during a fetch" and "applies no answer for another phase".
2. **A fetch disturbs the person.** A dead network, a tap or a half-typed note. Pinned in T6: "leaves the page as it was when the fetch fails", "lets a tap and a form through while a fetch is in flight" and "changes nothing but the block".
3. **A page tells a viewer more than the seven rows.** Pinned in T3: the sweep case "with every other seat submitted, only the block differs".
4. **A power with no units still holds up the table.** Including after a board edit that changes no submission. Pinned in T1: "tells the status list when an edit takes a power's last unit in a movement phase".
5. **A lone player is told everyone else has submitted.** Pinned in T2: "says turn, not last, when no other row reads Submitted".

## Wave 0: Contracts and Stubs

### Task T0: The turn block's contract

**Implements:** FR-1
**Files:** `app/models/turn_block.rb`, `spec/models/turn_block_spec.rb`
**Interfaces:**
- Consumes: `Phase::Status(power, submitted, idle, absent)`, `Duties#idle?`, `Duties#order_kind`, `Duties#total`. Whether the seat has submitted is read from its own row, so the block and the list cannot disagree and there is no second query.
- Produces: `TurnBlock.for_seat(power: String, duties: Duties, ordered: Integer, statuses: Array<Phase::Status>, host: Boolean) -> TurnBlock` with `state` one of `:table_waiting, :idle, :last, :turn, :all_in, :waiting`, and `order_kind`, `ordered`, `total`; `TurnBlock.table_waiting?(statuses) -> Boolean`; `Phase::Status#waited? -> Boolean` (added in T2).

**Test cases:** those of the file below.

**Depends on:** nothing
**Wave:** 0

```ruby
# app/models/turn_block.rb
# What a seat page says is asked now: one state, read from the seat's own duties and count and the seven statuses
# the status list draws, the seat's own submission among them. It reads no order.
TurnBlock = Data.define(:state, :order_kind, :ordered, :total) do
  def self.for_seat(power:, duties:, ordered:, statuses:, host:) = raise(NotImplementedError)

  # No row reads "Not submitted".
  def self.table_waiting?(statuses) = raise(NotImplementedError)
end
```

```ruby
# spec/models/turn_block_spec.rb
require "rails_helper"

RSpec.describe TurnBlock do
  Own = Struct.new(:idle?, :order_kind, :total)

  # One row for each of the seven powers: :sub Submitted, :out Not submitted, :abs Absent, :nil Nothing to do.
  def statuses(**rows)
    RulesEngine.powers.map do |power|
      row = rows.fetch(power.id, :abs)
      Phase::Status.new(power: power.id.to_s, submitted: row == :sub, idle: row == :nil, absent: row == :abs)
    end
  end

  def state(rows, idle: false, host: false)
    TurnBlock.for_seat(power: "england", duties: Own.new(idle, :movement, 3), ordered: 1, statuses: statuses(**rows), host: host).state
  end

  it "says turn while this seat and another have not submitted" do
    expect(state({ england: :out, france: :out, germany: :sub })).to eq(:turn)
  end

  it "says last when only this seat's row reads Not submitted and another reads Submitted" do
    expect(state({ england: :out, france: :sub })).to eq(:last)
  end

  it "says turn, not last, when no other row reads Submitted" do
    expect(state({ england: :out })).to eq(:turn)
  end

  it "says waiting for a submitted seat while another row reads Not submitted" do
    expect(state({ england: :sub, france: :out })).to eq(:waiting)
  end

  it "says all in for a submitted seat when no row reads Not submitted" do
    expect(state({ england: :sub, france: :sub })).to eq(:all_in)
  end

  it "says idle for a seat with nothing to order, whatever the others have done" do
    expect(state({ england: :nil, france: :out }, idle: true)).to eq(:idle)
    expect(state({ england: :nil, france: :sub }, idle: true)).to eq(:idle)
  end

  it "says the table is waiting to the host once no row reads Not submitted, idle or not" do
    expect(state({ england: :sub, france: :sub }, host: true)).to eq(:table_waiting)
    expect(state({ england: :nil, france: :sub }, idle: true, host: true)).to eq(:table_waiting)
  end

  it "does not wait for Absent or Nothing to do rows" do
    expect(TurnBlock.table_waiting?(statuses(england: :sub, france: :nil))).to be(true)
    expect(TurnBlock.table_waiting?(statuses(england: :sub, france: :out))).to be(false)
  end

  it "carries the seat's own count" do
    block = TurnBlock.for_seat(power: "england", duties: Own.new(false, :build, 2), ordered: 1, statuses: statuses(england: :out), host: false)
    expect([ block.order_kind, block.ordered, block.total ]).to eq([ :build, 1, 2 ])
  end
end
```

Run `bundle exec rspec spec/models/turn_block_spec.rb` and confirm the examples FAIL with `NotImplementedError`. Commit: `Set out what the turn block decides (#379)`.

## Wave 1: A power with no units

### Task T1: Nothing to do in a movement phase

**Files:**
- Modify: `app/models/duties.rb`, `app/models/game.rb` (`edit_position!`), `app/models/phase.rb` (comments), `app/views/shared/_seat_status.html.erb` (comment), `app/views/styleguide/show.html.erb` (the "Nothing to do" sentence)
- Test: `spec/models/duties_spec.rb` (or the file that covers `Duties`), `spec/models/phase_spec.rb`, `spec/models/seat_orders_spec.rb`, `spec/models/game_position_edit_spec.rb`, `spec/requests/absent_status_spec.rb`; and `spec/models/absence_spec.rb` and `spec/requests/absent_results_spec.rb`, whose examples submit for a movement power with no units through `save_orders!`: they keep their assertions and store the submission directly, because a phase already stored can hold one and its note still has to read

**Interfaces:**
- Consumes: nothing new.
- Produces: `Duties#idle?` is `!something_to_order?` in every phase; `Duties#expected?` is `!idle?`; `Duties#reasons` gives `[ "You have no units." ]` for an idle movement power. `Game#edit_position!` tells the status list also when the set of idle powers changes, through the condition of its one existing `broadcast_seat_status` call (a scan spec counts the mentions).

**Test cases:**
- `a movement power with no units is idle` — Given a movement position with no French unit, when `Duties.for` France, then `idle?` is true and `reasons` is `["You have no units."]`.
- `its row reads Nothing to do and it is not pending` — Given that position and a held French seat, then its status is idle, not absent, and `pending` leaves France out.
- `refuses its Submit` — Given that seat, when `save_orders!(phase, {}, submit: true)`, then `Seat::Refusal` with "You have nothing to order in this phase." and no submission.
- `tells the status list when an edit takes a power's last unit in a movement phase` — Given nobody has submitted, when a unit edit removes France's only unit, then one status broadcast is sent; an edit that gives a power with none its first unit sends one; an edit that moves one of England's three sends none.

**Implements:** FR-1 | **Satisfies:** AC-1.11
**Depends on:** Wave 0
**Wave:** 1

Commit: `Stop waiting for a power with no units (#379)`.

## Wave 2: The state

### Task T2: Decide the block's state

**Files:**
- Modify: `app/models/turn_block.rb`, `app/models/phase.rb` (`Status#waited?`)

**Interfaces:**
- Consumes: T0's signatures.
- Produces: `Phase::Status#waited? -> Boolean` = `!(idle || submitted || absent)`; `TurnBlock` implemented. Order of the rules: host and table waiting; idle; only this seat waited for and another row submitted and not idle; not submitted; submitted with nobody waited for; submitted.

**Test cases:** T0's file passes. Add to `spec/models/phase_spec.rb`: `waited? is true exactly for a row that reads Not submitted` — Given one status of each of the four kinds, then only the Not submitted one is waited.

**Implements:** FR-1 | **Satisfies:** AC-1.2, AC-1.3, AC-3.9
**Depends on:** Wave 1
**Wave:** 2

Commit: `Decide what a seat is asked to do (#379)`.

## Wave 3: The seat page

### Task T3: The turn block on the seat page

**Files:**
- Create: `app/helpers/turn_block_helper.rb`, `app/views/shared/_turn_block.html.erb`, `app/views/shared/_live_turn_block.html.erb`, `spec/requests/turn_block_spec.rb`
- Modify: `app/controllers/games_controller.rb`, `app/controllers/hosts_controller.rb` (`@statuses` only), `app/views/games/show.html.erb`, `app/views/phases/_status.html.erb`, `app/views/shared/_seat_status.html.erb`, `app/helpers/seat_status_helper.rb`, `app/views/results/_section.html.erb` (drop `skip`) and all its callers (`games/show`, `hosts/show`, `results/show`, `host_results/show`, `replaced_results/show`), `app/assets/stylesheets/components.css` (add `.turn-block` to the `.host-section, .callout` rule), `app/views/styleguide/show.html.erb`, `spec/requests/styleguide_spec.rb`, `spec/requests/components_spec.rb` (one writer for `.turn-block`), `spec/requests/seat_status_pages_spec.rb` (an over game's pages hold no `#turn`), `docs/design-system.md` (catalog line), `spec/requests/order_secrecy_spec.rb`, `spec/support/secrecy_routes.rb` (reasons)
- Update the specs that name what goes: `spec/requests/results_spec.rb`, `spec/views/results_partials_spec.rb`, `spec/requests/retreat_phase_pages_spec.rb`, `spec/requests/adjustment_phase_pages_spec.rb`, `spec/requests/retired_pages_spec.rb`, `spec/requests/draw_spec.rb`, `spec/requests/over_game_spec.rb`, `spec/system/retire_game_spec.rb`, `spec/system/retire_game_media_spec.rb`, `spec/system/reveal_results_spec.rb`, `spec/requests/phase_pages_spec.rb`, `spec/requests/player_spec.rb`, and any other the request run shows.

**Interfaces:**
- Consumes: `TurnBlock.for_seat`, `Phase#seat_statuses`, `duty_reasons(duties)`.
- Produces:
  - `SeatStatusHelper#seat_status_word(status) -> String` (the one choice of word, used by the list partial) and `#seat_status_rows(statuses) -> String`, `"austria:Absent|england:Submitted|…"` in the gem's order.
  - `TurnBlockHelper#seat_turn_words(block, duties:, game:, phase:, host:) -> { heading: String, lines: Array<String (html safe allowed)>, action: nil | { label: String, path: String, secondary: Boolean } }`.
  - `shared/_turn_block` locals `heading, lines, action, heading_id` (default `"turn-heading"`): `section.turn-block.stack[aria-labelledby]` > `h2`, one `p` a line, at most one `a.button`.
  - `shared/_live_turn_block` locals `phase, statuses, words, url` (`words` nil or the hash; `url` the page's own path, `game_path` or `game_host_path`): `div#turn[aria-live=polite][data-controller=turn-block][data-turn-block-phase-value][data-turn-block-rows-value][data-turn-block-url-value]`, holding the block or nothing. The rows value is a second copy of the seven rows the page already lists, and nothing else.
  - `phases/_status` takes `statuses:` and gives its heading `id="who-has-submitted"`; both pages read `seat_statuses` once, in the controller, as `@statuses`.

**Test cases:**

In `spec/requests/turn_block_spec.rb`, one seat page per state: heading, lines, button and its path.

- `offers Enter orders under the header, above the results` — after a reveal, `#turn` comes before `section[data-results]`.
- `says Orders submitted, links down to the list and offers Change orders`.
- `says Everyone has submitted to a seat that is not the host`.
- `says Nothing to order with the reason and no button` — retreat, adjustment and a movement seat with no units.
- `words the count for each kind` — movement, retreat, build, disband.
- `says Everyone else has submitted to the last seat, and The table is waiting for your orders to a host who is last`.
- `tells the host the table is waiting, with Go to host controls and a link to the host's own orders` — and no orders link for an idle host.
- `draws no block in an over or retired game`.
- `has no Skip to orders, no Keep this page and no count line`.
- `gives a viewer who is not the host no host words and no host link` — in every state.
- `draws the rows the block was made from` — `data-turn-block-rows-value` equals the list's rows, and `#turn` has `aria-live="polite"`.
- `reads the statuses once` — with `spec/support/query_counting.rb`, the seat page reads `submissions` for the list no more often than before.
- Sweep (`order_secrecy_spec.rb`): `only_status_row_differs`, used by both worlds, removes `#turn` as well as `#seat-status` before comparing the rest, compares `#turn` itself with its rows value blanked, and asserts on each page that the rows value equals the rows of its own `#seat-status`. New case `with every other seat submitted, only the block differs` — outside those two elements the pages are equal, and the block's heading is one of the spec's fixed headings before and after. `#turn` joins the sweep's over-game page checks.

**Implements:** FR-1, FR-2 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-1.6, AC-1.7, AC-1.8, AC-1.14, AC-3.1, AC-3.4, AC-3.8, AC-3.9
**Depends on:** Wave 2
**Wave:** 3

Commit: `Say on the seat page what is asked now (#379)`.

## Wave 4: The board check

### Task T4: Fold the board check

**Files:**
- Modify: `app/views/board_flags/_check.html.erb`, `app/views/games/show.html.erb`, `app/assets/stylesheets/components.css` (in the Board check block, which stays within 400 bytes), `spec/requests/board_check_spec.rb`, `app/views/styleguide/show.html.erb` (its samples pass `open: true`), `spec/system/board_flag_screens_spec.rb`, `spec/system/board_flag_media_spec.rb`, `spec/system/host_flags_live_spec.rb`, `spec/system/host_flags_media_spec.rb`, `spec/system/session_forms_spec.rb`, `spec/system/fleet_coast_media_spec.rb` (they open the fold before they act in it)

**Interfaces:**
- Consumes: the seat page of T3.
- Produces: `board_flags/_check` gains the local `open` (default false): `section.board-check` > `details.stack[open?]` > `summary` > `h2#<prefix>-heading` "Check the board", then the body as today. The seat page passes `open: @flag.present? || @game.board_cleared_at(@phase).present?`. The `summary` keeps its list-item display, so the browser's own marker shows that it folds, and its `h2` is inline so it stays on the marker's line.

**Test cases:**
- `is folded on a page with nothing to say` — no `details[open]`.
- `is unfolded with an open flag, a dismissed one, one ended by an edit, and after the host changed the board`.
- system: `the summary is a tap target of 44 pixels and unfolds the check` at 320 and 390, with no sideways scroll.

**Implements:** FR-2 | **Satisfies:** AC-1.9
**Depends on:** Wave 3
**Wave:** 4

Commit: `Fold the board check until it has something to say (#379)`.

## Wave 5: The host page

### Task T5: The host's signal and own seat

**Files:**
- Modify: `app/controllers/hosts_controller.rb`, `app/views/hosts/show.html.erb`, `app/helpers/turn_block_helper.rb`, `spec/requests/turn_block_spec.rb`, `spec/requests/host_own_seat_spec.rb`, `spec/requests/order_secrecy_spec.rb`

**Interfaces:**
- Consumes: `TurnBlock.table_waiting?`, `shared/_live_turn_block`, `phases/_status` with `statuses:`.
- Produces: `TurnBlockHelper#host_turn_words(game:, phase:) -> Hash` (the shape of `seat_turn_words`). The host page of an open game draws `_live_turn_block` under the phase header with those words, or none. The "Your own seat" link moves above the results; the "not open here" paragraph stays at the foot.

**Test cases:**
- `shows The table is waiting for you above the results with Review and reveal` — the link is the reveal confirmation.
- `shows no block while a row reads Not submitted`, and none in an over game.
- `puts Your own seat above the results`.
- Sweep: the every-other-seat-submitted case covers the host page block appearing.

**Implements:** FR-1 | **Satisfies:** AC-3.6, AC-3.7
**Depends on:** Wave 4
**Wave:** 5

Commit: `Tell the host page the table is waiting (#379)`.

## Wave 6: Live redraw

### Task T6: Redraw the block when the list changes

**Files:**
- Create: `app/javascript/controllers/turn_block_controller.js`, `spec/system/turn_block_live_spec.rb`

**Interfaces:**
- Consumes: `div#turn` and its `phase`, `rows` and `url` values; `#seat-status li[data-power] .seat-status__state`; `Turbo.morphChildren` (exported by the bundled Turbo 8.0.23).
- Produces: the Stimulus controller `turn-block`.

**Behavior** (the contract the tests pin). The controller keeps two things: the last list key it saw, and the abort handle of the fetch in flight.
- The key is the list's rows as `power:word` joined by `|`, the format of `seat_status_rows`. It watches `main` with `childList`, `subtree` and `characterData` (the list may be morphed, and a morph rewrites text in place).
- On connect it takes the key as seen, and fetches if the key differs from the `rows` value. On a mutation it does nothing while the key is the one last seen. On a new key it records it, aborts any fetch in flight, and fetches if the key differs from the `rows` value. So it fetches only when the list changes: the latest change always wins, a request that hangs is ended by the next change, a failure is tried again by the next change, and a server that is ahead of the list causes no loop. No timer.
- It fetches the `url` value with `fetch` (not the address bar, which Turbo changes before the old page is gone). It applies an answer only if this fetch has not been aborted, the response is ok, its document holds `#turn` with the same `phase` value as the element now has, and the element is still connected: `Turbo.morphChildren(this.element, fresh)`, then take the fresh `rows` value. Anything else, an abort or a thrown error included, does nothing. `disconnect()` aborts the fetch and stops watching.

**Test cases:**

Real browsers. Other seats' changes are made through the models, which broadcast in process.

- `redraws the seat's block when another seat submits, and back when it withdraws` — Waiting, then Everyone has submitted, then Waiting.
- `tells the host's seat page and the host page when the last seat submits, and takes it back` — by a withdrawal, a board edit that moves a unit and a reissue.
- `tells a host page that reconnects after missing the last submit` — the catch-up redraws it.
- `changes nothing but the block` — the board check unfolded, a note typed and focused, the page scrolled, a flash banner showing: all stay, and focus stays in the note.
- `fetches nothing when the page is opened or a catch-up brings the rows it has` — on a fresh visit, after the sources connect, the browser's resource entries hold no `fetch` of the page's own address (which proves the script reads the key the server writes); then a counter is put around `window.fetch`, the socket is disconnected and reconnected (as `catch_up_spec.rb` does), and after the catch-up is rendered the count is 0.
- `ends in the state after a change made during a fetch` — the first answer is held, a second change is made and its answer let through; once the block shows it, the first is released, a page-side marker is awaited, and the block still shows the second. Then the same with three changes that end where they began.
- `leaves the page as it was when the fetch fails` — `window.fetch` rejects, then answers 500; the block keeps its words, no error page; the next change with a working fetch redraws it.
- `applies no answer for another phase` — an answer is held, the `phase` value on `#turn` is changed by script (no new key, so no abort), the answer is released, and the block and its button's address are untouched.
- `lets a tap and a form through while a fetch is in flight` — Enter orders opens the order screen; on a second visit the board flag is sent.

**Implements:** FR-2 | **Satisfies:** AC-1.5, AC-1.10, AC-1.12, AC-1.13, AC-3.2, AC-3.3, AC-3.5
**Depends on:** Wave 5
**Wave:** 6

Commit: `Keep the turn block in step with the status list (#379)`.

## Wave 7: The order screen

### Task T7: Say that submit follows, and land on the seat page

**Files:**
- Modify: `app/helpers/order_label_helper.rb` (`order_lead`), `app/views/seat_orders/_submit_bar.html.erb`, `app/views/shared/_save_status.html.erb`, `app/views/seat_orders/show.html.erb` (drop the skipped note), `app/controllers/seat_orders_controller.rb`
- Update: `spec/requests/orders_spec.rb`, `spec/requests/order_screen_spec.rb`, `spec/requests/skipped_adjustment_spec.rb`, `spec/system/phase_screens_spec.rb`, `spec/system/live_status_spec.rb`, `spec/system/whole_game_spec.rb`, `spec/system/absent_players_spec.rb`, `spec/system/catch_up_spec.rb`, `spec/system/order_pickers_spec.rb`, `spec/system/order_screen_seat_link_media_spec.rb`, `spec/system/reveal_results_spec.rb`, and every other spec that waits for the "Submitted." banner or reads the old bar

**Interfaces:**
- Consumes: the seat page of T3.
- Produces: `shared/_save_status` takes an optional local `text` that replaces the resting words (the picker's call is unchanged). The submit bar draws one state line through it: "Saved, not submitted yet"; "Not saved, not submitted"; "Submitted · n of m ordered. If you change an order, submit again."; "Not saved. Submitted · n of m ordered." An accepted Submit on a seat's own screen: 303 to `game_path`, no flash; a stepped-in one keeps today's flash and redirect.

**Test cases:**
- `each lead says that submit follows` — the four kinds.
- `shows one state line in each of the four states`, with no separate "Saved" or "Not submitted" paragraph.
- `redirects an accepted Submit to the seat page without a banner`; `keeps a stepped-in Submit on its order screen with the banner`; `draws a refused Submit as before`; `redirects a save without submit to the order screen`.
- `leaves the skipped adjustment note off the order screen and on the seat and host pages`.
- system: `shows Saving… alone while the form is sent` (the existing save-status check, adapted).

**Implements:** FR-2 | **Satisfies:** AC-2.1, AC-2.2, AC-2.3, AC-2.4, AC-2.5, AC-2.6, AC-2.7, AC-2.8, AC-2.9
**Depends on:** Wave 6
**Wave:** 7

Commit: `Say that submit follows, and show the seat what it did (#379)`. Then run the non-system suite.

## Wave 8: After a reveal

### Task T8: The way back, and room under a banner

**Files:**
- Modify: `app/controllers/results_controller.rb`, `app/views/results/show.html.erb`, `app/helpers/turn_block_helper.rb`, `app/assets/stylesheets/components.css` (under Banner: `.app-main > .banner { margin-bottom: var(--space-4); }`), `spec/requests/results_spec.rb`, `spec/system/turn_block_live_spec.rb`

**Interfaces:**
- Consumes: `shared/_turn_block`, `Game#open_phase`, `Game#retired?`.
- Produces: `ResultsController#show` sets `@open` (the open phase, or nil when over or retired); the results view draws the block above the results: "<Phase title> is open", "Go to your seat" (primary).

**Test cases:**
- `offers the way back above the results while a phase is open` (title of the open phase).
- `offers none in an over or retired game`; `not on the host's results or the replaced results`.
- system: `the gap under a flash banner is at least --space-4` at 390, measured from the banner's bottom to the next element's top.
- system: `no sideways scroll and 44-pixel targets` for the block on the seat, host and results pages at 320 and 390, the element measured.

**Implements:** FR-2 | **Satisfies:** AC-4.1, AC-4.2, AC-4.3
**Depends on:** Wave 7
**Wave:** 8

Commit: `Lead a seat back from the results (#379)`.

## Wave 9: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 9

- Ask the coordinator for a suite slot; run `bundle exec rspec` in `web/` (0 failures); report "slot released" with the SHA and result as an `ask`. Run `bundle exec rubocop`.
- Check every acceptance criterion against a named test or a look at the screen at 390 × 844; report the stylesheet's byte total.
- `spec/system/clearer_play_media_spec.rb` (`media: true`): screenshots of the seat page (your turn, waiting, table waiting), the order screen's bar and the results block; one GIF of the block changing as the last seat submits.
- `CHANGELOG.md` under "Unreleased".
- Fold the spec's lasting rules into `docs/behavior/` (`orders.md`, `phase-lifecycle.md`, `results-and-history.md`, `secrecy.md`, the block's rows value included; `live-updates.md`, the fetch per change and per reveal included; `board.md`) and `docs/design-system.md`; delete `docs/specs/379-clearer-play/`; run `bundle exec rspec spec/docs`.
- Commit: `Document clearer play and retire its spec (#379)`.
- File the five follow-up Issues when the draft pull request exists.
