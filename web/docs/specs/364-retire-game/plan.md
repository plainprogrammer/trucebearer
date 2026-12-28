# Implementation Plan: Let the host retire a game

**Goal:** The host can retire a game at any stage: nothing is erased, nothing unrevealed is ever shown, and the game leaves "Your games".
**Spec:** docs/specs/364-retire-game/spec.md
**Created:** 2026-12-27

## Global Constraints

- "Test first", with RSpec. All work is inside `web/`; no file of `adjudicator/`, `guide/`, `mobile/` or `site/` changes, and no new dependency.
- "Remove, reveal or adjudicate the unrevealed phase, or remove any row" is what retiring must not do.
- "Check retirement inside each writer's transaction, read fresh from the database." "Rely on a check made before the write lock, or answer a refused write with an error page" is what a writer must not do.
- "Add a stream or put anything in a message" is what telling phones must not do.
- Words are the spec's "Words" paragraph, verbatim: "Retire this game", "Retire the game", "The host retired this game on 27 Dec 2026.", "The host retired the game at 8:47 PM UTC on 27 Dec 2026."
- A code comment or a test description gives the reason itself or points at a document and heading (`docs/behavior/phase-lifecycle.md`, "Retiring a game"); it never cites a spec, task or criterion number.
- Suite command without a system slot: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` (0 failures), then `bin/rubocop` (no offenses). The full `bundle exec rspec` needs a slot from the coordinator.
- Every commit is green: a task's tests are seen failing first and committed with the code that passes them. New public methods and classes of `app/models` and the access concerns carry a docstring (`spec/docs/yard_coverage_spec.rb`).
- The scan specs under `spec/models` are kept, not widened: `game_history.rb`, `histories/show.html.erb` and `replaced_results_controller.rb` never name `Reopening` or `reopenings`; nothing new reads `host_account_id`; each channel keeps one `transmit`.
- One test run at a time. One git operation per shell call. Commit subjects end `(#364)`.

## Review Focus

1. **A writer that passed its page's checks writes after the retirement.** Ten writers, each with its own lock. Pinned in T2: test case "every writer of a stale game object refuses and changes nothing".
2. **A flag ended after the replaced reveal tells a seat what happened in the never-revealed part.** Pinned in T5: test case "a flag dismissed after the reopening reads to a seat as still open".
3. **A seat sees again what it lost.** The reopened phase's public record must be back, and nothing later. Pinned in T5: test case "a seat reads the reopened phase's public record and nothing after the replaced reveal".
4. **Orders of the unrevealed phase reach any response.** Pinned in T7: test cases "a retired game answers every viewer the same" and "a game retired on a reopened phase answers every viewer the same".
5. **A retired page keeps a stream and refreshes forever, or offers a reopening.** Pinned in T4: test case "no page of a retired game carries a signed stream name".

## Wave 0: Contracts and Stubs

### Task T0: Column, exception, routes and contract tests

**Implements:** FR-1
**Files:**
- Create: `db/migrate/20261227120000_add_retired_at_to_games.rb`, `spec/models/game_retire_spec.rb`
- Modify: `db/schema.rb` (by `bin/rails db:migrate`; only the new column), `app/models/game.rb`, `docs/behavior/phase-lifecycle.md` (new section "Retiring a game", after "Ending a game", so every later pointer resolves)

**Interfaces:**
- Consumes: nothing.
- Produces: `games.retired_at` (datetime, null); `Game::Retired < Game::Over`; `Game#retired?` (bool); `Game.retired_now?(id)` (bool, uncached); `Game#retire!` (true when this call wrote the time, false when already retired); `Game#finished?` (bool: the game has no unrevealed phase); scopes `Game.retired` and `Game.listed`.

**Test cases:**
- `retire! stores the time once and closes joining` — Given an open game with joining open, when `retire!`, then `retired_at` and `joining_closed_at` are set and it returns true.
- `a second retire! writes nothing` — Given a retired game, when `retire!` an hour later, then it returns false and `retired_at` and `updated_at` are unchanged.
- `retire! keeps an earlier closing time` — Given joining closed yesterday, when `retire!`, then `joining_closed_at` is unchanged.

**Depends on:** nothing
**Wave:** 0

```ruby
# db/migrate/20261227120000_add_retired_at_to_games.rb
class AddRetiredAtToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :retired_at, :datetime # null until the host retires the game
  end
end

# app/models/game.rb, beside the other errors and predicates
class Retired < Over; end # the host retired the game: nothing plays on it again

scope :retired, -> { where.not(retired_at: nil) }
scope :listed, -> { where(retired_at: nil) }

def self.retired_now?(id) = uncached { retired.where(id: id).exists? }
def retired? = !retired_at.nil?
def finished? = !phases.exists?(revealed_at: nil)
def retire! = raise(NotImplementedError)

# spec/models/game_retire_spec.rb
require "rails_helper"

RSpec.describe "Retiring a game" do
  include ActiveSupport::Testing::TimeHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }

  it "retire! stores the time once and closes joining" do
    freeze_time do
      expect(game.retire!).to be(true)
      expect(game.reload).to be_retired
      expect([ game.retired_at, game.joining_closed_at ]).to eq([ Time.current, Time.current ])
    end
  end

  it "a second retire! writes nothing" do
    game.retire!
    before = game.reload.attributes
    travel(1.hour) { expect(Game.find(game.id).retire!).to be(false) }
    expect(game.reload.attributes).to eq(before)
  end

  it "retire! keeps an earlier closing time" do
    travel_to(1.day.ago) { game.close_joining! }
    closed = game.reload.joining_closed_at
    game.retire!
    expect(game.reload.joining_closed_at).to eq(closed)
  end
end
```

Run `bundle exec rspec spec/models/game_retire_spec.rb` and confirm the three tests FAIL on NotImplementedError. Commit the column, the exception, the scopes, the predicates and the documentation section; the three tests and `retire!` are committed with T1.

## Wave 1: The model's state

### Task T1: Retire and read the state

**Files:**
- Modify: `app/models/game.rb`, `spec/models/game_retire_spec.rb`, `spec/models/status_broadcast_scan_spec.rb`, `spec/models/draw_boundary_spec.rb` (description only)

**Interfaces:**
- Consumes: T0.
- Produces: `Game#retire!` as above, under the phase lock, one conditional `update_all`, `reload`, then `broadcast_results_refresh` only when it wrote; `Game#open_phase` (nil when retired, read fresh by joining the game); `Game#over?` (retired or finished, read fresh); `Game#reopenable_phase` (nil when retired); `Game#close_joining!` (one conditional `update_all` where `joining_closed_at` and `retired_at` are null, then `reload`).

**Test cases:**
- `a retired game has no phase open for play and is over` — Given never revealed, open after a reveal, and reopened games, when retired, then `open_phase` nil, `over?` true, `finished?` false, `current_phase` the unrevealed phase.
- `a retired game offers no reopening, no draw and no flag marker` — then `reopenable_phase`, `declarable_phase`, `open_flag_marker`, `seat_status_message`, `reopen_preview` are nil and `draw_refusal(1)` is `:over`.
- `retiring removes nothing` — Given saved orders, a submission, a step-in, a reissue, an edit and a flag, then every row count and the unrevealed phase's attributes are unchanged.
- `a retired unfinished game names no winner and has no standings` — then `victory`, `standings`, `draw` nil.
- `a won or drawn game keeps how it ended` — Given a solo win and a draw, when retired, then `finished?` true and `victory`/`standings`/`draw` as before.
- `a stale object cannot move the closing time` — Given a game object loaded before the retirement, when `close_joining!`, then nothing changes.
- `retire! sends one refresh and survives a cable failure` — one content-free refresh on `results:<id>`; none on a second call; with the adapter raising, one warning and `retired_at` set.
- Scan: the results refresh has four mentions in `game.rb` (definition, reopening, draw, retirement) and `retire!` is named.

**Implements:** FR-1, FR-5 | **Satisfies:** AC-1.3, AC-1.4, AC-6.1
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: Every writer refuses

### Task T2: Refuse under the lock

**Files:**
- Modify: `app/models/game.rb`, `app/models/phase.rb`, `app/models/seat.rb`
- Create: `spec/models/game_retire_writers_spec.rb`

**Interfaces:**
- Consumes: `Game.retired_now?(id)`, `Game::Retired`.
- Produces: private `Game#refuse_if_retired!` and `Game#lock_open_phase!` (returns the locked unrevealed `Phase`; raises `Retired`, else `Over`), used by `reissue_seat!`, `edit_position!`, `flag_board!`, `dismiss_board_flag!`; `step_in!`, `reopen_latest!`, `declare_draw!`, `Phase#reveal!` and `Seat#save_orders!` raise `Game::Retired` first thing inside their transaction.

**Test cases:**
- `every writer of a stale game object refuses and changes nothing` — Given objects (game, phase, seat) loaded before `retire!`, when each of save, reveal, reissue, step-in, position edit, flag, dismiss, reopen, draw is called, then each raises `Game::Retired`, every table's row count and the game's and phases' attributes are unchanged, and nothing is broadcast.
- `a join with a stale game object raises NotOpen` — no seat is made.
- `a reveal of an already revealed phase in a retired game raises Retired`.
- `retire and a reveal or a draw of the same open phase are decided by the lock` — both orders, with threads where the existing concurrency specs use them: retirement first, the reveal or draw raises `Game::Retired` and writes nothing; the other first, `retire!` still writes and the revealed or drawn game is then retired; no other error.
- `a status broadcast after the retirement sends nothing` — Given a seat object loaded before, when `broadcast_seat_status`, then no message on `seat_status:<id>`.

**Implements:** FR-3, FR-2 | **Satisfies:** AC-2.7, AC-6.3
**Depends on:** T1
**Wave:** 2

## Wave 3: Addresses

### Task T3: The confirmation, the refusals and the native rule

**Files:**
- Create: `app/controllers/retirements_controller.rb`, `app/views/retirements/show.html.erb`, `app/views/seat_orders/retired.html.erb`, `spec/requests/retire_spec.rb`, `spec/requests/retired_writes_spec.rb`
- Modify: `config/routes.rb`, `config/native/path-configuration.v1.json` (the close rule becomes `^/games/[^/]+/host/(close|retire)/?(\\?.*)?$`), `app/controllers/{draws,reopenings,reveals,step_ins,closings,board_flags,seat_orders,order_pickers}_controller.rb`, `app/controllers/concerns/game_access.rb` (`active_step_in` is nil for a retired game), `spec/requests/native_rules_routes_spec.rb` (the count of sheets goes from 14 to 15), `app/views/hosts/show.html.erb` (the "Retire this game" button, secondary, last in the host section, unless retired), `spec/support/secrecy_routes.rb` (both routes `shows: :none, revealed: :none`; the GET swept; the MOUNT sentence adds "or retired"), `spec/support/native_pages.rb` (`:sheet`)

**Interfaces:**
- Consumes: `Game#retire!`, `Game#retired?`, `Game::Retired`.
- Produces: routes `GET|POST /games/:public_id/host/retire` named `game_retire_path(public_id)`; `RetirementsController#show`, `#create` (`require_host`, `no_store`, `game_over!` when retired); `rescue Game::Retired` in the seat orders, board flags, reveals, step-ins, reopenings and draws controllers (the dismissal and position editor controllers already rescue its parent, `Game::Over`). In board flags it comes before the `Game::Over` rescue.

**Test cases:**
- `the host page offers Retire at every stage and not after` — five stages offer the link; a retired game's page does not.
- `the confirmation says what retiring does` — paragraphs in the spec's order and words, the conditional ones for finished / unrevealed / joining open; `no-store` and the no-cache tag; no order, count or power name; nothing written.
- `the post retires and lands on the host page with no banner`, and `a second post or a GET is the same 303`.
- `everyone but the host gets the stranger response and writes nothing` — seat cookie, other account, signed out, legacy host cookie, unknown id, for GET and POST.
- `the post needs the forgery token`.
- `a save left open gets the retired 409 whatever it sends` — PUT for the unrevealed and a revealed number, with a good body, `submit=1` and `orders=x`: 409, title "Game retired", the sentence, one link to the seat page, no stored order in the body, nothing written.
- `a seat's order screen and picker go to the seat page`, and `a revealed phase's go to its results`.
- `a stepped-in address is the stranger response and no page draws the bar`; `leaving still works`.
- `every host route answers 303 to the host page with no banner` — reveal, reopen, draw, step-in, reissue, position editor (GET and write), dismiss, close joining (GET and POST); nothing written.
- `the one-time QR page still shows a code issued before the retirement`.
- `a board flag answers with the retired sentence`, a too-long note included.
- `a retired game's join code is unknown on every join route`.
- `each write that loses the race answers the same way` — Given a retirement that lands after the controller's own checks and before the write (the game is retired inside a stub of the model method being called, which then calls the original; the pattern of `spec/requests/reopening_spec.rb`), then: a save is the retired 409 with nothing stored; a board flag gives the retired sentence; reveal, draw, reopen, step-in, reissue, dismissal and one position-editor write are a 303 with no banner; a close of joining and a join write nothing. Never a 500.
- Route-table, native-rule and sweep specs pass with the two routes.

**Implements:** FR-2, FR-3 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-1.5, AC-2.1, AC-2.2, AC-2.3, AC-2.4, AC-2.5, AC-2.6
**Depends on:** T2
**Wave:** 3

## Wave 4: Pages

### Task T4: What the pages of a retired game show

**Files:**
- Create: `app/views/shared/_retired.html.erb`, `app/views/histories/entries/_retirement.html.erb`, `spec/requests/retired_pages_spec.rb`
- Modify: `app/helpers/{game_over,step_ins,game_cards}_helper.rb`, `app/models/game.rb` (`retirement_entry`), `app/controllers/{games,hosts}_controller.rb` (`@over = @game.retired? || !@phase.open?`), `app/views/{games,hosts,histories,results,host_results,replaced_results}/show.html.erb`, `app/views/results/_live.html.erb` (no stream source when retired), `app/channels/results_channel.rb` (a retired game makes any well-formed name behind), `spec/channels/{results,host_flags,seat_status}_subscription_spec.rb` (use the existing files' names and `type: :channel`)

**Interfaces:**
- Consumes: `Game#retired?`, `Game#retired_at`, `Phase#open?` (true on a retired page's current phase means the game had not ended).
- Produces: `StepInsHelper#table_date(time)` → `<time>` tag, "%-d %b %Y" in `table_zone`; `GameOverHelper#retired_text(game)`; `Game#retirement_entry` → `Game::RetirementEntry(game)` with `kind` `:retirement` and `created_at`, or nil.

**Test cases:**
- `the seat page of a retired unfinished game` — line, history link, latest and earlier results, the step-in notice for a stepped-into seat; no order link, count, status list, board check, board-change, reopening or skipped note.
- `the host page of a retired game` — line, results, history link, seats without links; no reveal, edit, step-in, reissue, draw, reopen, retire, close control, QR, code, status list or flag banner.
- `a won and a drawn game keep their ending beside the line` — seat, host and history pages.
- `an unfinished retired game shows no ending` — no "Game over", "The game is over." or standings on any page.
- `results and replaced results pages carry the line`.
- `the history's first row says when the host retired it`, above a standing draw; `a never revealed game still says No phase has been revealed yet` to a seat and to the host with no events.
- `no page of a retired game carries a signed stream name` — seat, host, history, both results pages, for unfinished, won and drawn games.
- `a phone that slept is refreshed once` (channel specs) — the results channel transmits one refresh for a numbered name and for an over name; the host-flag channel for its name; the status channel transmits nothing. The last two need no code after T1 and pin it.
- `retiring sends nothing on the status or host-flag stream`.
- `a results address for the unrevealed phase stays the stranger response`, and `for a reopened one a seat or the host goes to their own page`.

**Implements:** FR-1, FR-4, FR-5 | **Satisfies:** AC-3.1, AC-3.2, AC-3.3, AC-3.4, AC-3.5, AC-3.7, AC-3.8, AC-4.1, AC-4.5, AC-4.6, AC-6.2, AC-6.3
**Depends on:** T3
**Wave:** 4

## Wave 5: The reopened phase's public record

### Task T5: Give back what was public

**Files:**
- Create: `spec/requests/retired_reopened_spec.rb`
- Modify: `app/models/game.rb` (`BoardFlagEntry`), `app/models/game_history.rb`, `app/models/phase_results.rb` (refuses an unrevealed phase only without `replaced:`), `app/controllers/replaced_results_controller.rb`, `app/views/histories/show.html.erb` (seat block `[data-reopened-block]`, headed with the phase title), `app/views/histories/entries/_reopening.html.erb` (link also when `game.retired?`), `spec/models/game_history_spec.rb`, `spec/models/phase_results_replaced_spec.rb`, `spec/support/secrecy_routes.rb` (the history and replaced sentences)

**Interfaces:**
- Consumes: `Game#history_entries`, `Reopening#revealed_at`, `Game#retired?`.
- Produces: `GameHistory#reopened_block` (Array of entries; empty for the host, for a game not retired and for an unrevealed phase with no reopening; counted by `empty?`; the latest replaced reveal is read from the `:reopening` entries' `revealed_at`); `Game::BoardFlagEntry.new(flag:, as_of: nil)` whose `cleared_by`, `cleared_at` and `left_open?` show only an ending before `as_of`.

**Order of work:** (1) the block test, seen failing; (2) the block built with plain entries; (3) the flag test, seen failing by printing the dismissal time; (4) `as_of`. That way the flag test is shown able to catch the leak.

**Test cases:**
- `a flag dismissed after the reopening reads to a seat as still open` — Given a flag raised before the reveal, reopen, dismiss, retire: the seat's row ends "it was still open when the phase was revealed." with no dismissal time; the host's row gives the dismissal. The same for a flag ended by an edit, and one never ended.
- `a seat reads the reopened phase's public record and nothing after the replaced reveal` — a step-in, reissue, edit and flag before the reveal show; the same four made after the reopening do not; the reopening row and its link show; a withdrawn draw's row shows.
- `a flag ended before the replaced reveal keeps its ending`, and a model example of `BoardFlagEntry.new(flag:, as_of:)`.
- `the seat block holds nothing a removed phase held` (no `[data-removed]`), and a game retired on a reopened first phase does not also say "No phase has been revealed yet."
- `two reopenings use the latest replaced reveal`, and both replaced results answer a seat and the host.
- `while the game goes on a seat still reads nothing of the reopened phase` (unchanged behaviour, pinned).
- `the host's block keeps its rows and links the replaced results`.
- `a stranger gets the stranger response`; `a phase never reopened has no replaced results`.

**Implements:** FR-4 | **Satisfies:** AC-4.2, AC-4.3, AC-4.4
**Depends on:** T4
**Wave:** 5

## Wave 6: Lists

### Task T6: Home and account pages

**Files:**
- Create: `spec/requests/retired_lists_spec.rb`
- Modify: `app/controllers/concerns/resumable_games.rb`, `app/controllers/{home,accounts}_controller.rb`, `app/models/account.rb`, `app/views/home/index.html.erb` (no-cache tag; empty sentence), `app/views/accounts/show.html.erb` ("Retired games"), `spec/support/secrecy_routes.rb` (the home and account sentences)

**Interfaces:**
- Consumes: `Game.listed`, `Game.retired`, `StepInsHelper#table_date`, `SeatsHelper#seat_game_title(game)`.
- Produces: `Account#retired_games?` (a hosted game or a claimed seat in a retired one). The account page reads `Current.account.hosted_games.retired`.

**Test cases:**
- `no card for a cookie, a claimed seat or the host` — the same three viewers had one before.
- `a seat of a retired game still opens` — by cookie, seat link and claimed seat; claiming and releasing still work.
- `the home page is never restored from the cache`.
- `forty newer retired games do not push out an open one` — hosted and claimed.
- `only retired games reads You have no games in play`; `no games at all reads as before`; a claimed-seat-only account too.
- `the account page lists the host's retired games, newest retirement first` — title, "Retired <date>", "Open" to the host page; none drawn with none; not for another account; a claimed seat stays in "Your seats".
- `at most 40, with a fixed number of queries`.

**Implements:** FR-5 | **Satisfies:** AC-4.5, AC-5.1, AC-5.2, AC-5.3, AC-5.4
**Depends on:** T5
**Wave:** 6

## Wave 7: Secrecy proofs

### Task T7: The sweep over retired games

**Files:**
- Modify: `spec/requests/order_secrecy_spec.rb`

**Interfaces:**
- Consumes: `Game#retire!`, the sweep's `snapshot`, `differences`, `set_orders`, `name_in_exactly_the_allowed_pages`.
- Produces: nothing.

**Test cases:**
- `a retired game answers every viewer the same` — the snapshot's viewers plus England (`england_phone`, added for these cases): orders none, one, all, other and submitted, each set unretired (`update_columns(retired_at: nil)`) and retired again at one frozen instant; no difference, and no response holds an order's JSON.
- `a game retired on a reopened phase answers every viewer the same` — phase 1 revealed and reopened, England's orders in it changed after the reopening, then retired; same comparison, England included, with the context's open number 1 so `/phases/1/replaced/1` is swept; England's later order words appear nowhere.
- `a retired game's name shows on the host page and the host's account page only` — with an allowed set of its own for the retired state.
- Red first: with `return redirect_to(...)` for a retired order screen removed, the first case fails (checked once, then restored).

**Implements:** FR-2 | **Satisfies:** AC-3.6, AC-3.7
**Depends on:** T6
**Wave:** 7

## Wave 8: In the browser

### Task T8: System and media specs

**Files:**
- Create: `spec/system/retire_game_spec.rb`, `spec/system/retire_game_media_spec.rb`

**Interfaces:**
- Consumes: T3 to T6; `CableStreams`, `sign_in_as_host`, `with_viewport`, `media`.
- Produces: nothing.

**Test cases:**
- `the host retires at phone width` — from the host page through the confirmation; no sideways scroll; the danger button is a full tap target; the host page then shows the line.
- `a seat phone and an order screen change without a reload` — after the host retires, the seat page shows the line and the order screen's phone lands on the seat page.
- `Back to the home page shows no card`.
- Media: screenshots of the confirmation and a retired seat page at 360, and a short GIF of the host retiring.

**Implements:** FR-5 | **Satisfies:** AC-1.2, AC-6.1, AC-5.1
**Depends on:** T7
**Wave:** 8

## Wave 9: Documents

### Task T9: Fold the rules into the behavior documents

**Files:**
- Modify: `docs/behavior/{phase-lifecycle,games-and-joining,secrecy,live-updates,results-and-history,access,native-shells,orders}.md`, `CHANGELOG.md`; `docs/behavior/board.md` if its flag wording needs it

**Interfaces:**
- Consumes: the behaviour built in T1 to T8.
- Produces: nothing.

**Test cases:**
- `doc pointers and retired specs` — `bundle exec rspec spec/docs` passes.
- Each of the spec's Functional Requirements and "Secrecy rules" has one present-tense sentence in a behavior document, with its reason.

The spec folder is deleted after the final review, which reads it, and before the pull request is marked ready.

**Implements:** FR-1, FR-2, FR-3, FR-4, FR-5 | **Satisfies:** AC-3.6
**Depends on:** T8
**Wave:** 9

## Wave 10: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 10

- Run the suite command from Global Constraints and confirm it passes.
- Ask the coordinator for a system slot, run `bundle exec rspec`, and report "slot released" with the SHA and result.
- Check every acceptance criterion of the spec against a named test.
