# Plan 044: Claim a guest seat with an account

**Spec:** `web/docs/specs/044-claim-seat/spec.md` v0.3.0 (Gate A approved; Phase 0 sets Approved, v1.0.0, and patches D4 to the mechanism #43 built: v1.0.1)
**Review:** Opus round 1 taken in this revision (4 blocking, many non-blocking); not re-reviewed
**Branch:** `web/44-claim-seat`  **Side:** `web/` only
**Needs:** #43's return path (Phase 8 only) and #174 (Phase 9 only). Phases 0 to 7 depend on neither.

## Goal

A guest who holds a seat by cookie and is signed in can claim it with one tap; a claimed seat opens on any device where the account signs in; the cookie keeps working; a host reissue clears the claim; one seat per account per game; the account page lists claimed seats with Open and Release; `.callout` is built and on `/styleguide`.

## Gates

- **Simplicity (<= 3 new components):** one column (`seats.account_id`), one controller for claim (`SeatClaimsController`), one for release (`SeatReleasesController`), one partial (`seats/_callout`). Everything else edits existing files. No new gem, no new cookie, no new table.
- **Anti-abstraction:** no service object. The claim is one method on `Seat`; the fallback is one method in `GameAccess`.
- **Integration-first:** Phase 1 fixes the model contract (`Seat#claim_by`, `Seat#claimed?`, the unique index) before any controller; Phase 2 fixes `seat_of` before any page reads it.

## Shared-file ownership (agreed through the coordinator)

I own: `seat_claims`, `seats.account_id`, `Seat`, `GameAccess#seat_of` (the account fallback), the seat-page callout, the "Your seats" section of `accounts/show`. #43 owns `GameAccess#host?`/`require_host`, `ResumableGames`, `HomeController`, host routes, the header. `Account` gets my one line `has_many :claimed_seats`; `routes.rb` only my lines. I do not edit `resumable_games.rb`. Whoever merges second re-dumps `db/schema.rb`.

**Other files both Issues touch, to agree through the coordinator before I edit them:** `docs/specs/042-sign-in/spec.md` and `028-resume-game/spec.md` (I take the next changelog rows and say so; the amendments spec finds rows by text, so order does not matter, but two rows with one version number do); `docs/design-system.md` (adjacent catalog rows `.empty-state` and `.callout`: a textual merge only); `styleguide/show.html.erb` and the `components` list in `styleguide_spec.rb`; `spec/support/secrecy_routes.rb`, `spec_amendments_spec.rb`, `CHANGELOG.md`, `README.md` "Signing in" (separate lines each); `authentication.rb` (I change only its header comment; #43's return path is in its own concern `SignInReturn`); `header_link_spec.rb`; `game_access.rb` (I change `seat_of`, add `cookie_seat_of`, and change one line of `stranger!`; #43 owns `host?` and `require_host`). **The stylesheet bytes** (34,795 of 34,816 now) need splitting with #43 once #174 lands: my cost is about 9 bytes, one selector added to the `.host-section` rule.

## Phase 0: Approve the spec, and patch D4 to the real return path

**Files:** `docs/specs/044-claim-seat/spec.md`: Status Approved, Version 1.0.0 (row: approved at Gate A by the coordinator under the maintainer's delegation), then 1.0.1: D4, D2, D3, Words, AC-6.1, AC-6.2 and FR-6 say what #43 built (its spec 043 D12): a concern `SignInReturn` keeps an encrypted, httponly, lax cookie `sign_in_return` for 30 minutes, set only by server code, never from a parameter; accepted targets are whole-string patterns, `/games/<12 letters and digits>` registered for this Issue; all three sign-in routes use it once after success. So the signed-out control is a **button** that posts to the claim route (not a link): the route, for a signed-out holder of a valid cookie, stores the game's own path through `SignInReturn` and redirects to `/sign-in`. This Issue stores and never reads.
**Verify:** `git diff --stat` shows the one file.

## Phase 1: The claim on the seat (model)

**Implements:** D1, D2 (the conditional write), D7, D8. **Satisfies:** AC-1.5, AC-1.6, AC-4.1, AC-4.4, AC-5.2, AC-5.3.
**Files:** create `db/migrate/20261201170000_add_account_to_seats.rb`, `spec/models/seat_claim_spec.rb`; change `app/models/seat.rb`, `app/models/account.rb`, `app/models/game.rb` (`reissue_seat!`), `db/schema.rb`.
**First failing test:** `spec/models/seat_claim_spec.rb` "claims an unclaimed seat for an account": `seat.claim_by(account)` returns `:claimed`, `seat.reload.account_id == account.id` (fails: no column, no method).

Migration:

```ruby
class AddAccountToSeats < ActiveRecord::Migration[8.1]
  def change
    add_reference :seats, :account, foreign_key: true, null: true
    add_index :seats, %i[game_id account_id], unique: true, where: "account_id IS NOT NULL", name: "index_seats_one_account_per_game"
  end
end
```

`Seat` (`belongs_to :account, optional: true`):

```ruby
# A claim ties the seat to an account as a second way in; the token and the cookie are untouched (spec 044 D1, D6).
def claimed? = account_id.present?

# One conditional write: the seat must still carry the token it was read with and have no account, so a seat reissued while the
# request ran is not claimed (spec 044 D2, AC-1.6). :claimed; :already when this account holds it (a double tap); :taken when
# another account holds it or the token changed; :holds_other when the account holds another seat of this game (the unique index).
def claim_by(account)
  rows = Seat.where(id: id, token_digest: token_digest, account_id: nil).update_all(account_id: account.id, updated_at: Time.current)
  return :claimed if rows == 1

  current = Seat.find_by(id: id)
  current && current.account_id == account.id && current.token_digest == token_digest ? :already : :taken
rescue ActiveRecord::RecordNotUnique
  :holds_other
end

# The seat of this game the account holds other than this one, or nil (spec 044 D3's fifth state; its power is named in the sentence).
def other_seat_of(account) = game.seats.to_a.find { |other| other.account_id == account.id && other.id != id }
```

`Account`: `has_many :claimed_seats, class_name: "Seat", dependent: :nullify`.

`Game#reissue_seat!`: before the existing `seat.update!(...)` add `seat.account_id_will_change!` and `account_id: nil` in the update, so the NULL is written in the same statement as the new digest whatever the in-memory copy says (spec D7: not left to change tracking). SQLite writes are `BEGIN IMMEDIATE` (activerecord's `default_transaction_mode: :immediate`), so a claim cannot commit between the reload and the write; the explicit mark is the spec's belt and braces, and `seat_write_scan_spec` allows it inside `reissue_seat!`.

**Specs (written first):** `:claimed`, `:already` for the same account, `:taken` for another account, `:taken` after the digest changed, `:holds_other` for a second seat of the same game, two games both claimable, an unheld seat can't carry an account because only a held seat is ever claimed (no model rule needed), reissue clears the account, including when the seat the reissue reloads still shows no account: `allow(seat).to receive(:reload).and_return(seat)` after `Seat.where(id:).update_all(account_id:)`, so the in-memory copy is stale, then `game.reissue_seat!(seat)` leaves `account_id` NULL (this fails without the explicit mark), reissue of an unheld seat unchanged, `held_since` and the digest untouched by a claim.
**Verify:** `bundle exec rspec spec/models/seat_claim_spec.rb spec/models/reissue_spec.rb spec/models/seat_write_scan_spec.rb` (`claim_by` keeps `update_all(...)` after `token_digest` on its line and names neither column in the arguments, as that scan requires).

## Phase 2: Opening a claimed seat by account (access)

**Implements:** D5, D6, D10, D12. **Satisfies:** AC-2.1 to AC-2.8, AC-3.1, AC-3.2, AC-8.1, AC-8.2, AC-9.3.
**Files:** change `app/controllers/concerns/game_access.rb`; create `spec/requests/claimed_seat_access_spec.rb`.
**First failing test:** a signed-in browser with no cookie, whose account holds France, `GET /games/:id` answers 200 with "You hold France" (fails: 404 stranger).

```ruby
# The seat this request's cookie names, and nothing else (spec 044 D5): the cleanup of a cookie that fails verification reads it.
def cookie_seat_of(game)
  token = cookies.signed[cookie_name(:seat, game.public_id)]
  token.present? ? game.seat_for(token) : nil
end

# The cookie's seat, else the seat this request's signed-in account holds in the game. A valid cookie always wins, so a browser
# behaves as before and the account only adds a way in. Nothing is stored or set (spec 044 D5).
def seat_of(game)
  cookie_seat_of(game) || (Current.account && game.seats.to_a.find { |seat| seat.account_id == Current.account.id })
end
```

`stranger!` changes `seat_of(game)` to `cookie_seat_of(game)` in its `valid` test (line 44). `game.seats` is the association `seat_for` already loads; with no cookie presented it is one query per game, which the spec's Reliability section allows. `resume_session` runs before any controller's own callbacks because `ApplicationController` declares it first, so `Current.account` is set before `require_seat`.
No other caller changes: `GamesController#show`, `require_seat`, `ReadingAccess`, `JoinsController`, `JoinSeatsController`, `ResumableGames` and `own_seat_target` all read `seat_of`, and `send_to_step_in` already sends a host browser that holds a non-host seat to the step-in confirmation (so AC-9.3 holds with no new code; it is proved, not built).

**Specs:** each of AC-2.1 (game page, orders, a picker, results of a revealed phase, history, board-flag POST) as the account; no `seat_` cookie set (AC-2.2); signed out and other account get the stranger page (AC-2.3); `DELETE /session/others` ends it (AC-2.4); cookie wins over another claimed seat (AC-2.5); stale cookie plus claim answers for the account, stale cookie with no claim gets the stranger page and loses the cookie (AC-2.6); join GET and join POST redirect (AC-2.7); orders save as the seat's own (AC-2.8); cookie phone still opens after sign-out and session expiry (AC-3.1, AC-3.2); home page cases (AC-8.1, AC-8.2); host cookie plus foreign claimed seat is sent to the step-in confirmation on the game page, the order screen and results, and the host's own seat claimed by account leads `own_seat_target` to the seat page (AC-9.3).
AC-1.8's second half (a host browser reaching a foreign seat by account in an over game gets the game-over answer) and AC-6.4 (a browser that never signs in sees the same pages) are specs here too.
**Verify:** `bundle exec rspec spec/requests/claimed_seat_access_spec.rb spec/requests/resume_game_spec.rb spec/requests/step_in_spec.rb`.

## Phase 3: The claim route

**Implements:** D2 (order of answers), D3's after-claim banner. **Satisfies:** AC-1.2, AC-1.4, AC-1.5, AC-1.7, AC-1.8, AC-1.9, AC-5.1 (the POST half), AC-5.2.
**Files:** create `app/controllers/seat_claims_controller.rb`, `spec/requests/seat_claims_spec.rb`; change `config/routes.rb` (one line inside the `games/:public_id` scope), `spec/support/secrecy_routes.rb` (one row).
**First failing test:** `POST /games/:id/seat/claim` from a signed-in cookie holder redirects to the seat page and the seat has the account (fails: no route).

```ruby
# POST /games/:public_id/seat/claim (spec 044 D2). The answers come in the order of D2 so a stranger gets the one stranger response.
class SeatClaimsController < ApplicationController
  def create
    game = find_game
    seat = game && cookie_seat_of(game)
    return stranger!(game) unless seat
    return if send_to_step_in(game, seat)
    unless signed_in?
      # Phase 8 (after #43): SignInReturn.store(...) of this game's own path goes here, before the redirect.
      return redirect_to(sign_in_path, status: :see_other)
    end

    case seat.claim_by(Current.account)
    when :claimed, :already then flash[:banner] = { "kind" => "info", "text" => "Your account now holds this seat." }
    when :taken then flash[:banner] = { "kind" => "warning", "text" => "That seat couldn't be claimed. Reload the page and try again." }
    end # :holds_other: the callout shows its own sentence
    redirect_to game_path(game.public_id), status: :see_other
  end
end
```

Route: `post "seat/claim", to: "seat_claims#create", as: :game_seat_claim` in the game scope. Secrecy row: `"POST /games/:public_id/seat/claim" => { shows: :none, revealed: :none, why: "..." }`.
**Specs:** claim succeeds and writes only `account_id` (digest, `held_since`, orders, submissions unchanged); the redirect page shows the banner and the claimed callout is in Phase 4's spec; each order-of-answers case of AC-1.9 (no cookie signed in or out gives the stranger page and no write; valid cookie signed out goes to `/sign-in`; host cookie with a foreign seat cookie goes to the step-in confirmation and loses the cookie; host with an active step-in claims only the host's own seat); claimed by another gives the warning banner; double tap gives success; second seat of the same account gives no banner, no write; reissue race (AC-1.6) via `allow_any_instance_of`-free ordering: reissue first then claim with the old cookie is the stranger page; claim then reissue leaves no account; over game claim works and a host with a foreign seat gets the game-over answer; CSRF (the pattern of `forgery_spec.rb`, whose `state` also gains `Seat.order(:id).pluck(:account_id)` so a refused claim is shown to write nothing); a claim of a reissued seat by its new holder succeeds (AC-4.5).
**Verify:** `bundle exec rspec spec/requests/seat_claims_spec.rb spec/requests/forgery_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/resume_secrecy_spec.rb`.

## Phase 4: The callout on the seat page, and the reissue sentence

**Implements:** D3, D7's confirmation sentence, D11, D14 (markup). **Satisfies:** AC-1.1, AC-1.3, AC-1.4, AC-4.3, AC-5.1, AC-6.1, AC-6.3, AC-10.1, AC-10.3 (callout half).
**Files:** create `app/views/seats/_callout.html.erb`, `app/helpers/seats_helper.rb`, `spec/requests/seat_callout_spec.rb`, `spec/system/claim_seat_spec.rb` (the 360-pixel layout checks: tap targets of 44 pixels and no sideways scroll for each state; written red with the partial); change `spec/requests/header_link_spec.rb` (the signed-in/signed-out comparison at lines 51-67 strips `section.callout` as well as the header link, and the two callout states are asserted on their own), and change `app/views/games/show.html.erb`, `app/views/reissues/show.html.erb`, `app/controllers/reissues_controller.rb` (`before_action :no_store, only: :show`), `app/views/styleguide/show.html.erb`, `docs/design-system.md` (catalog row "built"), `spec/requests/styleguide_spec.rb`.
**First failing test:** a signed-in cookie holder's `GET /games/:id` has `section.callout` with "Keep this seat" and a "Claim this seat" button (fails: no callout).

Helper (the one place the five states are chosen; the partial is the only writer):

```ruby
module SeatsHelper
  # The callout's state for a seat page (spec 044 D3): the claimed-by-another state wins over "holds another seat".
  def callout_state(seat)
    return :offer_signed_out unless signed_in?
    return :held_by_you if seat.account_id == Current.account.id
    return :held_by_other if seat.claimed?
    return :holds_other if seat.other_seat_of(Current.account)

    :offer_signed_in
  end
end
```

`seats/_callout.html.erb` locals: `state`, `claim_path`, `account_path`, `email` (nil unless signed in), `other_power` (for `:holds_other`), `heading_id`. It writes a `<section class="callout stack" aria-labelledby="<%= heading_id %>">` (a `heading_id` local, default `callout-heading`; each style-guide sample passes its own, because `/styleguide` requires unique ids), the heading, the sentence of the Words table, and at most one control (`button_to "Claim this seat"` with `class: "button"`; `button_to "Sign in to claim this seat"` to the same claim path with `button button--secondary`, since the route handles a signed-out holder; `link_to "Your account"`). It never writes a banner element. `games/show.html.erb` renders it after the `if @over ... else ... end` block and before `if @host`: `render "seats/callout", state: callout_state(@seat), claim_path: game_seat_claim_path(@game.public_id), ...` (the seat page never draws on a stepped-in URL, so no extra condition). The styleguide renders the same partial once per state with dummy `#` paths. `reissues/show` adds `<% if @seat.claimed? %><p>An account has claimed this seat. Reissuing it removes the claim, so that account no longer opens the seat.</p><% end %>`.
**Specs:** each of the five states by request (words, control, no email in the claimed-by-other state, no name or id anywhere in the body, offer names the signed-in email and the signed-out offer names none); placement after the board check and before the host section and not inside `.app-actions`; absent on the host page and on a stepped-in page; the banner after a claim; reissue confirmation sentence present for a claimed seat and absent for an unclaimed, `no_store`; styleguide has the five states; a `components_spec` assertion that the callout partial is the only writer of `.callout`.
**Verify:** `bundle exec rspec spec/requests/seat_callout_spec.rb spec/requests/styleguide_spec.rb spec/requests/components_spec.rb spec/requests/reissue_spec.rb spec/requests/header_link_spec.rb spec/system/claim_seat_spec.rb`.

## Phase 5: The account page's "Your seats", and Release

**Implements:** D9, D15. **Satisfies:** AC-7.1 to AC-7.5, AC-4.2 (account page half), AC-10.3 (account half).
**Files:** create `app/controllers/seat_releases_controller.rb`, `app/views/seat_releases/show.html.erb`, `spec/requests/seat_release_spec.rb`; change `app/controllers/accounts_controller.rb` (`load_page`), `app/views/accounts/show.html.erb`, `config/routes.rb` (two lines in the `account` scope), `spec/support/secrecy_routes.rb` (two rows; the release GET carries a `sweep:` lambda, as the `order_secrecy_spec` loop requires).
**First failing test:** an account with a claimed seat sees "Your seats", the game's start date, "France", an "Open" link to the game and a "Release" link on `GET /account` (fails: no section).

```ruby
class SeatReleasesController < ApplicationController
  before_action :no_store
  before_action :require_account
  before_action :find_seat

  def show; end

  def destroy
    Seat.where(id: @seat.id, account_id: Current.account.id).update_all(account_id: nil, updated_at: Time.current)
    flash[:banner] = { "kind" => "info", "text" => "Released #{helpers.power_name(@seat.power)}." }
    redirect_to account_path, status: :see_other
  end

  private

  # Through the account's own seats, so a game it holds no seat in is the same 404 as a game that does not exist (spec 044 AC-7.4).
  def find_seat = @seat = Current.account.claimed_seats.joins(:game).find_by!(games: { public_id: params[:public_id] })
end
```

Routes (inside `scope "account"`): `get "seats/:public_id/release", to: "seat_releases#show", as: :release_account_seat` and `delete "seats/:public_id", to: "seat_releases#destroy", as: :account_seat`, both with `constraints: { public_id: %r{[^/]+} }`. The controller calls `helpers.power_name` (`power_tiles_helper.rb:17`). `AccountsController#load_page` adds `@claimed = Current.account.claimed_seats.includes(:game).sort_by { |seat| [ -seat.game.created_at.to_f, -seat.game_id ] }`. The view lists each with the game's name or "Started <date>" (the pattern of `home/_game_card.html.erb`, written inline so #43's files are not touched), `power_badge`, "Open" and "Release" (both `button` classes, 44 px, each with its own `aria-label` naming the game and power, as the passkey links do). The release page uses `shared/confirm` with `confirm_method: :delete`.
**Specs:** list order and empty state; the confirmation words; release writes only `account_id` and keeps cookie, orders and submission; released seat shows the offer to its cookie holder (AC-7.5); no seat / no game / no session cases (404, 404, sign-in); the reissued seat is not listed, and its old account gets the stranger page on the game page (AC-4.2); the release DELETE refuses a post without the CSRF token; a fixed number of queries for 1 and 5 claimed seats.
**Verify:** `bundle exec rspec spec/requests/seat_release_spec.rb spec/requests/account_name_spec.rb spec/requests/seat_callout_spec.rb spec/models/seat_write_scan_spec.rb spec/requests/order_secrecy_spec.rb`.

## Phase 6: Amendments, secrecy and documents

**Implements:** D11, D13, D16. **Satisfies:** AC-9.1, AC-9.2, AC-9.4, AC-9.5, AC-9.6, AC-10.4, AC-10.5.
**Files:** change `docs/specs/042-sign-in/spec.md` (D1, D7's last sentence, D14: reworded, a changelog row), `docs/specs/022-phase-lifecycle/spec.md`, `docs/specs/026-step-in/spec.md`, `docs/specs/028-resume-game/spec.md`, `docs/specs/048-absent-players/spec.md` (one changelog row each); `spec/docs/spec_amendments_spec.rb`; `app/controllers/concerns/authentication.rb` (the header comment); `spec/support/secrecy_routes.rb` (the `why` of `GET /`, `GET /account`, `GET /games/:public_id`, the reissue GET); `spec/requests/header_link_spec.rb` (and any spec that asserts D14's "byte for byte": found by `grep -rn "byte for byte\|D14" spec` at implementation); `spec/requests/seat_secrecy_by_account_spec.rb` (new: the account-opened viewer's pages equal the cookie viewer's apart from `.callout` and the header link; the account viewer is not added to the `viewers` hash of `order_secrecy_spec`, whose About-page, count and home-listing checks assume cookie viewers); `spec/requests/resume_secrecy_spec.rb` only to keep the `why` of `GET /` containing "cookies", "never an order" and "name" after it is reworded; `CHANGELOG.md` ("Unreleased"); `README.md` ("Signing in").
**First failing test:** the amendments spec finds a 1.1.0-or-later row naming #44 in spec 042 (fails: none).
**Specs:** step-in owner's notice shows on an account-opened seat (AC-9.1); a claim does not end a step-in (AC-9.2, via `active_step_in`); the sweeps (AC-9.4, AC-9.5); `bundle exec rspec spec/models/rules_engine_boundary_spec.rb` (AC-9.6).
**Verify:** `bundle exec rspec spec/docs spec/requests/order_secrecy_spec.rb spec/requests/resume_secrecy_spec.rb spec/requests/header_link_spec.rb spec/models/rules_engine_boundary_spec.rb`.

## Phase 7: Phone-width and media specs

**Implements:** the pull request media rule; AC-10.3. **Files:** extend `spec/system/claim_seat_spec.rb` (made in Phase 4) with "Your seats" and the release page; create `spec/system/claim_seat_media_spec.rb` (`media: true`: screenshots of the offer signed out, the offer signed in, the claimed state, "Your seats"; a GIF of join, sign in, claim, then the second phone opening the seat).
**First failing test:** the account page's Release link is at least 44 pixels at 360 (fails until Phase 5's markup, which the layout spec is written against).
**Verify:** `bundle exec rspec spec/system/claim_seat_spec.rb`; `MEDIA=1 bundle exec rspec spec/system/claim_seat_media_spec.rb` after the draft PR exists, then `bin/pr-media --only spec/system/claim_seat_media_spec.rb <PR>`.

## Phase 8 (waits for #43 on `main`): the return path

**Implements:** D4 as patched in Phase 0. **Satisfies:** AC-6.2. **Files:** `app/controllers/seat_claims_controller.rb` (in the signed-out branch, store the game's own path through #43's `SignInReturn`, then redirect to `/sign-in`; I store and never read), `spec/requests/seat_claims_spec.rb`, `spec/system/claim_seat_media_spec.rb` (the clip signs in and lands on the seat). **First failing test:** a signed-out cookie holder's claim post sets the `sign_in_return` cookie for `/games/<id>` and redirects to `/sign-in`; and signing in through the code route lands on the seat page with the claim button. The exact `SignInReturn` call is read from #43's code on `main` then.

**Done.** `SeatClaimsController#sign_in_then_back` calls `store_return(game_path(game.public_id))` (the concern's `:game` target) and redirects to `/sign-in`. The seat specs that used `Game.start!`, `create_game` and host cookies now use #43's `host_account`, `make_account` and the account-signed-in host from `create_game`.

## Phase 9 (waits for #174 on `main`): the CSS

**Implements:** D14. **Satisfies:** AC-10.2. **Files:** `app/assets/stylesheets/components.css` (the fewest bytes: the `.host-section` selector gains `.callout`), `docs/specs/044-claim-seat/spec.md` unchanged. **First failing test:** a system spec in `spec/system/claim_seat_spec.rb` reads `getComputedStyle(.callout).backgroundColor` and expects the `ice-pale` value (fails before the CSS); `spec/styles/stylesheet_rules_spec.rb`'s size check is the guard that the byte limit holds. **Verify:** `bundle exec rspec spec/styles spec/system/claim_seat_spec.rb`.

## Done-when proof

| Done when | Command |
|---|---|
| A guest claims a seat; opens from any device the account signs in on | `bundle exec rspec spec/models/seat_claim_spec.rb spec/requests/claimed_seat_access_spec.rb spec/requests/seat_claims_spec.rb spec/requests/seat_callout_spec.rb spec/requests/seat_release_spec.rb` |
| Reissue and step-in as decided | `bundle exec rspec spec/models/seat_claim_spec.rb spec/requests/step_in_spec.rb spec/requests/claimed_seat_access_spec.rb` |
| Boundary and secrecy specs | `bundle exec rspec spec/models/rules_engine_boundary_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/resume_secrecy_spec.rb` |
| Whole suite, system included | `bundle exec rspec` (one run at a time) |
| Lint and audits | the CI steps of `config/ci.rb`: `bin/rubocop`, `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`, `bin/bundler-audit`, `bin/importmap audit` (or `bin/ci`) |
| Styleguide shows `.callout` | `bundle exec rspec spec/requests/styleguide_spec.rb` |
| PR media in the body | `MEDIA=1 bundle exec rspec spec/system/claim_seat_media_spec.rb`, then `bin/pr-media --only ... <PR>` |

## Self-review

- Every FR has a phase: FR-1 (P1, P3), FR-2 (P2), FR-3 (P1), FR-4 (P4, P5), FR-5 (P2), FR-6 (P8), FR-7 (P3, P5, P6).
- Types are consistent: `claim_by` returns `:claimed | :already | :taken | :holds_other` everywhere; `callout_state` returns five symbols the partial branches on; `cookie_seat_of` and `seat_of` are the only readers.
- No placeholders: Phase 6's `grep` at implementation finds the specs that assert D14 and is a search step, not a gap.
