# Implementation Plan: Delete an account, first pull request (data)

**Goal:** The deletion itself, its migrations, the hand-over record, the host-write guard, the host-right rule, what others see, and the operator's task. No delete button yet.
**Spec:** docs/specs/419-delete-account/spec.md (Stories 1 to 4 and 6, FR-1 to FR-7). Stories 5 and 7 get their own plan.
**Created:** 2027-01-01

## Global Constraints

- Paths are under `web/`. Nothing outside `web/` changes. `config/deploy.yml` is not touched.
- Ruby 4.1.0. No new dependency, no CSS, no stylesheet change, existing components only.
- The address reaches no log, no URL and no output that was not given it.
- Words on screen are the spec's Words table, verbatim.
- No spec or criterion number in any comment or test description. A comment gives its reason or points at a system document and heading.
- Every public method added to a model or access concern has a YARD docstring; `.yardopts` lists the two new models so `spec/docs/yard_coverage_spec.rb` reads them.
- `spec/models/saved_order_boundary_spec.rb` allows no `through: :seats` association on `Game`; do not loosen it.
- A guard read under the write lock is read uncached.
- Test first. Run named spec files only, one run at a time: `mise x -C <web> -- bundle exec rspec <files>`; expect 0 failures. Never the full suite or all of `spec/system` locally. `bin/rubocop` clean before each commit.
- Commits end with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`.

## Review Focus

1. **A host write already in flight revives a hostless game or acts on a handed-over one.** Pinned in T2: "every host write route refuses a host who lost the game under it".
2. **The former host's step-in cookie opens a seat for the new host.** Pinned in T3: "a step-in made before a hand-over is not active, at the same instant either".
3. **A table rebuild loses rows, indexes or child records on a filled database.** Pinned in T1: "up and down keep every row, index, foreign key and id".
4. **A failure part-way leaves a partial deletion.** Pinned in T4: "rolls everything back when a late step raises".
5. **The address survives in some column, or is logged.** Pinned in T4: "leaves the address in no column of any table" and "logs no address at debug".

## Wave 0: Contracts and Stubs

### Task T0: Contracts and stubs

**Implements:** FR-1
**Files:** `app/models/account_deletion.rb`, `spec/models/account_deletion_spec.rb`
**Interfaces:**
- Consumes: nothing.
- Produces: the signatures below.

**Test cases:**
- `refuses a running game with no choice` — Given an account hosting a running game, when `run!(account)`, then `Refused` with reason `:choices` and the account is still there.
- `deletes an account that hosts nothing` — Given a plain account, when `run!(account)`, then no account row remains.

**Depends on:** nothing
**Wave:** 0

```ruby
# app/models/account_deletion.rb — stub
class AccountDeletion
  RETIRE = "retire".freeze
  class Refused < StandardError
    attr_reader :reason # :only_admin or :choices
    def initialize(reason)
      @reason = reason
      super(reason.to_s)
    end
  end
  RunningGame = Data.define(:game, :candidates)   # candidates: power ids, RulesEngine order
  Result = Data.define(:handed, :retired, :hostless, :invitations, :sign_in_links) # counts
  Forgotten = Data.define(:invitations, :sign_in_links)

  def self.running_games(account) = raise(NotImplementedError)            # -> Array<RunningGame>
  def self.run!(account, choices: {}) = raise(NotImplementedError)        # choices: { public_id => power | RETIRE } -> Result
  def self.forget_address!(email) = raise(NotImplementedError)            # -> Forgotten
  def self.flush_live_updates! = raise(NotImplementedError)               # -> void
end

# Signatures other tasks add
# Account::Gone < StandardError
# Game::NotHost < StandardError
# Game.hosted_now?(id, account_id)        -> Boolean, uncached
# Game.require_host_now!(id, account_id)  -> nil, raises NotHost; a nil account_id asks nothing
# Game#hand_to!(seat)                     -> Handover
# Game.release_hosted!(account_id)        -> Integer (games left without a host)
# Game#write_retirement!                  -> Boolean, no broadcast
# Game#announce_host_change               -> void
# Game#new_host_notice?(seat)             -> Boolean
# Game#handover_entries                   -> Array<Game::HandoverEntry(created_at, power)>, newest first
# Handover.latest_at(game_id)             -> Time or nil
# Invitation.forget!(account_id:, email:) -> Integer rows removed or cleared (account_id may be nil)
```

Write the two contract tests, run them and see them fail. Commit the stub and tests: `test(419): add contract tests`.

## Wave 1: Data

### Task T1: Migrations and the hand-over record

**Files:**
- Create: `db/migrate/20270101120000_allow_hostless_games_and_record_handovers.rb`, `db/migrate/20270101120100_make_invitation_sender_optional.rb`, `app/models/handover.rb`, `spec/migrations/account_deletion_migrations_spec.rb`, `spec/models/handover_spec.rb`
- Modify: `db/schema.rb`, `.yardopts`, `app/models/game.rb` (the comment on `host_account`), `app/models/seat.rb` (association), `app/models/invitation.rb` (`optional: true`), `spec/models/game_host_spec.rb` (its first example becomes "never both a host and a link; neither is allowed"), `spec/support/host_account.rb` (comment)

**Interfaces:**
- Consumes: nothing.
- Produces: `Handover(seat_id, created_at)`, read-only once written; `Seat has_many :handovers, dependent: :restrict_with_exception`; `Handover.latest_at(game_id)`. A game reads its hand-overs as `step_in_history` does, `Handover.joins(:seat).where(seats: { game_id: id })`, with no association on `Game`; columns `games.host_by_handover` (false), nullable `invitations.sent_by_id`; check `games_have_no_link_beside_a_host`.

**Notes:** explicit `up` and `down` in both. First migration `up`: swap the checks, clear digests starting `void-`, add the column, create the table. `down`: remove the new check, give each game with neither host nor digest `'void-' || lower(hex(randomblob(32)))`, restore `games_have_one_host_or_one_link`, drop the table and column. Second `down`: delete invitations with no sender, then NOT NULL. The spec file runs the migrations on its own SQLite file through an abstract `ActiveRecord::Base` subclass and `Migration#exec_migration(connection, direction)` inside `connection.transaction`, after running every earlier migration there, so the app's test database is untouched. The file removes the extra connection pool when it ends, so later specs never pin a connection to the scratch database. The file sets `use_transactional_tests = false`, so the migration's transaction is a real one and deferred foreign keys are checked at its commit. Generate `db/schema.rb` with `DATABASE_URL=sqlite3:<scratch file>` (`db:schema:load` then `db:migrate`) and check the diff holds only these changes.

**Test cases:**
- `up and down keep every row, index, foreign key and id` — Given accounts, games (one with a host link), seats, phases, saved orders, submissions, step-ins and invitations, when both migrations run up then down, then rows of every table but the new columns are equal, `PRAGMA foreign_key_check` is empty, the partial join-code index is intact and ids stay AUTOINCREMENT.
- `up allows a game with neither host nor link and still refuses both` — Given the migrated file, then the first insert succeeds and the second raises a check violation.
- `down gives a hostless game a link no token matches, and up removes it` — Given a hostless game, when down, then its digest starts `void-` and `Token.match?` is false for it; when up again, then it is NULL.
- `down deletes only invitations with no sender` — Given one with and one without, then only the second is gone.
- `a hand-over cannot be changed or removed through the record` — `update!` and `destroy` raise `ActiveRecord::ReadOnlyRecord`.

**Implements:** FR-1 | **Satisfies:** AC-2.1
**Depends on:** Wave 0
**Wave:** 1

## Wave 2: The host-write guard (one commit of its own)

### Task T2: Every host write asks again who the host is

**Files:**
- Modify: `app/models/game.rb`, `app/models/phase.rb`, `app/models/seat.rb`, `app/controllers/concerns/game_access.rb`, `app/controllers/concerns/position_editing.rb`, `app/controllers/{reveals,reopenings,draws,retirements,closings,reissues,step_ins,board_flag_dismissals,seat_orders}_controller.rb`
- Create: `spec/requests/host_write_guard_spec.rb`, `spec/models/game_host_guard_spec.rb`

**Interfaces:**
- Consumes: nothing new (the spec uses `games.assign_host!` to take the game away; no migration needed).
- Produces: `Game::NotHost`; `Game.require_host_now!(id, account_id)` (uncached); keyword `by: nil` (an account id) on `Phase#reveal!`, `Game#reopen_latest!`, `#declare_draw!`, `#retire!`, `#close_joining!`, `#reissue_seat!`, `#step_in!`, `#edit_position!`, `#dismiss_board_flag!`, `Seat#save_orders!`. `GameAccess` rescues `Game::NotHost` with `stranger!(@game)`.

**Notes:** each writer calls the guard first inside its own transaction, before the retired guard. `close_joining!` becomes a transaction. Every host controller passes `by: Current.account.id`; `SeatOrdersController` passes it only on a stepped-in page. `GameAccess#game_over!` first answers `stranger!` when `Game.hosted_now?` is false for the signed-in account: a controller's own phase check can see the game retired by the deletion before any writer runs.

**Test cases:**
- `every host write route refuses a host who lost the game under it` — table over the 14 writing routes (close, retire, reissue, step-in, stepped-in save, flag dismissal, reveal, reopen, draw, unit add, unit move, unit removal, owner, date): the game is reassigned on a second connection (`use_transactional_tests = false`, as `step_in_concurrency_spec.rb`) just before the model write; then 404 with the stranger page and no row of the game changed.
- `the table holds every host write route` — Given `Rails.application.routes`, every non-GET route under `/games/:public_id/host` except `host-link` and the step-in `delete` is in the table.
- `a former host of a retired game gets the stranger page, not game over` — Given retirement and reassignment both landing first, then 404.
- `a writer given no account asks nothing` — model calls without `by:` work as before.
- `a writer given the host works` — each writer with `by:` the host's id writes.
- `the guard reads past a warmed query cache` — inside `ActiveRecord::Base.cache`, call `require_host_now!` once, reassign inside `uncached(dirties: false)`, assert the cached read still says the old host, then expect `NotHost`.
- `a reveal whose game the deletion retires after the host check answers the stranger page, not game over`.

**Implements:** FR-2 | **Satisfies:** AC-2.6
**Depends on:** Wave 0
**Wave:** 2

## Wave 3: Hand-over rules

### Task T3: The host's own seat, step-ins, host right

**Files:**
- Modify: `app/models/game.rb`, `app/models/step_in.rb`, `app/models/account.rb`, `app/controllers/concerns/resumable_games.rb` (preload `seats: :handovers`)
- Create: `spec/models/game_handover_spec.rb`, `spec/requests/handover_spec.rb`
- Modify: `spec/models/account_host_right_spec.rb`, `spec/lib/games_assign_spec.rb`

**Interfaces:**
- Consumes: `Handover`, `host_by_handover`.
- Produces: `Game#hand_to!(seat)` (sets host account, `host_by_handover`, writes the record, in one transaction); `Game#host_seat` (latest hand-over's seat, else lowest id); `Game.release_hosted!(account_id)` (clears the host of every game the account hosts, closes joining where open); `Account::Gone`.

**Notes:** `host_seat` preloads `handovers` onto the loaded seats with `ActiveRecord::Associations::Preloader` (nothing when the home page already preloaded them, one query otherwise) and picks the latest by `created_at`, `id`. `has_hosted?` filters the loaded `hosted_games` in memory, so the admin Hosts page gains no query per account. `StepIn#active?` also needs `created_at > Handover.latest_at(game_id)`. `has_hosted?`, `with_host_right`, `remove_host_right` count only `host_by_handover: false` games. `assign_host!` marks the previous host only for a counting game and sets `host_by_handover: false`.

**Test cases:**
- `the host's own seat follows the latest hand-over` — two hand-overs; then the second seat; with none, the first seat.
- `releasing or reissuing it does not move it`.
- `the new host opens their own seat with no step-in and finds the former host's power in the step-in list`.
- `a step-in made before a hand-over is not active, at the same instant either` — travel_to frozen; former host's step-in cookie, new host signs in on that browser; no bar, and the stepped-in orders URL is the stranger page.
- `the former host's phone holds an ordinary guest seat` — seat cookie plus old step-in cookie: no host control, no step-in.
- `a game taken over gives no right to create` — invite-only, during and after; invited account that took one over can still have its right removed and is listed only for the invitation.
- `games:assign does not mark a taken-over account, and gives the assignee host right`.
- `the home page's query count does not grow with handed-over games` — one and three games, same count.

**Implements:** FR-4, FR-5, FR-6 | **Satisfies:** AC-3.5, AC-3.7, AC-3.8, AC-3.9, AC-3.10, AC-3.11
**Depends on:** Waves 1, 2
**Wave:** 3

## Wave 4: The deletion

### Task T4: AccountDeletion

**Files:**
- Modify: `.yardopts`, `app/models/account_deletion.rb`, `app/models/invitation.rb`, `app/models/game.rb`, `app/models/account.rb` (association comment), `spec/models/account_deletion_spec.rb`, `spec/models/status_broadcast_scan_spec.rb`, `spec/models/host_access_scan_spec.rb` (only if a new file names a host column)
- Create: `spec/models/account_deletion_games_spec.rb`, `spec/models/account_deletion_race_spec.rb`

**Interfaces:**
- Consumes: `hand_to!`, `release_hosted!`, `Account::Gone`.
- Produces: the stub's methods; `Invitation.forget!`; `.yardopts` lists `account_deletion.rb`; `Game#write_retirement!` (what `retire!` writes, which `retire!` now calls); `Game#announce_host_change` (`broadcast_results_refresh`, the fifth sender).

**Notes:** `run!` is one `Account.transaction` around `uncached`: account still there (else `Account::Gone`); last admin (`:only_admin`); every running hosted game has a valid choice (`:choices`; a choice for any other game is ignored); hand over or retire; `release_hosted!`; `Invitation.forget!`; delete sign-in links and passkey challenges; `destroy!` (passkeys and sessions delete, claims nullify). After commit: `announce_host_change` for every hosted game that was not already retired, then disconnect `ActionCable.server.remote_connections.where(account_id:)`, each failure rescued and logged by class. `flush_live_updates!` is `ActionCable.server.pubsub.shutdown`: Solid Cable writes from a thread a short process would not wait for. The scan spec lists `account_deletion.rb` as the one other file naming the cable, and asserts it only disconnects and flushes.

**Test cases:**
- `leaves the address in no column of any table` — the full account of Story 1's first criterion; every table scanned case-insensitively, after first asserting that the same scan finds it in `accounts`, `invitations` and `sign_in_links`; account, passkey, session, challenge and link rows gone.
- `logs no address at debug` — logger at `debug` captured through `run!`; the capture is asserted to hold the deletion's SQL.
- `keeps every seat, order, submission, phase and history of a finished and a running game` — snapshot before and after, claims cleared only.
- `invitations` — admin with pending, used, expired, withdrawn: three gone, used one keeps no sender; used by another and holding the address: address cleared; used by the account: gone.
- `refuses the only admin and changes nothing`.
- `leaves a finished and a retired game with no host and no link, not claimable` and `closes joining on a finished game`.
- `hands a game to the chosen seat` — host, mark, one record, no phase, order, seat or joining change.
- `retires as the host's own retirement does` — same columns as `retire!` leaves.
- `refuses a choice that is no candidate` — unclaimed power, unknown power, the host's own.
- `rolls everything back when a late step raises` — stub `destroy!` to raise after a hand-over; nothing changed, no broadcast.
- `refreshes after the commit, once per hosted game not already retired, and closes the account's connections`.
- `a broadcast or disconnect failure does not undo the deletion`.
- `the second deletion raises Account::Gone`.
- Races where the other action commits first: candidate releases, is reissued or deletes; another admin goes; a reveal ends the game; a draw; a reopening; a game is created, a playtest game claimed or `games:assign` run (each refuses with `:choices`); a seat claimed, an invitation accepted or sent (each removed or cleared). Each example inside `ActiveRecord::Base.cache` first runs the guard's exact query, makes the change inside `uncached(dirties: false)`, asserts the cached read is still stale, then calls `run!` (as `game_draw_spec.rb`). A refused `run!` is never the warm-up: its rollback clears the cache. Make the change by writing rows, as `game_reopen_spec.rb` does: `reopen_latest!` and `declare_draw!` open their own `uncached` block, which turns cache clearing back on. `running_games` itself has no `uncached` (`run!` wraps it), so it can serve as the warm-up read. No deletion route exists yet, so the second plan owes the same rows as request specs.

**Implements:** FR-1, FR-3 | **Satisfies:** AC-1.1, AC-1.2, AC-1.5, AC-1.6, AC-1.7, AC-1.8, AC-2.1, AC-2.4, AC-3.1, AC-3.2, AC-3.3, AC-3.4, AC-6.3, AC-6.4
**Depends on:** Wave 3
**Wave:** 4

## Wave 5: Requests in flight

### Task T5: A deleted account's request is signed out, never a 500

**Files:**
- Modify: `app/controllers/concerns/authentication.rb`, `app/controllers/passkey_sign_ins_controller.rb`, `app/models/invitation.rb` (`accept!`)
- Create: `spec/requests/account_deletion_races_spec.rb`

**Interfaces:**
- Consumes: `AccountDeletion.run!`, `Account::Gone`.
- Produces: `Authentication` rescues `ActiveRecord::InvalidForeignKey` and `Account::Gone`: when `Current.account` no longer exists (uncached) it ends the session and answers 303 to sign-in, or 401 `{"error":"signed_out"}` for JSON; otherwise it re-raises.

**Notes:** passkey sign-in checks the account and starts the session in one transaction, else `refused`. `accept!` first raises `Account::Gone` when the account row is gone. Each example deletes on a second connection between the page's checks and the write (`use_transactional_tests = false`).

**Test cases:**
- `a phone that holds a deleted account's claimed seat still opens it, and a browser without the cookie does not`.
- `signing in again with a deleted address makes a new account with no games, seats, passkeys or rights`.
- `create a game`, `claim a seat`, `claim a playtest game`, `accept an invitation` — deletion first: nothing written, redirected to sign in.
- `passkey sign-in` — 422 `refused`, no session row. `passkey registration` — 422 `refused`, no passkey row.
- `sign-in link and code` — deletion before the redeem: "didn't work", no account made; sign-in first: session goes with the account.
- `an admin sending an invitation while deleted` — no row.
- `the chosen candidate's release applies after the deletion, their reissue is refused`.
- `a reveal, a draw and a reopening in flight write nothing` — covered by T2's guard; one example each through the deletion itself, including a reopening of a finished game it left hostless.
- `a foreign-key error for a living account still raises`.

**Implements:** FR-3 | **Satisfies:** AC-1.3, AC-1.4, AC-2.6
**Depends on:** Wave 4
**Wave:** 5

## Wave 6: What others see

### Task T6: Seat notice, history, admin words, hostless pages

**Files:**
- Modify: `app/models/game.rb`, `app/controllers/games_controller.rb`, `app/views/games/show.html.erb`, `app/views/histories/show.html.erb`, `app/views/admin/games/index.html.erb`, `app/views/admin/invitations/index.html.erb`
- Create: `app/views/histories/entries/_handover.html.erb`, `spec/requests/handover_pages_spec.rb`, `spec/requests/hostless_game_spec.rb`, `spec/requests/handover_secrecy_spec.rb`, `spec/system/handover_live_spec.rb`

**Interfaces:**
- Consumes: `AccountDeletion.run!`, `host_seat`.
- Produces: `Game#new_host_notice?(seat)` (latest hand-over is this seat, its claim is the host account, game not over, and no phase revealed since, a reveal a reopening took back counted from `reopenings.revealed_at`); `Game#handover_entries`; `Game::HandoverEntry` with `kind` `:handover`.

**Notes:** the notice is a `shared/banner` of kind `info`, marker `new-host`, on `games/show` only; signed in as the host it is followed by a "Go to the host page" button. The history section sits outside the timeline and uses `histories/_event_log`. Admin games reads "No host yet" only for `claimable?`, else "No host". Take phone-width pictures of the notice and history with a `media: true` spec.

**Test cases:**
- `tells the new host on their seat page until the next reveal` — signed in: the line and the button; signed out with the seat cookie: the sign-in line.
- `stays gone after the reveal that ended it is reopened`.
- `says nothing on a released or reissued seat, a retired or finished game, or an earlier hand-over's seat`.
- `the history says who took over and when, during an open phase and in a retired game, and still after a reassignment`.
- `a hostless game answers every host route with the stranger page and writes nothing` — stranger, seat, another account, admin, old `host_` cookie, old host link; every host route of `SecrecyRoutes`.
- `its seat, history, results and board pages answer 200 with no host control`.
- `admin lists` — "No host", "No host yet", "Sent by a deleted account".
- `new and former host read nothing without a step-in` — every readable route of the secrecy table for both viewers, unchanged when another seat changes its orders.
- `the new host can do what a host does` — reveal, reissue (former seat's orders deleted first), step-in recorded, retire.
- System: `an open host page reloads to the stranger page and an open seat page shows the notice` — `server_holds` and `confirmed`.

**Implements:** FR-6, FR-7 | **Satisfies:** AC-2.2, AC-2.3, AC-2.5, AC-3.6, AC-6.1, AC-6.2, AC-6.3
**Depends on:** Wave 4
**Wave:** 6

### Task T6b: Deleted rows leave the database files

**Files:**
- Modify: `config/database.yml`, `app/models/account_deletion.rb`, `db/schema.rb`
- Create: `db/migrate/20270101120200_wipe_deleted_rows.rb`, `spec/models/account_deletion_bytes_spec.rb`, `spec/migrations/wipe_deleted_rows_spec.rb`

**Interfaces:**
- Produces: `AccountDeletion.empty_write_ahead_log`; `pragmas: { secure_delete: true }` for every database.

**Notes:** the checkpoint (`PRAGMA wal_checkpoint(TRUNCATE)`) runs after the commit and never raises. The migration runs `VACUUM` outside a transaction and never fails a deploy. T7 adds `bin/rails accounts:wipe` for the same rewrite by hand, and calls the checkpoint after `forget_address!`.

**Test cases:**
- `is in no byte of the database or its log once the account is deleted, nor is the name` (fails without either half).
- `still deletes, and logs no address, when another reader keeps the log from being emptied`.
- `leaves no byte of a row deleted earlier`; `finishes and says how to do it by hand when another writer holds the database`.

**Implements:** FR-1 | **Satisfies:** AC-1.9, AC-1.10
**Depends on:** Wave 4
**Wave:** 6

## Wave 7: The operator's task

### Task T7: `accounts:delete`

**Files:**
- Create: `lib/tasks/accounts.rake`, `spec/lib/accounts_delete_task_spec.rb`
- Modify: `lib/tasks/games.rake`, `spec/lib/games_assign_spec.rb`

**Interfaces:**
- Consumes: `running_games`, `run!`, `forget_address!`, `flush_live_updates!`, `Account::Gone`.
- Produces: `bin/rails accounts:delete EMAIL=<address> [HAND=<public id>:<power>,…] [RETIRE=1]`.

**Notes:** every line holds ids, powers and counts only. `HAND` must match `<12 letters or digits>:<power id>` per item, each id once, each a running hosted game, each power a candidate; `RETIRE` is blank or `1`. `RETIRE=1` retires every running game not in `HAND`. `games:assign` rescues `ActiveRecord::InvalidForeignKey` and says there is no account.

**Test cases:**
- `deletes, whatever the capitals and spaces of the address, and prints no address`.
- `with running games and no choice, exits non-zero, lists ids and candidate powers, changes nothing`.
- `hands and retires as HAND and RETIRE say`.
- `refuses the only admin and says to add another first`.
- `an address with no account has its invitations and links removed, says how many, exits 0`.
- `no address, not an address, malformed HAND, a game not hosted or over, no candidate, a bad RETIRE` — non-zero, nothing changed.
- `flushes live updates before it ends`.
- `games:assign to an account deleted meanwhile says there is no account`.

**Implements:** FR-3 | **Satisfies:** AC-4.1, AC-4.2, AC-4.3, AC-4.4, AC-4.5, AC-4.6
**Depends on:** Wave 4
**Wave:** 7

## Wave 8: Documents

### Task T8: System documents, README, CHANGELOG

**Files:**
- Modify: `docs/behavior/{access,admin,phase-lifecycle,secrecy,orders,games-and-joining,live-updates,results-and-history}.md`, `README.md`, `CHANGELOG.md`, `docs/specs/419-delete-account/progress.md`

**Interfaces:**
- Consumes: the behavior built.
- Produces: nothing.

**Notes:** present-tense rules, each once: access.md gets a "Deleting an account" section and loses "no hand-over" and "cannot be deleted"; admin.md the host-right exception, optional sender and words; phase-lifecycle.md the host-write guard; orders.md step-ins ending at a hand-over and the host's own seat; live-updates.md the fifth sender; results-and-history.md the history section. README: the task, what backups and old logs still hold, and to take a backup before this release because rolling it back loses the hand-over records. CHANGELOG under "Unreleased", "Added", with the same warning.

**Test cases:**
- `documents hold` — `spec/docs/doc_pointers_spec.rb`, `retired_specs_spec.rb`, `design_system_spec.rb`, `yard_coverage_spec.rb` pass.

**Implements:** FR-1, FR-4 | **Satisfies:** AC-1.1
**Depends on:** Waves 5, 6, 7
**Wave:** 8

## Wave 9: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs of Stories 1 to 4 and 6
**Depends on:** All earlier waves
**Wave:** 9

- Run every new and changed spec file, plus `spec/models/*scan*`, `spec/models/*boundary*`, `spec/models/game_host_spec.rb`, `spec/requests/{order_secrecy,retired_writes,home_games,home_claimed_seats,history,turn_block,resume_secrecy,over_game,admin_games,admin_invitations,admin_hosts}_spec.rb`, `spec/docs`, `spec/styles/words_spec.rb`; then `bin/rubocop`.
- Implementation review (Opus, read-only), push, draft pull request (`Part of #419`), `bin/pr-media`, CI runs the full suite.
- Check each criterion against evidence.
