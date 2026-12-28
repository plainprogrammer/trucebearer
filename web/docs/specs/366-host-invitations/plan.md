# Implementation Plan: Invite hosts by email or a single-use link, from an admin area

**Goal:** Admins (made by a rake task) invite hosts; an optional invite-only setting holds game creation to people with host right; the passphrase goes.
**Spec:** docs/specs/366-host-invitations/spec.md
**Created:** 2026-12-27

All paths are under `web/`.

## Global Constraints

- `web/` only; no new gem; no new stylesheet rule (compose the catalog in `docs/design-system.md`).
- Every new public method of a file `.yardopts` lists has a docstring (`spec/docs/yard_coverage_spec.rb`). No comment points at `docs/behavior/admin.md` before Wave 8 creates it: it gives the reason itself.
- `spec/models/invitation_contract_spec.rb` is red from T0 until T2; everything else is green at every commit.
- Test first. A token is stored as its SHA-256 digest only (`Token.generate`, `Token.digest`).
- Words on screen are exactly the spec's "Words". "14 days" comes from `Invitation::LIFETIME`, "30 days" from `Invitation::KEEP_FINISHED`.
- A comment or test description never cites a spec or criterion number; point at a document and heading, or give the reason.
- A task that adds a route classifies it in `spec/support/secrecy_routes.rb` (and `spec/support/native_pages.rb` for a GET) in the same commit.
- `config/deploy.yml`: the `servers` and `ssh` lines are untouched; no real address or value is committed.
- Suite: `bundle exec rspec --exclude-pattern 'spec/system/**/*_spec.rb'` ends `0 failures`; `bin/rubocop` reports no offenses. Full `bundle exec rspec` needs a slot from the coordinator.
- One commit for each task: a plain sentence ending `(#366)`, then the Co-Authored-By trailer.

## Review Focus

1. **A stranger tells an admin route from anything else** (a 429, a redirect, a different header). T4: "answers every admin route with the stranger response, buckets full or empty".
2. **A link accepted twice.** T2: "two accepts of one invitation mark one account".
3. **Turning invite-only on strips a host.** T1: "a host from before the migration keeps the right with invite-only on".
4. **A token leaks into a log or a redirect.** T3: "no log line holds the token".
5. **The email caps reset.** T4: "withdrawing and deleting do not reset the address cap".

## Wave 0: Contracts and Stubs

### Task T0: Schema, stubs and contract tests

**Implements:** FR-1, FR-2, FR-3
**Files:** Create `db/migrate/20261227200000_add_admins_and_invitations.rb`, `lib/invite_only.rb`, `app/models/invitation.rb`, `spec/lib/invite_only_spec.rb`, `spec/models/invitation_contract_spec.rb`; modify `db/schema.rb`.
**Interfaces:**
- Consumes: nothing.
- Produces: `InviteOnly.on?(env = ENV) -> Boolean` (raises `ArgumentError` on a value it does not know); `Invitation.make!(sent_by:, email: nil) -> [Invitation, String]`; `Invitation.find_by_token(value) -> Invitation | nil`; `Invitation#state -> :used | :withdrawn | :expired | :pending`; `Invitation#accept!(account) -> :accepted | :already_able | :used | :withdrawn | :expired`; columns `accounts.admin`, `accounts.host_invited_at`, `accounts.hosted_a_game`; table `invitations`.

**Test cases:**
- `reads the setting` — Given each of unset, blank, `false`, `0`, `no`, `off`, `true`, `1`, `yes`, `on` (mixed case, padded), when `on?` is asked, then the first six are false and the rest true.
- `refuses a value it does not know` — Given `ture`, when asked, then `ArgumentError` naming the variable and the value.
- `stores a digest and never the token` — Given `make!`, then no column equals the token and `token_digest` is its SHA-256.
- `accepts once` — Given a pending invitation, when two accounts accept in turn, then `:accepted` then `:used`.

**Depends on:** nothing
**Wave:** 0

```ruby
# db/migrate/20261227200000_add_admins_and_invitations.rb
class AddAdminsAndInvitations < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :admin, :boolean, null: false, default: false
    add_column :accounts, :host_invited_at, :datetime
    add_column :accounts, :hosted_a_game, :boolean, null: false, default: false

    create_table :invitations do |t|
      t.string :token_digest, null: false, index: { unique: true }
      t.string :email
      t.references :sent_by, type: :integer, null: false, foreign_key: { to_table: :accounts }
      t.references :redeemed_by, type: :integer, foreign_key: { to_table: :accounts }
      t.datetime :expires_at, null: false
      t.datetime :redeemed_at
      t.datetime :revoked_at
      t.datetime :created_at, null: false
      t.check_constraint "(redeemed_at IS NULL) = (redeemed_by_id IS NULL)", name: "invitations_whole_redemption"
      t.check_constraint "redeemed_at IS NULL OR revoked_at IS NULL", name: "invitations_one_ending"
    end

    reversible { |direction| direction.up { backfill_hosts } }
  end

  # Whoever hosts today keeps the right if a game is later moved away from them.
  def backfill_hosts
    execute "UPDATE accounts SET hosted_a_game = 1 WHERE id IN (SELECT host_account_id FROM games WHERE host_account_id IS NOT NULL)"
  end
end
```

```ruby
# lib/invite_only.rb
module InviteOnly
  VARIABLE = "TRUCEBEARER_INVITE_ONLY".freeze
  ON = %w[ true 1 yes on ].freeze
  OFF = [ "", "false", "0", "no", "off" ].freeze

  def self.on?(env = ENV) = raise(NotImplementedError)
end

# app/models/invitation.rb
class Invitation < ApplicationRecord
  LIFETIME = 14.days
  KEEP_FINISHED = 30.days

  def self.make!(sent_by:, email: nil) = raise(NotImplementedError)
  def self.find_by_token(value) = raise(NotImplementedError)
  def state = raise(NotImplementedError)
  def accept!(account) = raise(NotImplementedError)
end
```

```ruby
# spec/lib/invite_only_spec.rb
require "rails_helper"

RSpec.describe InviteOnly do
  def on(value) = InviteOnly.on?(value.nil? ? {} : { InviteOnly::VARIABLE => value })

  it "reads the setting" do
    [ nil, "", "  ", "false", "0", "no", "OFF" ].each { |value| expect(on(value)).to be(false), value.inspect }
    [ "true", " 1 ", "Yes", "ON" ].each { |value| expect(on(value)).to be(true), value.inspect }
  end

  it "refuses a value it does not know" do
    expect { on("ture") }.to raise_error(ArgumentError, /TRUCEBEARER_INVITE_ONLY.*ture/)
  end
end

# spec/models/invitation_contract_spec.rb
require "rails_helper"

RSpec.describe Invitation do
  let(:admin) { make_account(email: "admin@example.org", admin: true) }

  it "stores a digest and never the token" do
    row, token = Invitation.make!(sent_by: admin)
    expect(row.attributes.values.map(&:to_s)).not_to include(token)
    expect(row.token_digest).to eq(Token.digest(token))
  end

  it "accepts once" do
    row, = Invitation.make!(sent_by: admin)
    expect(row.accept!(make_account(email: "a@example.org"))).to eq(:accepted)
    expect(row.accept!(make_account(email: "b@example.org"))).to eq(:used)
  end
end
```

Run the two specs and confirm they FAIL. Commit: `Add the invitation schema and its contract tests (#366)`.

## Wave 1: Who has host right

### Task T1: The setting, the right, the rake tasks, the gate and the end of the passphrase

**Files:**
- Create: `config/initializers/invite_only.rb`, `lib/tasks/admins.rake`, `app/views/games/by_invitation.html.erb`, `spec/models/account_host_right_spec.rb`, `spec/lib/admins_task_spec.rb`, `spec/requests/invite_only_spec.rb`
- Modify: `lib/invite_only.rb`, `app/models/account.rb`, `app/models/game.rb` (`assign_host!`), `app/controllers/games_controller.rb`, `app/controllers/home_controller.rb`, `app/views/games/new.html.erb`, `app/views/home/index.html.erb`, `config/initializers/filter_parameter_logging.rb`, `config/deploy.yml`, `.kamal/secrets`, `.yardopts`, `README.md` (the variable table, every passphrase sentence and the deploy example; `spec/docs/self_host_note_spec.rb` ties the table to `deploy.yml`), `spec/docs/host_accounts_note_spec.rb`, `spec/support/sign_in_env.rb` (add the variable), `spec/support/game_flow.rb`, every spec that used the passphrase, `spec/config/{deploy_config,filter_parameters,production_config}_spec.rb`
- Delete: `app/models/passphrase.rb`, `spec/models/passphrase_spec.rb`, `spec/support/passphrases.rb`

**Interfaces:**
- Consumes: T0's columns, `InviteOnly.on?`.
- Produces: `config/initializers/invite_only.rb` (`require_relative "../../lib/invite_only"`, then `InviteOnly.on?`); `Account#host_right? -> Boolean`; `Account#may_create_games? -> Boolean`; `Account#make_admin! -> Boolean` (false when already); `Account#remove_admin! -> Integer | nil` (invitations withdrawn; nil when not an admin); `Account.remove_host_right(id) -> Boolean` (the hosting condition skips null host ids, or an unclaimed playtest game would make `NOT IN` match nothing); `Account#removable_host_right? -> Boolean`.

**Test cases:**
- `host right comes from any one of four grounds` — admin; invited; `hosted_a_game`; hosting a game now; and none of them.
- `a host keeps the right after games:assign moves the only game` — the previous host has `hosted_a_game`.
- `a host from before the migration keeps the right with invite-only on` — Given a host with `hosted_a_game` false, when the migration's `backfill_hosts` runs and the game is then moved by `update_columns`, then `may_create_games?` is true.
- `removes only an unused invited right` — true for invited and nothing else, with an unclaimed playtest game in the database; false (and unchanged) for an admin, a host, a has-hosted and a not-invited account.
- `admins:add marks, again says so, and refuses an unknown or missing address` — exit status and output lines; no account made.
- `admins:remove withdraws the invitations that admin sent` — rows built from raw columns; pending ones only; the count printed; a non-admin changes nothing.
- `refuses a new game without host right` — Given invite-only on, when `GET /games/new` or `POST /games` (with any params), then 403 with the refusal words and no game, seat or cookie.
- `creates for each ground of host right`, and `creates for anyone with invite-only off`.
- `warns in the log only when no account is an admin`.
- `the home page says creating is by invitation` — signed in without right: the sentence, the other empty sentence, no create button; signed out and with right: as before.
- `joining, ordering and claiming need no right` — with invite-only on.
- `no passphrase is read or shown` — the form has no field; a posted `passphrase` is ignored; no file outside `CHANGELOG.md` and `docs/` names the variable.
- `the deploy config passes the setting in the clear` — `env.clear` has it; `env.secret` is the master key and mail password.
- `adds no query to the home page with invite-only off`.
- `a typo stops the boot` — loading the initializer with `ture` raises.
- The system specs edited for the passphrase are run here, under a slot from the coordinator.

**Implements:** FR-1, FR-3, FR-5 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-4.1–AC-4.8
**Depends on:** T0
**Wave:** 1

Complexity note: `hosted_a_game` is a third column only so the right survives a reassignment, as `docs/architecture.md` words it.

## Wave 2: Invitations

### Task T2: The invitation model, its email and retention

**Files:**
- Create: `app/models/invitation_delivery.rb`, `app/mailers/invitation_mailer.rb`, `app/views/invitation_mailer/invite.{html,text}.erb`, `spec/models/invitation_spec.rb`, `spec/mailers/invitation_mailer_spec.rb`
- Modify: `app/models/invitation.rb`, `app/models/account.rb` (associations), `config/recurring.yml` (under `production:`)

**Interfaces:**
- Consumes: T0, `Account#host_right?`.
- Produces: T0's `Invitation` methods implemented; `Invitation.pending` scope; `Invitation#withdraw! -> Boolean`; `Invitation#delete_finished! -> Boolean`; `Invitation.delete_finished -> Integer`; `Invitation#finished_at -> Time | nil`; `InvitationDelivery.call(invitation, token) -> Boolean`.

**Test cases:**
- `looks a token up by its digest` — a non-string, blank, unknown or truncated value is nil.
- `a token accepts its own invitation only` — Given two pending invitations, when the first's token is looked up and accepted, then the second is still pending and the first's token never finds it.
- `states in order of precedence` — used beats withdrawn and expired; withdrawn beats expired; expiry at the boundary second is expired.
- `two accepts of one invitation mark one account` — two objects loaded before either accepts; one `:accepted`, one `:used`; one account invited.
- `reads the right afresh inside the transaction` — `accept!` reloads the account, so a right read earlier in the request is not reused.
- `does not spend on an account that already has the right` — `:already_able`, still pending, for admin, invited and host.
- `two invitations accepted by one account spend one` — with two separately loaded copies of the account.
- `refuses an expired or withdrawn one and marks nobody`.
- `withdraws only a pending one`; `deletes only a finished one`, leaving the invited mark.
- `deletes records finished more than 30 days ago` — used, withdrawn and expired past the cutoff go; younger and pending stay.
- `keeps an email by the account's own rule` — normalised; invalid refused.
- `emails the link from TRUCEBEARER_HOST` — subject, both parts, 14 days, no inviter's address.
- `answers false and logs only the failure's class` when the mail server raises.
- `is scheduled daily in production` — every `production` entry of `config/recurring.yml` builds a valid `SolidQueue::RecurringTask` (a bad one stops the supervisor), and the new command runs.

**Implements:** FR-2 | **Satisfies:** AC-3.4, AC-5.10
**Depends on:** T1
**Wave:** 2

## Wave 3: Accepting

### Task T3: The invitation page

**Files:**
- Create: `app/controllers/invitation_acceptances_controller.rb`, `app/views/invitation_acceptances/{show,sign_in,already,refused}.html.erb`, `spec/requests/invitation_acceptance_spec.rb`
- Modify: `config/routes.rb` (`get`/`post "invitation"`, named `invitation`, `format: false`), `app/controllers/concerns/sign_in_return.rb` (target `invitation`), `spec/support/secrecy_routes.rb`, `spec/support/native_pages.rb` (push)

**Interfaces:**
- Consumes: `Invitation.find_by_token`, `#state`, `#accept!`, `Account#host_right?`, `store_return`.
- Produces: `invitation_path(token:)`, `invitation_url(token:)`.

**Test cases:**
- `names the account and writes nothing on GET`.
- `accepts, marks the account and goes home with the banner`.
- `a signed-out browser is brought back after signing in` — by emailed link (a new account), by code and by passkey; an earlier stored path is replaced; a signed-out POST stores it, goes to `/sign-in` (303) and spends nothing.
- `refuses a used, expired or withdrawn link in words` — 422, the second sentence, nothing stored; a signed-out viewer of a used one also reads "If you accepted it, sign in.".
- `refuses a broken token` — unknown, missing, blank, array, hash, deleted record.
- `sends the account that used it home`.
- `says an account that can already create games so` — 200 on GET, 422 on POST, still pending.
- `sends no-referrer and no-store on every answer, the 429 included`.
- `limits one client to 20 a minute`.
- `no log line holds the token` — the request log, the return's redirect line and the database.
- `stores a return only for the exact token shape` — a longer, shorter or extra-parameter path is not a target.
- `the sign-in return lands only on the invitation page` — whatever the request carries (another host, a `return_to` parameter, a tampered cookie), the redirect after signing in is `/invitation?token=<32 characters>` or the usual landing page; the page it lands on sends `Referrer-Policy: no-referrer`.

**Implements:** FR-2 | **Satisfies:** AC-3.1–AC-3.9, AC-6.5
**Depends on:** T2
**Wave:** 3

## Wave 4: The admin area

### Task T4: The admin base and invitations

**Files:**
- Create: `app/controllers/admin/{base,home,invitations,invitation_emails,invitation_links,invitation_withdrawals}_controller.rb`, `app/views/admin/home/show.html.erb`, `app/views/admin/invitations/{index,new,delete}.html.erb`, `app/views/admin/invitation_links/show.html.erb`, `app/views/admin/invitation_withdrawals/show.html.erb`, `app/helpers/admin_helper.rb`, `spec/support/admin_flow.rb`, `spec/requests/admin_access_spec.rb`, `spec/requests/admin_invitations_spec.rb`
- Modify: `config/routes.rb`, `app/views/accounts/show.html.erb`, `config/native/path-configuration.v1.json`, `spec/support/secrecy_routes.rb`, `spec/support/native_pages.rb`

**Interfaces:**
- Consumes: T2's model and `InvitationDelivery`, `invitation_url(token:)`, `qr_card`, `shared/_confirm`, `SignInSettings.mail_on?`.
- Produces: `Admin::BaseController` (`require_admin` before anything of the app's, then `no_store`); routes and names: `admin_path`, `admin_invitations_path`, `new_admin_invitation_path`, `admin_invitation_email_path` (POST), `admin_invitation_link_path` (GET, POST), `admin_invitation_withdraw_path(id)` (GET, POST), `delete_admin_invitation_path(id)` (GET), `admin_invitation_path(id)` (DELETE); `AdminHelper#admin_date(time) -> String`.

- Rate limits, all declared after `require_admin`: on both send controllers `rate_limit to: 20, within: 1.hour, scope: :admin_invitations, by: -> { Current.account.id }, only: :create`; on the email controller also `rate_limit to: 3, within: 24.hours, name: "address", only: :create, by: -> { Token.digest(Account.normalize_email(params[:email]).to_s) }, if: -> { SignInSettings.mail_on? && Account.email_shaped?(params[:email]) }` with its own `with:`.

**Test cases:**
- `no request sets or clears the admin mark` — `admin=1` and `account[admin]=1` posted to `PATCH /account` and to every admin and invitation write changes no account; a source scan finds the column written only by `Account#make_admin!` and `#remove_admin!`, and those called only by `lib/tasks/admins.rake`.
- `answers every admin route with the stranger response, buckets full or empty` — signed out, signed in, host, seat holder, forged cookie; every method with a valid form token; existing, missing and non-numeric ids (`1abc` included); equal to an unknown game's answer; nothing written or sent. Driven from the route set, so a new admin route is covered.
- `a forged form is refused alike for an admin and anyone` — with forgery protection on.
- `an admin gets nothing on another's game` — host and seat routes answer as for a stranger.
- `links the account page to Admin for an admin only`.
- `emails an invitation` — one row, one mail, 303 with the address in the banner.
- `refuses a value that is no address` (string, array, hash) 422, nothing stored.
- `with mail off there is no field, and a post is refused` 422, nothing stored or logged.
- `withdraws the invitation when the mail fails` 422 with the words; the row committed before the send.
- `shows a made link once, with its QR code` — `no-store`, no-cache; a second GET goes to the list with the banner.
- `lists every state with who and when`, newest first; empty words; old finished rows gone.
- `withdraws a pending one and says when it is not`; `deletes a finished one and refuses a pending one` with the banners; another admin's too; unknown id is the stranger.
- `withdrawing and deleting do not reset the address cap` — the fourth post for one address (any case or padding) is 429 with its words; invalid addresses and mail-off posts are not counted by that bucket.
- `limits one admin to 20 sends an hour, email and link together` — the app's "too many tries" page.

**Implements:** FR-4, FR-2 | **Satisfies:** AC-1.5, AC-2.1–AC-2.7, AC-5.1–AC-5.3, AC-5.7, AC-5.8, AC-6.1, AC-6.2, AC-6.4
**Depends on:** T3
**Wave:** 4

## Wave 5: Hosts and games

### Task T5: The hosts and games pages

**Files:**
- Create: `app/controllers/admin/{hosts,games}_controller.rb`, `app/views/admin/hosts/{index,remove}.html.erb`, `app/views/admin/games/index.html.erb`, `spec/requests/admin_hosts_spec.rb`, `spec/requests/admin_games_spec.rb`
- Modify: `app/models/phase.rb` (`latest_by_game`), `app/controllers/concerns/resumable_games.rb` (use it), `app/helpers/admin_helper.rb`, `config/routes.rb`, `config/native/path-configuration.v1.json`, `spec/support/secrecy_routes.rb`, `spec/support/native_pages.rb`

**Interfaces:**
- Consumes: `Admin::BaseController`, `admin_date`, `Account#removable_host_right?`, `Account.remove_host_right`, `seat_game_title(game)`.
- Produces: `Phase.latest_by_game(ids) -> Hash{Integer => Phase}`; `admin_hosts_path`, `remove_admin_host_path(id)`, `admin_host_path(id)` (DELETE), `admin_games_path`; `AdminHelper#admin_game_state(game, phase) -> "Open" | "Over"`.

**Test cases:**
- `lists only accounts with host right` — email order; "Admin", "Invited <date>", "Has hosted"; a player with a claimed seat is absent; each host's games with title, phase and state.
- `offers Remove host right only where it can work`.
- `removes it, and on an invite-only instance the account cannot create`.
- `says why when the account has hosted since` — 303 with the words, nothing written; unknown id is the stranger.
- `lists every game newest first` — open, over by victory and by draw, unclaimed ("No host yet"), named and unnamed.
- `asks the same number of queries for one game or many` — both pages and the invitations list.
- `shows no display name, join code, public id, seat or order` — on every admin page, with names set.

**Implements:** FR-4 | **Satisfies:** AC-5.4–AC-5.6, AC-5.9
**Depends on:** T4
**Wave:** 5

## Wave 6: Proofs

### Task T6: Sweeps, layout and media

**Files:**
- Create: `spec/system/admin_screens_spec.rb`, `spec/system/admin_media_spec.rb`
- Modify: `spec/requests/order_secrecy_spec.rb`, `spec/support/secrecy_routes.rb` (Context ids)

**Interfaces:**
- Consumes: every route above.
- Produces: nothing.

**Test cases:**
- `admin pages do not change with any seat's orders` — an admin viewer (no seat, hosts nothing) in the invariance sweep, with a real invitation and account id.
- `a game's name reaches the admin's hosts and games pages and nowhere new` — the exact set gains those two pairs.
- `each new page fits a phone` — 360 and 320 pixels: controls 44 pixels, and a 254-character address wraps inside its row (measure the row, because `.list` hides overflow). If no catalog part wraps it, add one rule with its `docs/design-system.md` entry; this is the one exception to the no-new-rule constraint.
- `an invitation from link to host` — system: admin makes a link, a second browser signs in and accepts, creates a game.
- media (`media: true`): admin home, hosts, games, invitations list; both ways of inviting; accepting, signed out and in; the refusal page; a clip of make link → accept.

**Implements:** FR-4 | **Satisfies:** AC-6.3
**Depends on:** T5
**Wave:** 6

## Wave 7: Documents

### Task T7: Operator documents and CHANGELOG

**Files:**
- Modify: `README.md` (a new "Admins and invitations" section and the upgrade note), `CHANGELOG.md` ("Unreleased"), `spec/docs/host_accounts_note_spec.rb` (what the new section must say)

**Interfaces:**
- Consumes: the behavior above.
- Produces: nothing.

**Test cases:**
- `the README says how to make an admin and turn invite-only on, and what with no admin`.
- `the README and CHANGELOG say plainly to set TRUCEBEARER_INVITE_ONLY with or before the upgrade, or any signed-in account can create a game`, and that a private copy of the deploy files should drop the old secret. The README says "the old passphrase secret" and never names the variable, which T1's scan allows in `CHANGELOG.md` alone.

**Implements:** FR-5 | **Satisfies:** AC-4.7
**Depends on:** T6
**Wave:** 7

## Wave 8: Retire the spec and verify

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 8

- Merge `origin/main`. With Issue #364 in it: an admin list reads "Retired" for a game with `retired_at` (test `a retired game reads Retired and still counts as hosted`), and the home page's two empty sentences and refusal line sit beside its changes.
- Fold the lasting rules into `docs/behavior/admin.md` (new), `access.md`, `games-and-joining.md`, `secrecy.md`, `native-shells.md`, `docs/README.md`; add `admin` to the document list in `spec/docs/doc_pointers_spec.rb`; narrow T1's variable scan to exempt `CHANGELOG.md` only; delete `docs/specs/366-host-invitations/`; `bundle exec rspec spec/docs` passes.
- Run the suite command; ask for a slot and run `bundle exec rspec`; check every criterion against evidence.
- Final read-only review of the whole branch diff, then fixes.
