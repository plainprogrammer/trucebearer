# Plan 043: Hosts sign in, and the host link is retired

**Spec:** `spec.md` 1.0.0 (approved at Gate A). **Branch:** `web/43-host-accounts`. **Status:** 0.3, after both Opus plan reviews (round 1: 8 blocking, 11 non-blocking; round 2: 2 small blocking, 8 non-blocking; all taken, the last two blocking fixes not re-reviewed), for Gate B.

## Goal

A game's host is a signed-in account. Creating a game needs one (with the passphrase optional), every host route checks the account, the host link and host cookie only ever prove a one-time claim of a playtest game, "Your games" lists what the account hosts, and the maintainer can reassign with a task. Guest play, seats and secrecy do not change.

## Facts checked before planning (reading only, nothing written)

- `GameAccess#host?` is read by `require_host`, `ReadingAccess#require_reader`, `GamesController#show`, `SeatLinksController`, `active_step_in`, `send_to_step_in` and `ResumableGames`. The controllers listed in spec D9 all go through `require_host` or `host?`, so swapping the body of `host?` moves them all. No channel reads a host cookie (`SeatStatusChannel`, `ResultsChannel` go by signed stream names).
- `Authentication#resume_session` is a `before_action` of `ApplicationController`, so `Current.account` is set before any controller's own `before_action`. `start_session_for` calls `forget_sign_in_state` (deletes the pending-link and passkey-nonce cookies only) and `end_session` calls it too. `Authentication#require_account` redirects to `/sign-in` with 303.
- The three sign-in landings are `SignInLinksController#create` (`redirect_to(made ? new_account_passkey_path : root_path, status: :see_other)`), `SignInCodesController#create` (same line) and `PasskeySignInsController#create` (`render json: { redirect: root_path }`, which `passkey_controller.js` follows with `Turbo.visit`).
- `Game.start!` has 126 call sites in specs (`spec/models` mostly, `spec/system`, `spec/requests`, `spec/channels`, `spec/views`) and 72 uses of `host_token` (system specs become host with `visit ".../host-link?token=#{started.host_token}"`; request specs through `create_game` in `spec/support/game_flow.rb`, whose `Created` holds the host token and whose session holds the host cookie). Every one has to be moved to a signed-in account. A uniform edit does it: `Game.start!(` becomes `Game.start!(host: host_account, ` and the host-link visit becomes `sign_in_browser(started.game.host_account)`.
- `SecrecyRoutes::Context` carries `host_token`; the route `GET /games/:public_id/host-link` is `fresh: true` with a swept path that uses it.
- `20261129120000_add_name_to_games.rb` is the precedent for a games migration (SQLite rebuilds the table). `db/schema.rb` has `games.host_token_digest` `null: false` with a unique index; SQLite allows many nulls under a unique index.
- Stylesheet bytes: 34,795 of 34,816. `a.game-card` in `components.css` has the box `.empty-state` needs, so the plan shares that selector (Phase 7b).
- Passphrase code: `Passphrase.configured?`, `Passphrase.correct?`, `games/turned_off.html.erb`, `GamesController#require_passphrase_set`.

## Spikes (first thing in the phase that needs them, kept out of the repo)

1. **Signing a browser in for system specs (Phase 3).** `sign_in_browser(account)` visits `/` (so the cookie jar has the app's domain), then `page.driver.browser.manage.add_cookie(name: "account_session", value: <the value Accounts#signed_cookie_value gives>, path: "/")`. The spike proves headless Chrome sends it and `resume_session` accepts it (the value may need URL-escaping). If it does not work, the fallback is a test-only route-free helper that drives `/sign-in/link` with a link made by `SignInLink.issue!` (slower, no new code in `app/`).
2. **The host-cookie fixture for legacy games (Phase 4).** A legacy game is `Game.start!(host: account, ...)` followed by one `update_columns(host_account_id: nil, host_token_digest: Token.digest(token))`, which satisfies the one-of check. The `host_<id>` cookie is written with `signed_cookie_value("host_#{id}", token)` through the existing `Accounts` helper.

## Phase 1: Data and the model's claim

**Implements:** FR-1, FR-2, D3 (atomic write), D8 (write). **Satisfies:** AC-1.6, AC-4.4 (the single write), the model half of AC-7.1 and AC-7.3.
**Files:** `db/migrate/20261201160000_add_host_account_to_games.rb` (new), `db/schema.rb`, `app/models/game.rb`, `app/models/account.rb`, `spec/support/host_account.rb` (new, `legacy_game` only in this phase), `spec/rails_helper.rb` (its `require_relative` and the include), `spec/models/game_host_spec.rb` (new), `spec/models/game_claim_race_spec.rb` (new).

Additive, so the suite stays green: `Game.start!` still makes a token in this phase. The new specs use `legacy_game` from the start, so Phase 3's change of `Game.start!` does not break them: here `legacy_game` is `Game.start!(power: power)` and returns its `Started` (which has `.game`, `.host_token`, `.seat_token`); Phase 3 replaces its body and keeps those three readers.

**First failing spec:** `spec/models/game_host_spec.rb`.

```ruby
RSpec.describe Game, "hosting" do
  let(:ann) { Account.create!(email: "ann@example.org") }
  let(:bob) { Account.create!(email: "bob@example.org") }

  it "has exactly one of a host account and a token digest" do
    game = legacy_game.game
    expect { game.update_columns(host_token_digest: nil) }.to raise_error(ActiveRecord::StatementInvalid, /games_have_one_host_or_one_link/)
    expect { game.update_columns(host_account_id: ann.id) }.to raise_error(ActiveRecord::StatementInvalid, /games_have_one_host_or_one_link/)
  end

  it "refuses to delete an account that hosts a game" do
    game = legacy_game.game
    game.update_columns(host_account_id: ann.id, host_token_digest: nil)
    expect { ann.destroy }.to raise_error(ActiveRecord::InvalidForeignKey)
  end

  describe "#claimable? and the claim" do
    let(:started) { legacy_game }
    it "claims once, erases the digest and says who won" do
      expect(started.game).to be_claimable
      expect(Game.claim!(started.game, ann, started.host_token)).to be(true)
      game = started.game.reload
      expect(game.host_account_id).to eq(ann.id)
      expect(game.host_token_digest).to be_nil
      expect(game).not_to be_claimable
      expect(Game.claim!(game, bob, started.host_token)).to be(false)
      expect(game.reload.host_account_id).to eq(ann.id)
    end
    it "does not claim with a wrong token" do
      expect(Game.claim!(started.game, ann, Token.generate)).to be(false)
      expect(started.game.reload).to be_claimable
    end
  end

  it "assigns a game to an account, whether it has a host or not" do
    started = legacy_game
    Game.assign_host!(started.game, ann)
    expect(started.game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
    Game.assign_host!(started.game, bob)
    expect(started.game.reload.host_account_id).to eq(bob.id)
  end
end
```

`spec/models/game_claim_race_spec.rb` follows `sign_in_link_race_spec.rb`: two threads claim one game with two accounts, exactly one `true` (the file copies that spec's thread and connection handling).

```ruby
class AddHostAccountToGames < ActiveRecord::Migration[8.1]
  def change
    add_reference :games, :host_account, type: :integer, foreign_key: { to_table: :accounts }, null: true, index: true
    change_column_null :games, :host_token_digest, true
    add_check_constraint :games, "(host_account_id IS NULL) != (host_token_digest IS NULL)", name: "games_have_one_host_or_one_link"
  end
end
```

(Irreversible once a game has no digest: `change_column_null` back to false would fail; the migration says so in a comment, and `down` is not defined.)

```ruby
# game.rb
belongs_to :host_account, class_name: "Account", optional: true, inverse_of: :hosted_games
def claimable? = host_account_id.nil? && host_token_digest.present?

# The one atomic write of D3: only if no account has claimed it and the digest is still the one the token matched.
def self.claim!(game, account, token)
  return false unless game.claimable? && game.host_token?(token)

  where(id: game.id, host_account_id: nil, host_token_digest: game.host_token_digest)
    .update_all(host_account_id: account.id, host_token_digest: nil) == 1
end

def self.assign_host!(game, account) = game.update_columns(host_account_id: account.id, host_token_digest: nil)
```

`Account` gets `has_many :hosted_games, class_name: "Game", foreign_key: :host_account_id, inverse_of: :host_account`. A model example also checks AC-1.6's last clause: a game written the pre-043 way (a digest and no account) is valid and `claimable?`.

**Verify:** `bundle exec rspec spec/models/game_host_spec.rb spec/models/game_claim_race_spec.rb spec/models`.

## Phase 2: The return piece (`SignInReturn`)

**Implements:** D12. **Satisfies:** AC-4.9 (landings), 4.11, 4.12 (sign-out), 4.13, and the landing amendment of spec 042 (AC-1.2, 1.10, 4.8 stay true when no return is pending).
**Files:** `app/controllers/concerns/sign_in_return.rb` (new), `app/controllers/concerns/authentication.rb`, `app/controllers/application_controller.rb`, `app/controllers/sign_in_links_controller.rb`, `app/controllers/sign_in_codes_controller.rb`, `app/controllers/passkey_sign_ins_controller.rb`, `spec/lib/sign_in_return_spec.rb` (new, a unit spec of the pattern list), `spec/requests/sign_in_return_spec.rb` (new).

Nothing stores a return yet, so every existing sign-in spec must stay green unchanged: that is the regression proof of this phase.

**First failing spec:** `spec/requests/sign_in_return_spec.rb`, the passkey and link landings with a cookie crafted by `encrypted_cookie_value`.

```ruby
RSpec.describe "Returning after sign-in", type: :request do
  let(:claim_path) { "/games/abcdefghijkl/host-link?token=#{'a' * 32}" }

  def sign_in_by_link(session, account)
    _row, token, _code = SignInLink.issue!(account.email)
    session.get "/sign-in/link", params: { token: token }
    session.post "/sign-in/link", params: { token: token }
  end

  it "goes to a stored claim path once after a successful link sign-in, and deletes the cookie" do
    account = make_account
    phone = open_session
    phone.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", claim_path)
    sign_in_by_link(phone, account)
    expect(redirect_path(phone)).to eq("/games/abcdefghijkl/host-link")
    expect(phone.response.location).to end_with(claim_path)
    expect(cookie_line(phone.response, "sign_in_return")).to match(/expires=Thu, 01 Jan 1970/i)
  end

  it "ignores a path that is not a target, whole" do
    [ "//evil.example/", "https://evil.example/", "/games/abcdefghijkl/host", "/games/abcdefghijkl/host-link?x=1",
      "/games/abcdefghijkl/host-link?token=#{'a' * 65}", "/games/abcdefghijkl/host-link\n", "/games/abcdefghijklm" ].each do |path|
      phone = open_session
      phone.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", path)
      sign_in_by_link(phone, Account.new(email: "new#{rand(10**6)}@example.org")) # no account yet, so the link makes one
      expect(redirect_path(phone)).to eq("/account/passkeys/new") # a new account: spec 042's landing
    end
  end

  it "leaves the cookie after a failed sign-in" # a wrong code and an invalid link
  it "goes to the path and not to add-a-passkey for a new account" # AC-4.10
  it "returns the path in the passkey sign-in's JSON redirect" # fake client, as passkey_sign_in_spec
  it "is deleted by signing out"
end
```

```ruby
# app/controllers/concerns/sign_in_return.rb
# The one narrow way back from sign-in (spec 043 D12). The cookie holds a path built by server code and matching a target, whole.
module SignInReturn
  extend ActiveSupport::Concern

  RETURN_COOKIE = :sign_in_return
  TARGETS = {
    claim: %r{\A/games/[A-Za-z0-9]{12}/host-link(?:\?token=[A-Za-z0-9_-]{1,64})?\z},
    game: %r{\A/games/[A-Za-z0-9]{12}\z}
  }.freeze

  private

  def store_return(path)
    return unless SignInReturn.return_path?(path)

    cookies.encrypted[RETURN_COOKIE] = { value: path, expires: 30.minutes.from_now, httponly: true, same_site: :lax,
                                  secure: !!(Rails.configuration.force_ssl || Rails.env.production?) }
  end

  # Reads and deletes the cookie, whatever it held; the path only if it still matches a target.
  def take_return
    path = cookies.encrypted[RETURN_COOKIE]
    cookies.delete(RETURN_COOKIE)
    path if SignInReturn.return_path?(path)
  end

  def self.return_path?(path) = path.is_a?(String) && TARGETS.each_value.any? { |pattern| pattern.match?(path) }
end
```

`\z` (not `$`) refuses a trailing newline. `SignInReturn.return_path?` is a module method, so `spec/lib/sign_in_return_spec.rb` tests the pattern list with no controller (AC-4.13's third target is `stub_const("SignInReturn::TARGETS", SignInReturn::TARGETS.merge(other: %r{\A/other\z}))`, and `store_return` refuses a path no target matches). The landings:

```ruby
# authentication.rb
def landing_path(account_made) = take_return || (account_made ? new_account_passkey_path : root_path)
# end_session adds: cookies.delete(SignInReturn::RETURN_COOKIE)
```

`SignInLinksController#create` and `SignInCodesController#create` call `redirect_to(landing_path(made), status: :see_other)` after `start_session_for`, outside the transaction and only on success. `PasskeySignInsController#create` renders `{ redirect: take_return || root_path }`. `ApplicationController` includes `SignInReturn` after `Authentication`.

**Verify:** `bundle exec rspec spec/requests/sign_in_return_spec.rb spec/lib/sign_in_return_spec.rb spec/requests/sign_in_link_spec.rb spec/requests/sign_in_code_spec.rb spec/requests/passkey_sign_in_spec.rb spec/requests/sessions_spec.rb`.

## Phase 3: The switch (hosting is the account; creating needs one)

**Implements:** D1, D2, D9, D10, D11, FR-2, FR-3 (access), FR-4 (views). **Satisfies:** AC-1.1 to 1.5, 2.1 to 2.4, 3.1 to 3.8, 8.1, 8.4.
**Files:** `app/controllers/concerns/game_access.rb`, `app/controllers/games_controller.rb`, `app/controllers/host_links_controller.rb` (the temporary body below), `app/controllers/hosts_controller.rb`, `app/models/game.rb` (`start!`, `Started`), `app/controllers/concerns/authentication.rb` (a stale header comment), `app/views/games/new.html.erb`, `app/views/games/turned_off.html.erb` (deleted), `app/views/hosts/show.html.erb`, `spec/rails_helper.rb`, `spec/support/` (below), and the spec conversion listed below.

This is the one phase that cannot keep every old spec green between its commits. The commits are ordered so the helpers land first, then the conversion group by group, and the phase ends with the whole suite (system specs included) green.

**Spec support (first commit of the phase).** Four modules, all required in `rails_helper.rb` (the glob there is commented out, so each new file gets its `require_relative`), and each included for every example type unless noted:

- `spec/support/account_factory.rb`: `AccountFactory` with `make_account(email: "ann@example.org", **attributes)` (the default stays, because existing specs read it back), `unique_email` (`"host-#{SecureRandom.hex(4)}@example.org"`), `signed_cookie_value` and `encrypted_cookie_value`, moved from `Accounts` (which stays for request specs: `sign_in_session`, `redirect_path`). Included for every type, so model, system and request specs share them.
- `spec/support/host_account.rb`: `HostAccount` with `host_account` (one account per example, `host@example.org`) and `legacy_game(power: "england")`, which makes a game the way the playtest did: `started = Game.start!(host: make_account(email: unique_email), power: power)`, `token = Token.generate`, `started.game.update_columns(host_account_id: nil, host_token_digest: Token.digest(token))`, and it returns `Legacy.new(game, host_token, seat_token)` (a `Struct`, so `.game`, `.host_token` and `.seat_token` read as `Game.start!`'s result did). Phase 1 shipped it as plain `Game.start!`; this phase replaces its body.
- `spec/support/sign_in_browser.rb` (system specs): `sign_in_browser(account)` and `sign_in_as_host(started)`, which signs the browser in as `started.game.host_account` and then visits `/games/<id>/host-link`, so the page the old host-link visit ended on (the host page, or the seat page when the browser holds the host's own seat) is still where each spec lands. This replaces `visit ".../host-link?token=#{started.host_token}"` one for one.
- `GameFlow` (request specs): `create_game` makes a fresh account per call (`make_account(email: unique_email)`), calls `host!`/`https!` on the new session before `sign_in_session`, so the `account_session` cookie is set for that host, posts `/games` and returns `Created.new(game, account, session)` with no token. `seat_only_session` now deletes the `account_session` cookie (the creator's session is signed in, so the seat cookie alone must be what is left). `legacy_cookie_session(legacy)` is `open_session.tap { |phone| phone.cookies["host_#{legacy.game.public_id}"] = signed_cookie_value("host_#{legacy.game.public_id}", legacy.host_token) }`. `step_in_cookie_only_session(created)` records a step-in through the host's session, then copies only the raw `step_in_<id>` cookie into a fresh `open_session`.

**The temporary `HostLinksController`** (replaced in Phase 4) already has D4 check 1, so every converted spec keeps its landing:

```ruby
def show
  game = find_game
  return redirect_to(own_seat_target(game), status: :see_other) if game && host?(game)

  stranger!(game)
end
```

The sweep entry of `GET /games/:public_id/host-link` in `secrecy_routes.rb` changes now to `sweep: ->(c) { "/games/#{c.id}/host-link" }` with `fresh` removed, and `Context` swaps `host_token` for `host_account`.

**The conversion, one commit per group:**

1. `Game.start!(` becomes `Game.start!(host: host_account, ` across `spec/**` (126 sites, `rubocop -a` for spacing). A spec that tells hosts apart (it needs two games with different hosts) gets a second account by hand: `resume_secrecy_spec.rb:49` (`b_and_c`), `reveal_results_spec.rb:146` (`other`), and the stranger cases of `game_name_spec.rb`.
2. System specs that used the host link: each `visit "/games/#{id}/host-link?token=#{started.host_token}"` becomes `sign_in_as_host(started)`, in `board_flag_media`, `absent_players`, `catch_up`, `board_flag_screens`, `history_media`, `history_screens` (`host_signs_in`), `phase_screens`, `reopen_media`, `history_live`, `reopen_live`, `resume_game`, `screens_layout`, `reveal_results`, `live_status`, `step_in_screens`, `position_editor_screens` and `reopen_screens`.
3. System specs that create a game through the form and read `#host-link` or the turned-off page: `resume_game_spec.rb:39-42` (and its lines 157-160, where the two games then need two hosts, so one gets a second account), `about_screens_spec.rb:64-69`, `screens_layout_spec.rb:54-58` (the turned-off example is deleted; AC-2.3 replaces it) and `:94-103`, `create_and_join_spec.rb:22-28,79`, `game_name_spec.rb:40,81,122`, `pr_media_example_spec.rb:19-27`. Each signs in first with `sign_in_browser(host_account)`, creates through the form, and drops the host-link steps.
4. Request, config and model specs: `footer_spec.rb:45,59-67` and `brand_head_spec.rb:41-47,73` (the turned-off 403 examples go; their `Context.new(host_token:)` becomes `host_account:`), `glyph_pages_spec.rb:16` (`Context`), `history_spec.rb:83` (it expects a `host_` cookie: it expects none), `game_name_spec.rb:222`, `host_spec.rb` (the host-link display and host-cookie examples go; the rest sign in through `create_game`), `host_own_seat_spec`, `order_secrecy_spec`, `resume_game_spec`, `resume_secrecy_spec`, `over_game_spec`, `rate_limits_spec`, `step_in_spec`, `step_in_reissue_spec`, `player_spec`, `board_flag_spec`, `reveal_spec`, `reopening_spec`, `position_editor_spec` (every use of `created.host_token`, a `host_` cookie or `seat_only_session`; a second phone becomes `sign_in_session(created.account, session: phone)`), `spec/models/game_spec.rb:17-18,170-172` (the `host_token` examples move to Phase 1's `game_host_spec`), and `spec/config/production_config_spec.rb:51-62`. That spec drives `Rack::MockRequest`, where `sign_in_session` does not exist, and it counted the cookies of a signed-out post, one of them the Rails session cookie that only `flash[:host_token]` used to write. It builds the header by hand, `"HTTP_COOKIE" => "account_session=#{Rack::Utils.escape(signed_cookie_value('account_session', Session.start(account).last))}"`, asserts that the `seat_` cookie is `Secure`, and moves the "session cookie is `Secure`" check to a response that writes the session (the reissue's QR flash, `POST host/seats/england/reissue`). The four request specs `reveal_post_spec.rb:199`, `results_stream_spec.rb:65`, `order_screen_spec.rb:78` and `orders_spec.rb:268` read `created.host_token` and are converted like the others.

**First failing specs:** `spec/requests/host_accounts_spec.rb` (the host-route table is data, and the baseline for "an unknown game" is a cookie-less session asking for `GameFlow::MISSING_ID`), `spec/requests/games_spec.rb` (rewritten for AC-1.x and 2.x) and `spec/models/host_access_scan_spec.rb` (AC-3.8).

```ruby
RSpec.describe "Hosting is the account", type: :request do
  HOST_ONLY = [
    [ :get, "/games/%{id}/host" ], [ :get, "/games/%{id}/host/close" ], [ :post, "/games/%{id}/host/close" ],
    [ :get, "/games/%{id}/host/seats/england/reissue" ], [ :post, "/games/%{id}/host/seats/england/reissue" ],
    [ :get, "/games/%{id}/host/seats/england/qr" ],
    [ :get, "/games/%{id}/host/seats/france/phases/1/step-in" ], [ :post, "/games/%{id}/host/seats/france/phases/1/step-in" ],
    [ :delete, "/games/%{id}/host/seats/france/step-in" ],
    [ :get, "/games/%{id}/host/seats/france/phases/1/orders" ], [ :put, "/games/%{id}/host/seats/france/phases/1/orders" ],
    [ :get, "/games/%{id}/host/seats/france/phases/1/orders/par" ],
    [ :post, "/games/%{id}/host/phases/1/board-flags/1/dismiss" ], [ :get, "/games/%{id}/host/phases/1/results" ],
    [ :get, "/games/%{id}/host/phases/1/reveal" ], [ :post, "/games/%{id}/host/phases/1/reveal" ],
    [ :get, "/games/%{id}/host/phases/1/reopen" ], [ :post, "/games/%{id}/host/phases/1/reopen" ],
    [ :get, "/games/%{id}/host/phases/1/draw" ], [ :post, "/games/%{id}/host/phases/1/draw" ],
    [ :get, "/games/%{id}/host/phases/1/position" ], [ :get, "/games/%{id}/host/phases/1/position/units/new" ],
    [ :post, "/games/%{id}/host/phases/1/position/units" ], [ :get, "/games/%{id}/host/phases/1/position/units/lon" ],
    [ :patch, "/games/%{id}/host/phases/1/position/units/lon" ], [ :delete, "/games/%{id}/host/phases/1/position/units/lon" ],
    [ :get, "/games/%{id}/host/phases/1/position/owners" ], [ :put, "/games/%{id}/host/phases/1/position/owners" ],
    [ :get, "/games/%{id}/host/phases/1/position/date" ], [ :put, "/games/%{id}/host/phases/1/position/date" ]
  ].freeze

  # The answer for a game that does not exist, from a browser with no cookie: what every stranger must get (spec 021 AC-5.5).
  def unknown_answers
    HOST_ONLY.to_h do |verb, template|
      session = open_session
      session.public_send(verb, format(template, id: GameFlow::MISSING_ID))
      [ [ verb, template ], comparable(session.response, GameFlow::MISSING_ID) ]
    end
  end

  def state(game) = [ Game.count, Seat.count, SavedOrder.count, Submission.count, StepIn.count, Reissue.count, game.reload.current_phase.revealed_at, game.host_account_id, game.host_token_digest ]

  it "answers every host-only route with the stranger 404 to five kinds of browser, and writes nothing" do
    created = create_game
    id = created.game.public_id
    legacy = legacy_game(power: "england")
    strangers = {
      [ "signed out", id ] => open_session,
      [ "another account", id ] => sign_in_session(make_account(email: "bob@example.org")).first,
      [ "the host's own seat cookie only", id ] => seat_only_session(created),
      [ "a valid legacy host cookie only", legacy.game.public_id ] => legacy_cookie_session(legacy),
      [ "a step-in cookie only", id ] => step_in_cookie_only_session(created)
    }
    baseline = unknown_answers
    strangers.each do |(label, game_id), session|
      game = Game.find_by!(public_id: game_id)
      before = state(game)
      HOST_ONLY.each do |verb, template|
        session.public_send(verb, format(template, id: game_id))
        expect(comparable(session.response, game_id)).to eq(baseline.fetch([ verb, template ])), "#{label}: #{verb} #{template}"
      end
      expect(state(game)).to eq(before), "#{label} changed something"
    end
  end

  it "gives the host account its pages" do
    created = create_game
    id = created.game.public_id
    %w[host host/close host/phases/1/reveal host/phases/1/position host/seats/england/reissue].each do |path|
      created.session.get "/games/#{id}/#{path}"
      expect(created.session.response).to have_http_status(:ok), path
    end
  end
  # Further examples: sign-out and an ended session make every route the stranger 404 and signing in again restores them (AC-3.3);
  # a second account hosts its own game and is a stranger on the first (AC-3.4); the step-in cookie across a session end (AC-3.5);
  # the host phone with a foreign seat cookie is sent to the step-in confirmation (AC-3.6); a signed-out POST of each verb with and
  # without a CSRF token (AC-3.7, with forgery_spec's state helper); the "host or seat" routes give a non-host what a seat or stranger got
  # before and give the host's own seat browser the Host controls section (AC-3.1, AC-3.2's second clause).
end
```

```ruby
# spec/models/host_access_scan_spec.rb (AC-3.8). A "read" is a mention of the identifier in app/ outside the allowed files.
RSpec.describe "Who reads the host columns and cookie" do
  def mentions(pattern) = Rails.root.glob("app/**/*.{rb,erb}").select { |path| path.read.match?(pattern) }.map { |path| path.relative_path_from(Rails.root).to_s }.sort

  it("reads host_account_id for access in game_access.rb only (and the model files)") { expect(mentions(/host_account_id/)).to eq(%w[app/controllers/concerns/game_access.rb app/models/account.rb app/models/game.rb]) }
  it("reads host_token_digest in game.rb only") { expect(mentions(/host_token_digest/)).to eq(%w[app/models/game.rb]) }
  it("reads the host_ cookie in game_access.rb only") { expect(mentions(/cookie_name\(:host/)).to eq(%w[app/controllers/concerns/game_access.rb]) }
end
```

(`resumable_games.rb` reads cookie *names* to find ids, through its `NAME` pattern, and never a host cookie's value: the value is read only by `cookie_proof`. `host_links_controller.rb` reaches the cookie only through `cookie_proof` and `cookie_name(:host, ...)` for its delete, which Phase 4 moves into `GameAccess#forget_host_cookie`, so the scan's list is exact. The rake task is outside `app/`; its mention of the digest goes through `Game.assign_host!`.)

The code of this phase (`game_access.rb`, `games_controller.rb`, `Game.start!`, `new.html.erb`, `hosts/show.html.erb`) is as in the earlier draft of this plan:

```ruby
# game_access.rb
def host?(game) = Current.account.present? && game.host_account_id == Current.account.id

def stranger!(game = nil)
  ...
  valid = game && (kind == :host ? cookie_proof(game) : seat_of(game)) # a host_ cookie stays only while it is still a claim proof (D5)
  ...
end

# The token a valid host_<id> cookie holds, or nil (D5): the one reader of that cookie besides the home list.
def cookie_proof(game)
  token = cookies.signed[cookie_name(:host, game.public_id)]
  token if token.present? && game.claimable? && game.host_token?(token)
end

def forget_host_cookie(game) = cookies.delete(cookie_name(:host, game.public_id))
```

```ruby
# games_controller.rb
before_action :require_account, only: %i[new create] # after the rate limit, so a 429 comes first (spec 042 D6)

def create
  return form_error("That passphrase isn't right.") if Passphrase.configured? && !Passphrase.correct?(params[:passphrase])
  ...
  started = Game.start!(power: power.id.to_s, name: name, host: Current.account)
  remember(:seat, started.game, started.seat_token)
  redirect_to game_host_path(started.game.public_id)
end
```

```ruby
# game.rb
Started = Data.define(:game, :seat_token)

def self.start!(power:, host:, name: nil)
  ...
  game = create!(public_id: SecureRandom.alphanumeric(12), host_account: host, join_code: JoinCode.generate, name: name)
```

`new.html.erb` draws the passphrase field `if Passphrase.configured?`. `turned_off.html.erb` and `require_passphrase_set` go. `hosts_controller.rb` drops `@host_token = flash[:host_token]`, `hosts/show.html.erb` its host-link block, and `authentication.rb`'s header comment stops saying no access check reads the session.

**Verify, in order:** `bundle exec rspec spec/models spec/requests spec/channels spec/views spec/config spec/docs spec/lib`, then each converted `spec/system` file once, then `bundle exec rspec` whole. (`spec/support` holds no specs.)

## Phase 4: The claim page and the claim

**Implements:** D3, D4, D5, FR-3 (claim), FR-4 (claim view). **Satisfies:** AC-4.1 to 4.8, 4.9 (with Phase 2), 4.12, 4.14, 4.15, 5.1 to 5.4, 8.2.
**Files:** `app/controllers/host_links_controller.rb`, `app/controllers/concerns/game_access.rb`, `app/views/host_links/show.html.erb` (new, the claim page), `app/views/host_links/sign_in.html.erb` (new, the signed-out page), `config/routes.rb` (`post "host-link"`), `spec/support/secrecy_routes.rb` (the new `POST` entry and the rewritten `why` of `GET host-link`, `GET /` and the host page), `spec/requests/order_secrecy_spec.rb` (two more viewers in its sweep, "a non-host account" and "a valid legacy host cookie", for AC-8.2), `spec/requests/forgery_spec.rb`, `spec/requests/host_claim_spec.rb` (new), `spec/requests/host_claim_return_spec.rb` (new).

**First failing spec:** `spec/requests/host_claim_spec.rb`.

```ruby
RSpec.describe "Claiming a playtest game", type: :request do
  let(:ann) { make_account }
  let(:legacy) { legacy_game(power: "england") } # a Game with the host_account nil and its token digest; responds to #game, #host_token

  def phone_for(account) = sign_in_session(account).first

  it "shows a claim page naming the account and changes nothing, then claims on the button" do
    phone = phone_for(ann)
    phone.get "/games/#{legacy.game.public_id}/host-link", params: { token: legacy.host_token }
    expect(phone.response).to have_http_status(:ok)
    page = Nokogiri::HTML5(phone.response.body)
    expect(page.text).to include("ann@example.org")
    expect(page.at_css("input[name=token]")["value"]).to eq(legacy.host_token)
    expect(legacy.game.reload).to be_claimable

    phone.post "/games/#{legacy.game.public_id}/host-link", params: { token: legacy.host_token }
    expect(redirect_path(phone)).to eq("/games/#{legacy.game.public_id}/host")
    expect(legacy.game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
    phone.get "/games/#{legacy.game.public_id}/host"
    expect(phone.response).to have_http_status(:ok)
  end

  it "gives every failure of the proof the stranger 404, signed in or not"   # wrong, empty, array token; claimed; unknown; no proof
  it "redirects the game's own host account, by GET and POST, with any token or none"
  it "keeps a valid cookie beside a wrong token and answers 404"
  it "claims by cookie, with no token in the page or form, and deletes the cookie"
  it "sends a signed-out browser to sign-in with the return cookie set, and claims nothing"
  it "lets exactly one of two accounts claim at once" # shares the model race spec's approach
  it "sets no return cookie on a failure or for a signed-in browser"
  it "sends the headers of AC-4.7" # Cache-Control no-store, Referrer-Policy no-referrer, the Turbo no-cache meta, [FILTERED] in the Redirected to log line of each landing
  it "changes nothing but the host columns on a claim" # AC-4.8: seats, phases, orders, step-ins and the browser's seat cookies
end
```

```ruby
# host_links_controller.rb
class HostLinksController < ApplicationController
  before_action { response.set_header("Referrer-Policy", "no-referrer") }
  before_action :no_store
  rate_limit to: 20, within: 1.minute, scope: :links, by: -> { client_key }, with: -> { too_many_tries }

  def show = answer(find_game)

  def create = answer(find_game, claim: true)

  private

  # The ordered checks of D4. One place decides, so the GET and the POST cannot disagree.
  def answer(game, claim: false)
    return redirect_to(own_seat_target(game), status: :see_other) if game && host?(game)

    token = claim_proof(game)
    return stranger!(game) unless token

    return sign_in_prompt(game, token) unless signed_in?

    claim ? claim!(game, token) : render_claim(game, token)
  end

  def sign_in_prompt(game, token)
    store_return(game_host_link_path(game.public_id, **(params.key?(:token) ? { token: token } : {})))
    return redirect_to(sign_in_path, status: :see_other) if request.post?

    render :sign_in
  end

  def claim!(game, token)
    if Game.claim!(game, Current.account, token)
      forget_host_cookie(game)
      redirect_to own_seat_target(game.reload), status: :see_other
    else
      answer(find_game) # lost a race: the same account is now the host (redirect), anyone else is a stranger
    end
  end

  def render_claim(game, token)
    @game = game
    @token = params.key?(:token) ? token : nil # on the cookie path no token enters the page (D5)
    render :show
  end
end
```

```ruby
# game_access.rb: the one proof of D4 check 2
def claim_proof(game)
  return nil unless game&.claimable?
  return (params[:token].is_a?(String) && game.host_token?(params[:token]) ? params[:token] : nil) if params.key?(:token)

  cookie_proof(game)
end
```

The claim page (`host_links/show`) is a `.notice-page stack` like the sign-in confirmation: an `h1` "Claim this game", a sentence naming the signed-in email and the game (name or start date), and a form to `game_host_link_path` with the hidden `token` field only on the link path. It carries the Turbo no-cache meta through `content_for :head`, as `sign_in_links/show` does. `host_links/sign_in` says to sign in first and links to `sign_in_path`. Routes: `post "host-link", to: "host_links#create"` next to the existing `get`. `SecrecyRoutes`: the `GET host-link` entry's `why` is rewritten (a page for a claimable game with the right proof, never a cookie, never an order), (Phase 3 already dropped `fresh`) only its `why` text is rewritten, and `POST /games/:public_id/host-link` is added with `shows: :none`.

**Verify:** `bundle exec rspec spec/requests/host_claim_spec.rb spec/requests/host_claim_return_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/resume_secrecy_spec.rb spec/requests/board_flag_secrecy_spec.rb spec/requests/footer_spec.rb spec/requests/brand_head_spec.rb spec/requests/glyph_pages_spec.rb spec/requests/about_spec.rb spec/requests/forgery_spec.rb spec/requests/rate_limits_spec.rb spec/models/host_access_scan_spec.rb` (the `SecrecyRoutes` consumers). `forgery_spec` gains the signed-out `POST host-link` and the claim (the state it compares includes `host_account_id` and the digest). `host_claim_return_spec.rb` holds: the stored claim path after a signed-out `GET` and `POST`, the three landings and their return (the passkey as JSON), a new account returning to the claim page (AC-4.10), the cookie's attributes and its tampered, expired and used forms (AC-4.11), no cookie set on a failure or when signed in, and sign-out deleting it (AC-4.12), and a cookie-path claim end to end (AC-5.2).

## Phase 5: Your games, Claim your games, and the empty state

**Implements:** D6, D10, FR-3 (home), FR-4 (home views). **Satisfies:** AC-6.1 to 6.9, 8.3.
**Files:** `app/controllers/concerns/resumable_games.rb`, `app/controllers/home_controller.rb`, `app/views/home/index.html.erb`, `app/views/home/_game_card.html.erb`, `app/helpers/styleguide_helper.rb` (read, not edited: its four `SAMPLE_ENTRIES` stay valid because `Entry`'s new field has a default), `spec/requests/home_games_spec.rb` (new), `spec/requests/resumable_games_sources_spec.rb` (new), `spec/requests/guest_play_unchanged_spec.rb` (new), `spec/requests/root_spec.rb:17`, `spec/requests/resume_game_spec.rb:56` and `spec/system/screens_layout_spec.rb:53` (signed-out visitors now see "Sign in to host a game" where they saw "Create a game"; a signed-in visitor still sees it), `spec/requests/resume_game_spec.rb` and `resume_secrecy_spec.rb` (extended).

**First failing spec:** `spec/requests/home_games_spec.rb`.

```ruby
RSpec.describe "Your games", type: :request do
  it "lists the games the account hosts on a browser with no cookie, newest first, and shows no empty state" do
    ann = make_account
    older = Game.start!(host: ann, power: "england").game
    newer = Game.start!(host: ann, power: "france").game
    phone, = sign_in_session(ann)
    phone.get "/"
    page = Nokogiri::HTML5(phone.response.body)
    expect(page.css("a.game-card").map { |a| a["href"] }).to eq([ "/games/#{newer.public_id}/host", "/games/#{older.public_id}/host" ])
    expect(page.text).to include("You host this game")
    expect(page.at_css(".empty-state")).to be_nil
  end

  it "draws .empty-state in place of the list for a signed-in browser with nothing, and keeps both buttons" # AC-6.4
  it "has no .empty-state and shows Sign in to host a game when signed out, with Join a game and the lost-seat note" # AC-6.5
  it "keeps the seat cards of a signed-in browser, without the host line" # AC-6.3
  it "lists a legacy host cookie under Claim your games, signed in or not, and not under Your games" # AC-6.6
  it "lists a legacy host's game once, under Claim your games, when the browser holds both its host_ and its seat_ cookie, and under Your games after the claim" # AC-6.6
  it "makes one card of a hosted game that also has a seat cookie" # AC-6.2
  it "lists neither a junk, tampered or foreign cookie's game nor another account's games" # AC-6.7
  it "sends no-store, and lists the same guest games to a signed-in and a signed-out browser with the same cookies" # AC-6.9
  it "caps the account's games at the 40 newest" # AC-6.1
end
```

The file for AC-6.8 is `spec/requests/resumable_games_sources_spec.rb` (a request spec, because the concern needs a controller): it prepends a module that defines a private `extra_games` source onto `HomeController`, registers it with `stub_const("ResumableGames::SOURCES", ResumableGames::SOURCES + [ :extra_games ])`, and finds its entries merged on `/` (newest first, one card per game), the account source reading only `Current.account`. `spec/requests/guest_play_unchanged_spec.rb` (AC-8.3) compares the join page, a seat link, the order screen, the status and results streams' subscription pages and the stranger page for a signed-in and a signed-out browser with the same guest cookies, and finds no mention of accounts.

```ruby
# resumable_games.rb
LIMIT = 40
NAME = /\A(?:host|seat)_(.+)\z/
Entry = Data.define(:game, :phase, :power, :host, :href, :claim) do
  def initialize(claim: false, **rest) = super(claim: claim, **rest) # the style guide's samples build entries without it
end
SOURCES = %i[cookie_games account_games].freeze # a later source (#44's claimed seats) is one more name here

private

def resumable_games
  rows = SOURCES.flat_map { |source| send(source) }.group_by { |game, *| game.id }.values.map do |group|
    [ group.first.first, group.any? { |_, host, _| host }, group.filter_map { |_, _, seat| seat }.first ]
  end
  entries_for(rows)
end

# The games a valid host_ cookie could claim (spec 043 D5), as cards that open the claim page.
def claimable_games = entries_for(cookie_loaded.select { |game| cookie_proof(game) }.map { |game| [ game, false, nil ] }, claim: true)

# The distinct games named by host_ and seat_ cookies, at most LIMIT in all (spec 028 D2), loaded once for both lists.
def cookie_loaded
  @cookie_loaded ||= begin
    ids = request.cookies.keys.filter_map { |name| name[NAME, 1] }.select { |id| id.match?(GameAccess::PUBLIC_ID_SHAPE) }.uniq.first(LIMIT)
    ids.empty? ? [] : Game.includes(:seats).where(public_id: ids).to_a
  end
end

# A seat cookie is only a claim: a game is listed only when seat_of accepts it (spec 028 D2). A game whose host_ cookie still proves a
# claim is listed under "Claim your games" instead (spec 043 AC-6.6).
def cookie_games
  cookie_loaded.filter_map do |game|
    next if cookie_proof(game)

    seat = seat_of(game)
    [ game, host?(game), seat ] if seat
  end
end

def account_games
  return [] unless Current.account

  Current.account.hosted_games.includes(:seats).order(created_at: :desc, id: :desc).limit(LIMIT).map { |game| [ game, true, seat_of(game) ] }
end

# Each game's latest phase in one query, the sort and the card (spec 028 D3), for the rows [game, host, seat]; no rows, no query.
def entries_for(rows, claim: false)
  return [] if rows.empty?

  phases = Phase.where(game_id: rows.map { |game, *| game.id })
                .where("phases.number = (SELECT MAX(latest.number) FROM phases latest WHERE latest.game_id = phases.game_id)").index_by(&:game_id)
  rows.sort_by { |game, *| [ -game.created_at.to_f, -game.id ] }.filter_map do |game, host, seat|
    phase = phases[game.id]
    next unless phase # a game with no phase at all is dropped, never an error

    own = host ? (seat if seat == game.host_seat) : seat
    href = claim ? game_host_link_path(game.public_id) : (host ? own_seat_target(game) : game_path(game.public_id))
    Entry.new(game: game, phase: phase, power: own&.power, host: host, claim: claim, href: href)
  end
end
```

`HomeController` sets `@games = resumable_games` and `@claimable = claimable_games`. `_game_card.html.erb` shows "You host this game" for `entry.host` and, for `entry.claim`, the line "Claim it to keep hosting it.". `home/index.html.erb`:

```erb
<% if @games.any? %> ...the existing "Your games" section... <% end %>
<% if @claimable.any? %>
  <section class="stack" aria-labelledby="claim-games">
    <h2 id="claim-games">Claim your games</h2>
    <ul class="game-cards"><% @claimable.each do |entry| %><li><%= render "home/game_card", entry: entry %></li><% end %></ul>
  </section>
<% end %>
<% if signed_in? && @games.empty? && @claimable.empty? %>
  <p class="empty-state">You have no games yet. Create one, or join one with a code.</p>
<% end %>
<%= signed_in? ? link_to("Create a game", new_game_path, class: "button") : link_to("Sign in to host a game", sign_in_path, class: "button") %>
<%= link_to "Join a game", join_path, class: "button button--secondary" %>
<%= render "shared/lost_seat" %>
```

`own_seat_target` is unchanged (a hosted game opens the host page unless the browser holds the host's own seat).

**Verify:** `bundle exec rspec spec/requests/home_games_spec.rb spec/requests/resumable_games_sources_spec.rb spec/requests/guest_play_unchanged_spec.rb spec/requests/resume_game_spec.rb spec/requests/resume_secrecy_spec.rb spec/requests/root_spec.rb spec/requests/styleguide_spec.rb`.

## Phase 6: The maintainer's task, the README and the amendments

**Implements:** D8, FR-5, Story 11. **Satisfies:** AC-7.1 to 7.3, 11.1, 11.2.
**Files:** `lib/tasks/games.rake` (new), `README.md`, `web/docs/design-system.md`, the `spec.md` changelogs of specs 021, 022, 023, 024, 026, 027, 028, 042, 046, 047, 048, 049, 050 and 121, `spec/lib/games_assign_spec.rb` (new, shaped like `spec/lib/sign_in_rake_spec.rb`, with its guarded `load_tasks` and its `with_env`), `CHANGELOG.md` (an "Unreleased" entry, as `web/AGENTS.md` requires), `spec/docs/spec_amendments_spec.rb`, `spec/docs/design_system_spec.rb`, `spec/docs/host_accounts_note_spec.rb` (new).

**First failing spec:** `spec/lib/games_assign_spec.rb`.

```ruby
RSpec.describe "games:assign" do
  before(:all) { Rails.application.load_tasks unless Rake::Task.task_defined?("games:assign") } # a second load would double sign_in:link's action
  let(:started) { Game.start!(host: make_account(email: "old@example.org"), power: "england") }

  def run(game:, email:)
    originals = %w[GAME EMAIL].index_with { |name| ENV[name] } # with_env restores only the sign-in variables, so these are put back here
    ENV["GAME"] = game
    ENV["EMAIL"] = email
    Rake::Task["games:assign"].reenable
    Rake::Task["games:assign"].invoke
  ensure
    originals.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
  end

  it "assigns to the account with that address, whatever its case, and prints one line" do
    ann = make_account(email: "ann@example.org")
    expect { run(game: started.game.public_id, email: "Ann@Example.org") }.to output(/#{started.game.public_id}.*ann@example.org/).to_stdout
    expect(started.game.reload).to have_attributes(host_account_id: ann.id, host_token_digest: nil)
  end

  it "aborts for an unknown game or an address with no account, says which, changes nothing and sends no mail" do
    make_account(email: "ann@example.org")
    expect { run(game: "zzzzzzzzzzzz", email: "ann@example.org") }.to raise_error(SystemExit).and output(/No game/).to_stderr
    expect { run(game: started.game.public_id, email: "nobody@example.org") }.to raise_error(SystemExit).and output(/No account/).to_stderr
    expect(Account.where(email: "nobody@example.org")).to be_none
    expect(started.game.reload.host_account.email).to eq("old@example.org")
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "reassigns a game that has a host, and the old account is a stranger afterwards" # AC-7.3, through a request spec of /host
end
```

```ruby
# lib/tasks/games.rake
namespace :games do
  desc "Set a game's host: bin/rails games:assign GAME=<public id> EMAIL=<address>"
  task assign: :environment do
    game = Game.find_by(public_id: ENV["GAME"].to_s)
    account = Account.find_by(email: Account.normalize_email(ENV["EMAIL"]))
    abort "No game with that public id." unless game
    abort "No account with that address. Ask the person to sign in once first." unless account

    Game.assign_host!(game, account)
    puts "Game #{game.public_id} is now hosted by #{account.email}."
  end
end
```

The `CHANGELOG.md` entry names hosting with an account, the claim of playtest games, `games:assign` and `.empty-state`. The README work, with its spec: "Playtest access" becomes "Hosting a game" (sign-in, the optional passphrase, claim by link or cookie, `games:assign` with its `bin/kamal app exec` form); the passphrase row's wording; the line that calls the host link a password; "Coming back to a game"; the line that says nothing requires an account yet; and the note on a host signing in on a player's phone (AC-3.6). `spec/docs/host_accounts_note_spec.rb` reads `README.md` for those phrases and fails on the three outdated lines. Each amended spec gets one changelog row whose text contains "spec 043" and whose version is the next free one, with the version line moved to match; the new rows avoid the strings the existing finders of `spec_amendments_spec.rb` search for ("spec 029", "spec 045", "spec 046", "spec 048", "spec 121", "Amended by spec 027") by saying "Amended by spec 043 (host accounts, #43)" and naming sections, and the README keeps the phrases `sign_in_note_spec.rb` and `spec_amendments_spec.rb` check ("guest" and "unchanged" in its sign-in section); `spec_amendments_spec.rb` gains one example that checks all fourteen rows. `design-system.md`: the `.empty-state` row's "Built by" says `#43 (built)` and a short paragraph under "Account link (#42)" describes it (a muted sentence in the game card's box, no glyph); `design_system_spec.rb` checks the words.

**Verify:** `bundle exec rspec spec/lib spec/docs`.

## Phase 7: Screens, the style guide, the media and the stylesheet

**Implements:** D7, Story 9. **Satisfies:** AC-9.1 to 9.4.
**Files:** `app/views/styleguide/show.html.erb`, `app/assets/stylesheets/components.css` (Phase 7b only), `spec/system/host_accounts_screens_spec.rb` (new), `spec/system/host_accounts_media_spec.rb` (new, `media: true`), `spec/requests/styleguide_spec.rb`, `spec/system/styleguide_layout_spec.rb` (its existing checks run over the new section).

**First failing spec:** the system spec.

```ruby
RSpec.describe "Host accounts at phone width", type: :system do
  [ 360 ].each do |width|
    it "has no sideways scroll and no small tap target on the home page, new-game form and claim page" do
      account = make_account
      legacy = legacy_game(power: "england")
      with_viewport(width) do
        visit "/"
        measure_screen("signed-out home", width)
        sign_in_browser(account)
        visit "/"
        expect(page).to have_css(".empty-state")
        measure_screen("empty home", width)
        visit "/games/#{legacy.game.public_id}/host-link?token=#{legacy.host_token}"
        measure_screen("claim page", width)
        click_button "Claim this game"
        expect(page).to have_css("h1", text: /your game/i)
        visit "/"
        expect(page).to have_css("a.game-card", text: "You host this game")
        measure_screen("home with a game", width)
      end
    end
  end
end
```

The same spec measures the rest of AC-9.1: `/games/new` with `TRUCEBEARER_PASSPHRASE` set and unset (the example wraps `with_passphrase` and `without_passphrase`, which move out of `GameFlow` into a `Passphrases` module in `spec/support/host_account.rb`, included for every type, with `without_passphrase` added), the claim page signed out, and the home page with a claimable game (a `host_` cookie added to the browser by `legacy_cookie(legacy)`, a `SignInBrowser` helper that visits `/` and calls `add_cookie` with `signed_cookie_value`, and a seat cookie). AC-9.4's create-a-game flow is a second, plain example in the same file (media specs run only with `MEDIA=1`, so the flow is also proved on every run). `measure_screen` is the shared helper pattern already copied in the existing screen specs (a small module in `spec/support/screens.rb` is extracted only if three specs would otherwise copy it; this spec copies it, as the existing ones do). The styleguide gets a section `data-component="empty-state"` with the sample `<p class="empty-state">…</p>`; `styleguide_spec` checks the section exists. The media spec follows `spec/system/pr_media_example_spec.rb`: a signed-in account with no games creates one and lands on the host page (the GIF), with phone-width screenshots of the empty home, the claim page and the home with a game.

**Phase 7b, after the coordinator says #174 has merged** (merge `origin/main` first, re-measure the free bytes): the box of `.game-card` is shared rather than copied, which is what D7 asks for ("the same box as `.game-card`") and is the cheapest in bytes. In `components.css` the selector `a.game-card {` becomes `a.game-card,\n  .empty-state {` and one small rule follows that block, under its own comment:

```css
  /* ---- Empty state (#43): the game card's box, muted text ---- */
  .empty-state {
    color: var(--color-text-muted);
  }
```

The shared block gives the paragraph the card's flex column, padding, surface, border, radius and 44-pixel minimum height, and the rule after it (same layer, same specificity as the list's `.empty-state`, later) makes the text muted. The total cost is the 14 bytes of the selector plus the rule, about 70 bytes, under the bound that spec 1.0.1 sets (the game card's selector plus one rule, at most 150 added bytes). The markup is `<p class="empty-state">`, with no `text-muted` helper, because the rule above sets the colour. The check is `stylesheet_rules_spec` plus a new example that reads the added bytes (the selector's extra bytes and the rule) and holds them under 150. Until 7b the paragraph is plain text without a box, which the system spec tolerates because it asserts the element, not its border. `docs/design-system.md` describes it as "a muted sentence in the game card's box, no glyph".

**Verify:** `bundle exec rspec spec/system/host_accounts_screens_spec.rb spec/requests/styleguide_spec.rb spec/styles`, then the media with `MEDIA=1 bundle exec rspec spec/system/host_accounts_media_spec.rb`.

## Phase 8: The whole suite, the pull request

**Satisfies:** AC-8.1, 10.1, 10.2.
Commands, run one at a time and never two test runs at once: `bundle exec rspec` (system specs included), `bundle exec rubocop`, `bundle exec brakeman`, `bundle exec bundler-audit check --update`. `web/CHANGELOG.md` "Unreleased" is written in Phase 6 and re-read here. Then the implementation review (Opus, read-only), `session-wrap`, the push, the draft pull request with the template's "Screenshots" section filled by `bin/pr-media <number>`, CI, ready, assignee.

## Where each acceptance criterion group is proved

| AC | Spec |
|---|---|
| 1.1 to 1.5, 2.1 to 2.4 | `spec/requests/games_spec.rb`; 1.3 and 1.6 also `spec/models/game_host_spec.rb`; 1.5 `rate_limits_spec.rb` |
| 3.1 to 3.7 | `spec/requests/host_accounts_spec.rb` (the `HOST_ONLY` table and its siblings), `forgery_spec.rb` |
| 3.8 | `spec/models/host_access_scan_spec.rb` |
| 4.1 to 4.8, 4.14, 4.15, 5.1, 5.3, 5.4 | `spec/requests/host_claim_spec.rb` |
| 4.9 to 4.12, 5.2 | `spec/requests/host_claim_return_spec.rb`, `sign_in_return_spec.rb` |
| 4.13 | `spec/lib/sign_in_return_spec.rb` |
| 6.1 to 6.7, 6.9 | `spec/requests/home_games_spec.rb` |
| 6.8 | `spec/requests/resumable_games_sources_spec.rb` |
| 7.1 to 7.3 | `spec/lib/games_assign_spec.rb` (7.3's "stranger afterwards" through a request spec) |
| 8.1 | the whole suite |
| 8.2 | the secrecy sweeps (`order_secrecy_spec.rb` and the `SecrecyRoutes` consumers) with two more viewers, "a non-host account" and "a valid legacy host cookie", added to its viewer list in Phase 4 |
| 8.3, 8.4 | `spec/requests/guest_play_unchanged_spec.rb`; 8.4 also `host_accounts_spec.rb` (the seat cookie never opens a host route) |
| 9.1, 9.4 | `spec/system/host_accounts_screens_spec.rb` |
| 9.2, 9.3 | `styleguide_spec.rb`, `design_system_spec.rb`, `stylesheet_rules_spec.rb` |
| 10.1, 10.2 | Phase 8 |
| 11.1, 11.2 | `spec/docs/spec_amendments_spec.rb`, `spec/docs/host_accounts_note_spec.rb` |

## Proof of each "Done when" item

| Done when | Proved by |
|---|---|
| Creating and running a game needs a signed-in account, with the passphrase rule | `spec/requests/games_spec.rb` (AC-1.x, 2.x), `spec/requests/host_accounts_spec.rb` (the five browsers over every host-only route) |
| The host link is retired as the spec decides | `host_claim_spec.rb`, `host_claim_return_spec.rb`, `host_spec.rb` (no link block, no cookie) |
| Existing games can be attached | `host_claim_spec.rb` (link and cookie), `home_games_spec.rb` (Claim your games), `spec/lib/games_assign_spec.rb` |
| Every host route is gated by account and tested | the `HOST_ONLY` table spec, the secrecy sweep with the host account, `forgery_spec.rb` |
| Boundary and secrecy specs pass | the `SecrecyRoutes` consumers (`order_secrecy_spec.rb`, `resume_secrecy_spec.rb`, `board_flag_secrecy_spec.rb`, `footer_spec.rb`, `brand_head_spec.rb`, `glyph_pages_spec.rb`, `about_spec.rb`), `rules_engine_boundary_spec.rb`, `webauthn_boundary_spec.rb`, full `bundle exec rspec` |
| Full rspec, rubocop, brakeman, bundler-audit pass | Phase 8 commands |
| The styleguide shows `.empty-state` | `styleguide_spec.rb`, `host_accounts_screens_spec.rb`, `design_system_spec.rb` |
| PR media is in the PR body | `bin/pr-media <number>` after the draft exists |

## Self-review

- **Spec coverage:** D1 (3), D2 (3), D3 (1, 4), D4 (4), D5 (3 `cookie_proof`, 4, 5), D6 (5), D7 (7, 7b), D8 (1, 6), D9 (3), D10 (3, 5), D11 (3), D12 (2, used in 4), FR-1 (1), FR-2 (1, 3), FR-3 (3, 4, 5), FR-4 (3, 4, 5), FR-5 (6), Story 11 (6). AC-9.3's byte bound is checked in 7b.
- **Names:** `Game.claim!(game, account, token)`, `Game.assign_host!(game, account)`, `Game#claimable?`, `GameAccess#cookie_proof(game)`, `#claim_proof(game)` and `#forget_host_cookie(game)`, `SignInReturn#store_return(path)` and `#take_return`, `Authentication#landing_path(made)`, `ResumableGames#claimable_games`, spec helpers `host_account`, `legacy_game`, `sign_in_browser`, `sign_in_session` (existing) are used with the same signatures in every phase.
- **Risks:** the Phase 3 conversion is large; the sed is uniform and each group is its own commit. The browser-cookie spike (Phase 3) could fail, and its fallback is named. A migration on a populated database rebuilds `games`; the playtest database is small and the precedent migration did the same.
