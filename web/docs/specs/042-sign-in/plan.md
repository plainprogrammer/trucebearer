# Plan 042: Sign in with passkeys and an emailed link

**Spec:** `spec.md` 1.0.2 (approved at Gate A as 1.0.0; 1.0.1 and 1.0.2 are planning patches, no behaviour change). **Branch:** `web/42-sign-in`. **Status:** 0.3, after both Opus plan reviews (round 1: 9 blocking, round 2: 2 blocking, all taken), for Gate B.

## Goal

Accounts (an email, an optional name, passkeys) with sign-in by passkey or by an emailed link and typed code, a log and rake fallback for instances with no mail, and mail settings from the environment, without touching guest play. Eight phases, each ending with its own specs green. Every phase writes its specs first and sees them fail for the right reason before any code, and runs `bundle exec rspec <its files>` before the next phase starts. Never two test runs at once.

## Facts checked before planning (spikes, nothing written to the repo)

- `webauthn` 3.5.1 installs and loads on Ruby 4.0.10. It needs `base64` (Rails already brings it). `WebAuthn::FakeClient` registers and asserts against real verification, and its options `as_json` are the camelCase JSON the browser's `parseCreationOptionsFromJSON` takes. Its new gems are `android_key_attestation`, `bindata`, `cbor` (native), `cose`, `jwt`, `openssl-signature_algorithm`, `safety_net_attestation`, `tpm-key_attestation`; the PR lists the real lock diff.
- Selenium 4.54 has `add_virtual_authenticator` and `VirtualAuthenticatorOptions`. In headless Chrome 158 on `http://localhost` a virtual authenticator creates a discoverable credential, and `PublicKeyCredential.parseCreationOptionsFromJSON` and `toJSON()` exist. An IP address cannot be a relying-party id, so the sign-in system specs run on `localhost`.
- The test environment has no Solid Cache database (`:memory_store` in `config/environments/test.rb`), so the challenge store is a table (spec 1.0.1).
- The stylesheets weigh 32,453 of 32,768 bytes. The plan raises the limit to 34,816 by an amendment of spec 020 (spec 022 raised it the same way before).
- Existing specs the work meets: `spec/support/secrecy_routes.rb` (every route must be classified, every GET needs a `sweep` path), `spec/requests/forgery_spec.rb`, `rate_limits_spec.rb`, `layout_spec.rb`, `config/filter_parameters_spec.rb`, `config/production_config_spec.rb`, `support/deploy_config.rb` (its `VARIABLES` list is closed), `requests/styleguide_spec.rb` (an exact component list), `docs/spec_amendments_spec.rb`, `docs/design_system_spec.rb`, `docs/self_host_note_spec.rb`.

## Phase 1: Settings, mail configuration, log filter, deploy and README rows

**Implements:** D11, D12, D16, FR-4 (settings half). **Satisfies:** AC-7.1, 7.6, 7.7, 7.9, 7.10 (settings half), 7.11, and the dependency half of 8.4.
**Files:** `Gemfile`, `Gemfile.lock`, `lib/sign_in_settings.rb` (new), `config/initializers/sign_in_settings.rb` (new), `config/environments/production.rb`, `app/mailers/application_mailer.rb`, `config/initializers/filter_parameter_logging.rb`, `config/deploy.yml`, `.kamal/secrets`, `spec/rails_helper.rb`, `spec/support/sign_in_env.rb` (new), `spec/support/deploy_config.rb`, `spec/config/deploy_config_spec.rb`, `spec/config/production_config_spec.rb`, `spec/config/filter_parameters_spec.rb`, `spec/lib/sign_in_settings_spec.rb` (new), `spec/docs/self_host_note_spec.rb`, `README.md` (the six variable rows in the self-hosting table and the `TRUCEBEARER_HOST` note; the "Signing in" section comes in Phase 8).

**First failing spec:** `spec/lib/sign_in_settings_spec.rb`.

```ruby
RSpec.describe SignInSettings do
  def with_env(vars) = # sets, yields, restores, like with_passphrase
  it "is on only when address, from and host are all set and not blank" do
    with_env("TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org", "TRUCEBEARER_MAIL_FROM" => "play@example.org", "TRUCEBEARER_HOST" => "play.example.org") do
      expect(SignInSettings.mail_on?).to be(true)
    end
    with_env("TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org", "TRUCEBEARER_MAIL_FROM" => " ") do
      expect(SignInSettings.mail_on?).to be(false)
      expect(SignInSettings.missing_mail_variables).to eq(%w[TRUCEBEARER_MAIL_FROM TRUCEBEARER_HOST])
    end
  end
  it "builds the emailed link from the host, never from a request" do
    with_env("TRUCEBEARER_HOST" => "play.example.org") { expect(SignInSettings.mail_link_base).to eq("https://play.example.org") }
  end
  it "uses STARTTLS always except on 465, where TLS is implicit, with 5 second timeouts" do
    expect(SignInSettings.smtp_settings("TRUCEBEARER_SMTP_ADDRESS" => "s", "TRUCEBEARER_SMTP_PORT" => "465"))
      .to include(address: "s", port: 465, tls: true, open_timeout: 5, read_timeout: 5)
    expect(SignInSettings.smtp_settings("TRUCEBEARER_SMTP_ADDRESS" => "s")).to include(port: 587, enable_starttls: :always)
    expect(SignInSettings.smtp_settings("TRUCEBEARER_SMTP_ADDRESS" => "s")).not_to include(:user_name, :password)
  end
  it "reads the passkey origin: the setting, then https plus the host, then the request's own" do
    # parse_origin! refuses "play.example.org", "https://x.org/path", "https://x.org/", "https://x.org?q=1" with an ArgumentError
  end
end
```

```ruby
# lib/sign_in_settings.rb
module SignInSettings
  MAIL_VARIABLES = %w[TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM TRUCEBEARER_HOST].freeze

  def self.value(name, env = ENV) = env[name].to_s.strip.presence
  def self.missing_mail_variables(env = ENV) = MAIL_VARIABLES.reject { |name| value(name, env) }
  def self.mail_on?(env = ENV) = missing_mail_variables(env).empty?
  # Some mail setting is given but mail is still off: the operator must be told at boot (TRUCEBEARER_HOST alone is set on every deploy).
  def self.partly_configured?(env = ENV) = !mail_on?(env) && %w[TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM].any? { |n| value(n, env) }
  def self.mail_link_base(env = ENV) = "https://#{value('TRUCEBEARER_HOST', env)}"

  def self.smtp_settings(env = ENV)
    port = (value("TRUCEBEARER_SMTP_PORT", env) || 587).to_i
    settings = { address: value("TRUCEBEARER_SMTP_ADDRESS", env), port: port, open_timeout: 5, read_timeout: 5 }
    settings.merge!(port == 465 ? { tls: true } : { enable_starttls: :always })
    settings[:openssl_verify_mode] = "peer" # certificates are verified, said out loud so a spec can see it
    user = value("TRUCEBEARER_SMTP_USERNAME", env)
    settings.merge!(user_name: user, password: env["TRUCEBEARER_SMTP_PASSWORD"].to_s, authentication: :plain) if user
    settings
  end

  def self.parse_origin!(raw) # "https://play.example.org" or "http://localhost:3000"; anything else raises
    uri = begin URI.parse(raw.to_s) rescue URI::InvalidURIError then nil end
    ok = uri.is_a?(URI::HTTP) && uri.host.present? && uri.path.empty? && uri.query.nil? && uri.fragment.nil? && !raw.to_s.end_with?("/")
    raise ArgumentError, "TRUCEBEARER_PASSKEY_ORIGIN must be an origin such as https://play.example.org, not #{raw.inspect}" unless ok
    raw.to_s
  end

  def self.passkey_origin(request, env = ENV)
    set = value("TRUCEBEARER_PASSKEY_ORIGIN", env)
    return parse_origin!(set) if set
    host = value("TRUCEBEARER_HOST", env)
    host ? "https://#{host}" : request.base_url
  end

  def self.passkey_rp_id(request, env = ENV) = URI.parse(passkey_origin(request, env)).host
end
```

`config/initializers/sign_in_settings.rb` starts with `require_relative "../../lib/sign_in_settings"`, because `lib/` is autoloaded only after the initializers have run (the way `production.rb` already handles `CableOrigins`). It runs in every environment: it validates `TRUCEBEARER_PASSKEY_ORIGIN` through `parse_origin!` (a bad value stops boot), and when `SignInSettings.partly_configured?` writes one `Rails.logger.warn("Mail is off: set #{missing.join(', ')} ...")`. `production.rb` gains, in the manner of `CableOrigins`:

```ruby
require_relative "../../lib/sign_in_settings"
# ...
if SignInSettings.mail_on? # SMTP only when mail is fully set (spec AC-7.6); otherwise nothing is ever delivered
  config.action_mailer.delivery_method = :smtp
  config.action_mailer.smtp_settings = SignInSettings.smtp_settings
end
config.action_mailer.raise_delivery_errors = true
config.action_mailer.logger = nil # the mailer prints whole messages at debug, links and codes included (spec D11)
```

and the `example.com` `default_url_options` line is removed (the mailer gets its link as an argument). `ApplicationMailer` `default from: -> { ENV["TRUCEBEARER_MAIL_FROM"].to_s.strip.presence || "Trucebearer <noreply@localhost>" }`. `filter_parameter_logging.rb` adds `:sign_in_code, :credential`. `deploy.yml` adds, under `env.clear`, the five variables with the same `.to_s.split.join(" ").to_json` ERB the About settings use, and `TRUCEBEARER_SMTP_PASSWORD` under `env.secret`. Kamal resolves `env.secret` only from `.kamal/secrets` and stops on a missing entry (`bin/kamal config` does not resolve secrets, so it cannot prove this), so `.kamal/secrets` gets `TRUCEBEARER_SMTP_PASSWORD=$TRUCEBEARER_SMTP_PASSWORD` (blank when unset), and `spec/config/deploy_config_spec.rb` changes with it: its `contain_exactly("RAILS_MASTER_KEY", "TRUCEBEARER_PASSPHRASE")` becomes three names, and its `.kamal/secrets` check gets the new line. `spec/docs/self_host_note_spec.rb` requires every deploy variable in the README's self-hosting table, with the password row marked Secret "Yes", so the six rows go there now. `DeployConfig::VARIABLES` gains the six names.

`spec/support/sign_in_env.rb` defines the module `SignInEnv` and is the one helper file for the settings: `with_env(vars) { }` sets and restores variables, `with_mail_on { }` sets the three mail variables to `smtp.example.org`, `play@example.org` and `play.example.org` and uses the `:test` delivery method, and a global `config.around` hook for every example (not only a type) deletes the six sign-in variables (`TRUCEBEARER_SMTP_ADDRESS`, `_MAIL_FROM`, `_SMTP_PORT`, `_SMTP_USERNAME`, `_SMTP_PASSWORD`, `_PASSKEY_ORIGIN`) and `TRUCEBEARER_HOST` around each example, so a developer's exported shell never changes mail mode or the passkey origin. `spec/rails_helper.rb` requires it (and, in later phases, each new support file; there is no glob there).

AC-7.6 is proved by text and unit specs in the manner of `production_config_spec` (the live lines of `production.rb` read the settings, guard `delivery_method` with `mail_on?`, drop the `example.com` line, and set `logger = nil`), plus `SignInSettings` unit specs; the spec patch 1.0.2 words the AC that way, because nothing in the suite boots production.

**Verify:** `bundle exec rspec spec/lib/sign_in_settings_spec.rb spec/config spec/docs`, then `bin/kamal config` with only `TRUCEBEARER_HOST` set (it must still render).

## Phase 2: Accounts, sessions, authentication, header link, sign-out

**Implements:** D1 (email), D7, D8, D14, D15, FR-1 (accounts, sessions), FR-2 (Session, Current, Authentication). **Satisfies:** AC-4.6, 4.14, 5.1 to 5.5, 8.2, 8.5.
**Files:** `db/migrate/20261130120000_create_accounts_and_sessions.rb`, `db/schema.rb`, `app/controllers/sign_ins_controller.rb` (a placeholder page for now), `app/controllers/accounts_controller.rb` (`show`, minimal), `app/controllers/passkeys_controller.rb` (`new`, minimal), `app/views/sign_ins/show.html.erb`, `app/views/accounts/show.html.erb`, `app/views/passkeys/new.html.erb`, `app/models/account.rb`, `app/models/session.rb`, `app/models/current.rb`, `app/controllers/concerns/authentication.rb`, `app/controllers/application_controller.rb`, `app/controllers/sessions_controller.rb`, `app/controllers/other_sessions_controller.rb`, `app/views/layouts/application.html.erb`, `config/routes.rb`, `spec/support/accounts.rb` (new), `spec/rails_helper.rb`, `spec/requests/sign_in_forgery_spec.rb` (new; each phase that adds a POST, PATCH or DELETE adds its routes to it, with a before-and-after state check, as `forgery_spec` does: AC-6.4), `spec/models/account_spec.rb`, `spec/models/session_spec.rb`, `spec/requests/sessions_spec.rb`, `spec/requests/header_link_spec.rb`, `spec/support/secrecy_routes.rb`.

**First failing spec:** `spec/requests/sessions_spec.rb` (a signed-in browser can `DELETE /session`; the cookie and row go; replaying the token fails; `GET /account` signed out redirects to `/sign-in`, AC-4.6). AC-5.3 has its own cases: a forged, an unsigned, a tampered and an unknown-token cookie each leave the request working and delete the cookie.

```ruby
class CreateAccountsAndSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :accounts do |t|
      t.string :email, null: false
      t.string :name
      t.string :webauthn_id, null: false
      t.timestamps
      t.index :email, unique: true
      t.index :webauthn_id, unique: true
      t.check_constraint "email = lower(email) AND email NOT GLOB '*[^ -~]*'", name: "accounts_email_is_lowercase"
      t.check_constraint "name IS NULL OR length(name) BETWEEN 1 AND 40", name: "accounts_name_is_none_or_1_to_40"
    end
    create_table :sessions do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :token_digest, null: false
      t.datetime :last_seen_at, null: false
      t.timestamps
      t.index :token_digest, unique: true
    end
  end
end
```

```ruby
class Account < ApplicationRecord
  EMAIL_SHAPE = /\A[A-Za-z0-9.!#$%&'*+\/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+\z/
  has_many :sessions, dependent: :delete_all
  normalizes :email, with: ->(value) { value.to_s.gsub(/\A +| +\z/, "").downcase }
  before_validation(on: :create) { self.webauthn_id ||= SecureRandom.urlsafe_base64(32) }
  validates :email, format: { with: EMAIL_SHAPE }, length: { maximum: 254 } # no uniqueness validation: the unique index is the rule, so create_or_find_by! can recover from a race
  def self.normalize_email(value) = value.is_a?(String) ? value.gsub(/\A +| +\z/, "").downcase : nil # spaces only, so a newline stays and the shape check refuses it (AC-1.7)
  def self.email_shaped?(value) = (e = normalize_email(value)) && e.length <= 254 && e.match?(EMAIL_SHAPE)
end
```

```ruby
class Session < ApplicationRecord
  LIFETIME = 30.days
  TOUCH_EVERY = 1.hour
  belongs_to :account
  def self.start(account) # returns [row, token]; also removes this account's expired rows
    account.sessions.where("last_seen_at < ?", LIFETIME.ago).delete_all
    token = Token.generate
    [ create!(account: account, token_digest: Token.digest(token), last_seen_at: Time.current), token ]
  end
  def self.find_live(token)
    row = find_by(token_digest: Token.digest(token.to_s)) if token.present?
    row if row && row.last_seen_at > LIFETIME.ago
  end
  def touch_if_stale! = (update_columns(last_seen_at: Time.current) if last_seen_at < TOUCH_EVERY.ago)
end
```

```ruby
module Authentication
  extend ActiveSupport::Concern
  COOKIE = :account_session
  included do
    before_action :resume_session
    helper_method :signed_in?
  end

  private

  def signed_in? = Current.account.present?

  def resume_session
    return if cookies[COOKIE].nil? # no cookie: no query
    row = Session.find_live(cookies.signed[COOKIE]) # nil for a forged, unsigned or tampered value too
    return cookies.delete(COOKIE) unless row # a bad, old or unknown cookie is signed out and deleted, never an error
    row.touch_if_stale!
    Current.session = row
    Current.account = row.account
  end

  def start_session_for(account)
    Current.session&.destroy
    reset_session # a new Rails session and CSRF token at every sign-in (spec D5)
    row, token = Session.start(account)
    cookies.signed.permanent[COOKIE] = { value: token, httponly: true, same_site: :lax, secure: !!(Rails.configuration.force_ssl || Rails.env.production?) }
    Current.session, Current.account = row, account
  end

  def end_session
    Current.session&.destroy
    reset_session
    cookies.delete(COOKIE)
    Current.reset
  end

  def require_account
    return if signed_in?
    return render(json: { error: "signed_out" }, status: :unauthorized) if request.format.json? || request.xhr?
    redirect_to sign_in_path, status: :see_other
  end

end
```

`ApplicationController` includes `Authentication`. The layout header gets one link (`link_to signed_in? ? "Account" : "Sign in", signed_in? ? account_path : sign_in_path, class: "app-header__link"`). Phase 2 also adds the three GET routes the layout and `require_account` already point at, each as a minimal page, so no page raises between phases: `GET /sign-in` (`SignInsController#show`, a heading and a placeholder sentence that Phase 3 replaces; a signed-in browser is redirected to `/account`), `GET /account` (`AccountsController#show`, `before_action :require_account`) and `GET /account/passkeys/new` (`PasskeysController#new`, `require_account`). Every page of this feature calls Rails' built-in `no_store` and carries the `turbo-cache-control: no-cache` meta (`content_for :head`). Their secrecy rows go in now, each in the shape of the others, `shows: :none, revealed: :none, why: "..."` (the spec requires the `revealed` key), with sweep paths `/sign-in`, `/account` and `/account/passkeys/new` for the GETs.

`SessionsController#destroy` calls `end_session` and redirects to `root_path` (303); `OtherSessionsController#destroy` (`before_action :require_account`) runs `Current.account.sessions.where.not(id: Current.session.id).delete_all`. Routes: `delete "session"`, `delete "session/others"`.

`spec/support/accounts.rb` (required from `rails_helper.rb`): `sign_in_session(account)` makes an integration session that holds a valid `account_session` cookie by signing it with the cookie jar (`ActionDispatch::Request.new(Rails.application.env_config.deep_dup).cookie_jar`), so request specs never need the real flow until Phase 3.

Secrecy table: every route is classified in the phase that adds it. Here: the three GETs above and `DELETE /session` and `DELETE /session/others` (`shows: :none`, no sweep for the DELETEs).

**Verify:** `bundle exec rspec spec/models/account_spec.rb spec/models/session_spec.rb spec/requests/sessions_spec.rb spec/requests/header_link_spec.rb spec/requests/layout_spec.rb spec/requests/footer_spec.rb spec/requests/brand_head_spec.rb spec/requests/glyph_pages_spec.rb spec/requests/order_secrecy_spec.rb spec/requests/resume_secrecy_spec.rb`.

## Phase 3: The emailed link (request, confirmation, redemption, mail, log)

**Implements:** D2, D4 (token half), D5, D6 (link limits), D10, D11 (delivery), D16, FR-3 (link controllers), FR-4. **Satisfies:** AC-1.1, 1.3 to 1.9, 1.11, 1.12, 6.1 to 6.5, 7.2, 7.3 (the forged `Host` header, a request spec of the mailed link), 7.4, 7.10 (delivery half), and the link part of AC-1.2 and AC-1.10 (the code part is Phase 4's and the passkey part Phase 5's).
**Files:** `db/migrate/20261130120100_create_sign_in_links.rb`, `db/schema.rb`, `spec/support/sign_in_env.rb`, `app/models/sign_in_link.rb`, `app/models/sign_in_delivery.rb`, `app/controllers/concerns/sign_in_pending.rb`, `spec/requests/sign_in_forgery_spec.rb`, `app/mailers/sign_in_mailer.rb`, `app/views/sign_in_mailer/link.{text,html}.erb`, `app/controllers/sign_ins_controller.rb`, `sign_in_emails_controller.rb`, `sign_in_checks_controller.rb`, `sign_in_links_controller.rb`, `app/views/sign_ins/show.html.erb` (replaces the placeholder), `sign_in_checks/show.html.erb`, `sign_in_links/show.html.erb`, `sign_in_links/invalid.html.erb`, `config/routes.rb`, `spec/models/sign_in_link_spec.rb`, `spec/requests/sign_in_link_spec.rb`, `spec/requests/sign_in_enumeration_spec.rb`, `spec/mailers/sign_in_mailer_spec.rb`, `spec/support/secrecy_routes.rb`.

**First failing spec:** AC-1.1, the whole first story as one request spec.

```ruby
RSpec.describe "Signing in by emailed link", type: :request do
  include SignInEnv # with_env, with_mail_on (Phase 1), included for request, system and model specs by sign_in_env.rb

  it "sends a link, shows a confirmation page, and the button makes the account and the session (AC-1.1)" do
    with_mail_on do
      post "/sign-in/email", params: { email: "Ann@Example.org " }
      expect(response).to redirect_to("/sign-in/check")
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq([ "ann@example.org" ])
      expect(Account.count).to eq(0)
      link = mail.text_part.body.to_s[%r{https://play\.example\.org(/sign-in/link\?token=[^\s]+)}, 1]
      token = Rack::Utils.parse_query(URI(link).query)["token"] # decodes the escaping the mail applies (the token's base64 holds + / =)
      expect(SignInLink.find_by_token_for(:sign_in, token)).to be_present
      get link
      expect(response.body).to include("ann@example.org")
      expect(Account.count).to eq(0)
      post "/sign-in/link", params: { token: token }
      expect(response).to redirect_to("/account/passkeys/new")
      expect(Account.pluck(:email)).to eq([ "ann@example.org" ])
      get "/account"
      expect(response).to have_http_status(:ok)
    end
  end
end
```

```ruby
class CreateSignInLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :sign_in_links do |t|
      t.string :email, null: false
      t.string :token_digest
      t.string :code_digest
      t.datetime :expires_at, null: false
      t.datetime :consumed_at
      t.integer :failed_attempts, null: false, default: 0
      t.timestamps
      t.index :token_digest, unique: true
      t.index [ :email, :created_at ]
    end
  end
end
```

```ruby
class SignInLink < ApplicationRecord
  LIFETIME = 15.minutes
  CODE_DIGITS = 8
  generates_token_for(:sign_in, expires_in: LIFETIME) { consumed_at }  # a consumed row's token stops verifying

  scope :live, -> { where(consumed_at: nil).where("expires_at > ?", Time.current) }

  # Returns [row, token, code]. code is nil for the rake task's rows. Old rows go first (a day), so no job is needed.
  def self.issue!(email, with_code: true)
    where("created_at < ?", 24.hours.ago).delete_all
    transaction do
      row = create!(email: email, expires_at: LIFETIME.from_now)
      token = row.generate_token_for(:sign_in)
      code = with_code ? format("%0#{CODE_DIGITS}d", SecureRandom.random_number(10**CODE_DIGITS)) : nil
      row.update!(token_digest: Token.digest(token), code_digest: code && digest_code(code))
      [ row, token, code ]
    end
  end

  def self.digest_code(code)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.key_generator.generate_key("sign-in code", 32), code.to_s)
  end

  # nil unless the token verifies, belongs to a live row and wins the one atomic update.
  def self.redeem_token(token)
    row = find_by_token_for(:sign_in, token.to_s)
    return unless row && row.token_digest && ActiveSupport::SecurityUtils.secure_compare(Token.digest(token), row.token_digest)
    row.consume!
  end

  def consume!
    won = self.class.live.where(id: id).update_all(consumed_at: Time.current) == 1
    won ? self : nil
  end

  # [account, made_now]. Two links for one new address redeemed at once make one account, not an error.
  def self.account_for(email)
    existing = Account.find_by(email: email)
    return [ existing, false ] if existing
    account = Account.create_or_find_by!(email: email) # RecordNotUnique from a race is rescued by the finder
    [ account, account.previously_new_record? ]
  end

  # The 20-a-day cap of spec D6, counted from rows so a cleared cache cannot reset it; rake rows (no code) count toward nothing.
  def self.over_daily_cap?(email) = where(email: email, created_at: 24.hours.ago..).where.not(code_digest: nil).count >= 20
end
```

`SignInEmailsController#create`:

```ruby
class SignInEmailsController < ApplicationController
  before_action :no_store_page
  rate_limit to: 10, within: 3.minutes, scope: :sign_in_email_client, by: -> { client_key }, with: -> { too_many_tries }, only: :create
  rate_limit to: 5, within: 15.minutes, scope: :sign_in_email_address, by: -> { address_key }, with: -> { too_many_tries }, only: :create

  def create
    email = Account.normalize_email(params[:email])
    return invalid_email unless Account.email_shaped?(email) # the only visible difference (spec D10)
    return too_many_tries if SignInLink.over_daily_cap?(email)
    row = SignInDelivery.call(email, request: request) # issues a row, then mails or logs; never queries accounts
    remember_pending(row)
    redirect_to sign_in_check_path, status: :see_other
  end
  ...
end
```

`address_key` is `Digest::SHA256.hexdigest(Account.normalize_email(params[:email]).to_s)` (the cache key never holds the address). The two `rate_limit` lines are the 3-minute client and 15-minute address limits. The 24-hour cap of 20 is counted from rows, because the cache can be cleared: `create` runs `SignInLink.where(email: email, created_at: 24.hours.ago..).where.not(code_digest: nil).count >= 20` before issuing and answers `too_many_tries`, so rake rows (which have no code) count toward nothing. All three are tested (AC-6.1).

`SignInDelivery` (a plain Ruby object in `app/models/`) is the one place that decides mail or log. The token goes into the link escaped, because a `generates_token_for` token is strict base64 and can hold `+`, `/` and `=`; the rake task escapes it the same way. "Send again" calls the same object and the same daily cap.

```ruby
class SignInDelivery
  def self.call(email, request:)
    row, token, code = SignInLink.issue!(email)
    link = "/sign-in/link?token=#{ERB::Util.url_encode(token)}"
    begin
      if SignInSettings.mail_on?
        SignInMailer.link(row.email, "#{SignInSettings.mail_link_base}#{link}", code).deliver_now
      else
        Rails.logger.info("Sign-in link for #{email}: #{request.base_url}#{link} code: #{code}")
      end
    rescue StandardError => error # a mail server that fails: one error line, no link, no code; the row simply expires
      Rails.logger.error("Sign-in mail delivery failed: #{error.class}")
    end
    row
  end
end
```

The pending cookie (`remember_pending(row)`, in `SignInPending`, a small concern the three controllers include): it lists rows of **one address**, so a request for another address replaces the list instead of adding to it (Phase 4 relies on this): `cookies.encrypted[:sign_in_pending] = { value: (same_address ? ids + [row.id] : [row.id]).last(5), expires: 15.minutes, httponly: true, same_site: :lax, secure: ... }`. `SignInChecksController#show` redirects to `/sign-in` unless some listed row is live. `SignInLinksController#show` renders the confirmation page naming the row's email (looked up by `SignInLink.find_by_token_for(:sign_in, token)`; unknown or dead tokens render the same `invalid` page, status 422) with `turbo-cache-control: no-cache` and a form posting the token; `#create` calls `redeem_token`, then `SignInLink.account_for(email)`, `start_session_for`, and redirects to `/account/passkeys/new` when the account was made in this step, else `/` (all in one `SignInLink.transaction`). `SignInsController#show` redirects a signed-in browser to `/account`.

Mailer views say "15 minutes", "one use", the link and the code, and ignore-if-not-you; no game name.

Secrecy table gains `GET /sign-in`, `POST /sign-in/email`, `GET /sign-in/check`, `GET /sign-in/link` (sweep `/sign-in/link?token=sweep`), `POST /sign-in/link`.

**Verify:** `bundle exec rspec spec/models/sign_in_link_spec.rb spec/requests/sign_in_link_spec.rb spec/requests/sign_in_enumeration_spec.rb spec/mailers spec/requests/forgery_spec.rb spec/requests/order_secrecy_spec.rb`.

## Phase 4: The typed code, "Send again" and the rake task

**Implements:** D4 (code half), D5 (pending cookie), D6 (code limits), D11 (rake task). **Satisfies:** AC-2.1 to 2.7 (with 2.3a, 2.3b), 7.5, and the code part of AC-1.2, 1.5 and 1.10.
**Files:** `app/models/sign_in_link.rb` (adds `redeem_code`), `app/controllers/sign_in_codes_controller.rb`, `sign_in_agains_controller.rb`, `app/views/sign_in_checks/show.html.erb`, `lib/tasks/sign_in.rake`, `config/routes.rb`, `spec/rails_helper.rb`, `spec/requests/sign_in_forgery_spec.rb`, `spec/requests/sign_in_code_spec.rb`, `spec/models/sign_in_link_race_spec.rb`, `spec/lib/sign_in_rake_spec.rb`, `spec/support/secrecy_routes.rb`.

**First failing spec:** AC-2.1 (typed code signs in) and AC-2.2 (the address's tenth wrong try refuses even the right code).

```ruby
WRONG_TRIES_PER_DAY = 10 # in SignInLink

def self.redeem_code(ids, typed)
  code = typed.to_s.delete(" -")
  transaction do # SQLite takes the write lock here, so the count and the increment cannot interleave
    rows = live.where(id: ids).order(:created_at).to_a
    newest = rows.last
    return :unknown unless newest
    rows = rows.select { |row| row.email == newest.email } # one address per attempt, whatever the cookie lists
    tries = where(email: newest.email).where("created_at > ?", 24.hours.ago).sum(:failed_attempts)
    return :refused if tries >= WRONG_TRIES_PER_DAY
    match = rows.find { |row| row.code_digest && ActiveSupport::SecurityUtils.secure_compare(digest_code(code), row.code_digest) }
    return :wrong.tap { newest.increment!(:failed_attempts) } unless code.match?(/\A\d{8}\z/) && match
    match.consume!
  end
end
```

`SignInCodesController#create` is limited to 10 per 3 minutes per client (its own scope); a post with no valid pending cookie counts toward that limit only and answers like a wrong code (422). `SignInAgainsController#create` takes the address from the newest row the cookie lists (live or not) and runs the same `SignInDelivery` under the same two `rate_limit` scopes as Phase 3 and the same daily cap, with its own `by:` that digests the address of that row (`params[:email]` is absent here, and a nil key would put every "Send again" on the instance into one bucket). `lib/tasks/sign_in.rake`:

```ruby
namespace :sign_in do
  desc "Print a sign-in link for an address: bin/rails sign_in:link EMAIL=you@example.org"
  task link: :environment do
    email = Account.normalize_email(ENV["EMAIL"])
    abort "Give an address: bin/rails sign_in:link EMAIL=you@example.org" unless Account.email_shaped?(email)
    _row, token, _code = SignInLink.issue!(email, with_code: false)
    host = SignInSettings.value("TRUCEBEARER_HOST")
    path = "/sign-in/link?token=#{ERB::Util.url_encode(token)}"
    puts host ? "https://#{host}#{path}" : path
    warn "TRUCEBEARER_HOST is not set, so only the path is printed. Put your site's address in front of it." unless host
  end
end
```

The pending cookie lists rows of one address (Phase 3), and `redeem_code` also keeps only the rows of the newest row's address, so a guess is always charged to the address it was made against; a spec puts rows of two addresses in one cookie and shows the victim's cap still binds. The race spec (`self.use_transactional_tests = false`, with its tables emptied in an `after` hook, as `phase_concurrency_spec.rb` does, because threads in a transactional example share one connection and never race) runs two threads posting wrong codes and proves the address total never passes 10 and a code never redeems twice (it uses `ActiveRecord::Base.connection_pool` threads, as `phase_concurrency_spec` does).

**Verify:** `bundle exec rspec spec/requests/sign_in_code_spec.rb spec/models/sign_in_link_race_spec.rb spec/lib/sign_in_rake_spec.rb spec/requests/order_secrecy_spec.rb`.

## Phase 5: Passkeys on the server

**Implements:** D3, D12, D13, FR-1 (passkeys, challenges), FR-2 (Passkey, PasskeyCeremonies), FR-3 (passkey controllers, account page without the name). **Satisfies:** AC-3.1 to 3.6, 4.1 to 4.5, 4.8, 8.4, and the passkey part of AC-1.2 and AC-1.10.
**Files:** `db/migrate/20261130120200_create_passkeys.rb`, `db/schema.rb`, `spec/rails_helper.rb`, `spec/requests/sign_in_forgery_spec.rb`, `app/models/account.rb` (`has_many :passkeys`, `can_add_passkey?`), `app/models/passkey.rb`, `app/models/passkey_challenge.rb`, `app/controllers/concerns/passkey_ceremonies.rb`, `app/controllers/passkey_sign_ins_controller.rb`, `passkeys_controller.rb`, `accounts_controller.rb`, `app/views/accounts/show.html.erb`, `passkeys/new.html.erb`, `passkeys/remove.html.erb`, `config/routes.rb`, `spec/support/fake_authenticator.rb`, `spec/models/passkey_spec.rb`, `spec/models/passkey_challenge_race_spec.rb`, `spec/requests/passkey_sign_in_spec.rb`, `spec/requests/passkey_registration_spec.rb`, `spec/requests/passkey_removal_spec.rb`, `spec/models/webauthn_boundary_spec.rb`, `spec/support/secrecy_routes.rb`.

The migration creates both tables:

```ruby
create_table :passkeys do |t|
  t.references :account, null: false, foreign_key: { on_delete: :cascade }
  t.string :external_id, null: false
  t.text :public_key, null: false
  t.integer :sign_count, null: false, default: 0
  t.string :label, null: false
  t.datetime :last_used_at
  t.timestamps
  t.index :external_id, unique: true
end
create_table :passkey_challenges do |t|
  t.string :nonce_digest, null: false
  t.string :purpose, null: false
  t.integer :account_id # null for signing in; the registering account otherwise
  t.string :challenge, null: false
  t.datetime :expires_at, null: false
  t.timestamps
  t.index :nonce_digest, unique: true
end
```

**First failing spec:** `spec/requests/passkey_sign_in_spec.rb`, AC-3.1, with the gem's own client doing the authenticator's part, so the real verification runs.

```ruby
# spec/support/fake_authenticator.rb
module FakeAuthenticator
  ORIGIN = "http://www.example.com".freeze # the request spec host; the rp id is www.example.com
  def fake_client = @fake_client ||= WebAuthn::FakeClient.new(ORIGIN, encoding: :base64url)
  def register_passkey_for(account) # goes through the real routes, as a signed-in browser
    post "/account/passkeys/options"
    options = response.parsed_body
    attestation = fake_client.create(challenge: options["challenge"], rp_id: "www.example.com", user_verified: true)
    post "/account/passkeys", params: { credential: attestation }, as: :json
  end
end
```

```ruby
class PasskeyChallenge < ApplicationRecord
  LIFETIME = 5.minutes
  def self.issue!(purpose:, account_id: nil, challenge:)
    nonce = SecureRandom.urlsafe_base64(24)
    where("expires_at < ?", Time.current).delete_all
    create!(nonce_digest: Token.digest(nonce), purpose: purpose, account_id: account_id, challenge: challenge, expires_at: LIFETIME.from_now)
    nonce
  end
  # One delete that must report one row: of two racing requests only one gets the challenge.
  def self.consume(nonce, purpose:, account_id: nil)
    row = find_by(nonce_digest: Token.digest(nonce.to_s), purpose: purpose, account_id: account_id)
    return unless row && row.expires_at > Time.current
    row.challenge if where(id: row.id).delete_all == 1
  end
end
```

`PasskeyCeremonies` is the only concern that names `WebAuthn`, with `Passkey`:

```ruby
module PasskeyCeremonies
  extend ActiveSupport::Concern
  NONCE_COOKIE = :passkey_nonce

  private

  def relying_party
    origin = SignInSettings.passkey_origin(request)
    WebAuthn::RelyingParty.new(allowed_origins: [ origin ], id: SignInSettings.passkey_rp_id(request), name: "Trucebearer")
  end

  def start_ceremony(purpose, options, account: nil)
    nonce = PasskeyChallenge.issue!(purpose: purpose, account_id: account&.id, challenge: options.challenge)
    cookies.encrypted[NONCE_COOKIE] = { value: nonce, expires: PasskeyChallenge::LIFETIME.from_now, httponly: true, same_site: :lax, secure: !!(Rails.configuration.force_ssl || Rails.env.production?) }
    render json: options.as_json
  end

  def finish_ceremony(purpose, account: nil) # the challenge, or nil; a failed verification still spent it
    nonce = cookies.encrypted[NONCE_COOKIE]
    cookies.delete(NONCE_COOKIE)
    PasskeyChallenge.consume(nonce, purpose: purpose, account_id: account&.id)
  end

  def refused = render(json: { error: "refused" }, status: :unprocessable_content)
end
```

`Passkey` holds `registration_options(account, relying_party:)`, `register!(account:, response:, challenge:, relying_party:)`, `authentication_options(relying_party:)` and `authenticate(response:, challenge:, relying_party:)`. They use the relying party's own methods, which the gem provides and which hold no global state (`relying_party.options_for_registration`, `verify_registration(raw, challenge, user_verification: true)`, `options_for_authentication`, `verify_authentication(raw, challenge, user_verification: true) { |credential| stored_passkey }`), so nothing is configured per request on the gem and nothing is shared between Puma threads. Registration refuses past the cap (`Account#can_add_passkey?`, 10) and a credential id the account already holds; authentication also checks the user handle equals the account's `webauthn_id` when the assertion carries one, and the sign-count rule (the gem's own check matches it: both zero is fine, otherwise the new count must be higher), then updates `sign_count` and `last_used_at`. The controller passes `params.require(:credential).to_unsafe_h` (the JSON body arrives as `ActionController::Parameters`, which is not a Hash). A credential that is not a Hash with String `type`, `id` and `rawId` and a Hash `response` is refused before the gem sees it, and everything the gem or the encoding can raise (`WebAuthn::Error`, but also the plain `RuntimeError`s of its type and id checks, `ArgumentError` from bad base64, `NoMethodError` from a missing key) is rescued as `StandardError` inside `Passkey` and becomes `nil`, so a hand-made request is a 422, never a 500.

The controllers: `PasskeySignInsController` and `PasskeysController` call `before_action :no_store` first (so a 429 carries `no-store` too, AC-6.5), then declare their `rate_limit` (`scope: :passkey_json`, 20 per 3 minutes per client, `with:` answering `{ "error": "too_many" }` with status 429) before `require_account`, so a 429 precedes a 401; `PasskeysController` limits `require_account` to its actions and uses `only: %i[options create]` for the limit; the four JSON routes are drawn with `defaults: { format: :json }` so `require_account` answers 401 JSON by the route, not by guessing from the `Accept` header. The account page lists each passkey with its label, when it was added and when it was last used ("Not used yet"); `PasskeysController#new` is the "Add a passkey" page with its "Not now" link to `/` (AC-4.8); removal is a confirmation page (`shared/_confirm`, danger) whose `DELETE` removes the passkey and `Current.account.sessions.where.not(id: Current.session.id).delete_all`.

The gem is named only in `app/models/passkey.rb` and `app/controllers/concerns/passkey_ceremonies.rb`; `spec/models/webauthn_boundary_spec.rb` scans `app/`, `lib/` and `config/` for the word `WebAuthn` and `Gemfile` for a single new `webauthn` line.

The race spec (`self.use_transactional_tests = false`, tables emptied afterwards) calls `PasskeyChallenge.consume` from two threads and expects exactly one to get the challenge. The "expired challenge" case sets `expires_at` in the past on the row and keeps the cookie, because time travel would drop the cookie in the test client and test the missing-cookie path instead.

**Verify:** `bundle exec rspec spec/models/passkey_spec.rb spec/models/passkey_challenge_race_spec.rb spec/requests/passkey_sign_in_spec.rb spec/requests/passkey_registration_spec.rb spec/requests/passkey_removal_spec.rb spec/models/webauthn_boundary_spec.rb spec/requests/forgery_spec.rb spec/requests/order_secrecy_spec.rb`.

## Phase 6: The display name

**Implements:** D1 (name), FR-1 (`name`), FR-2 (shared cleaning). **Satisfies:** AC-4.9 to 4.13, 11.3.
**Files:** `app/models/clean_name.rb` (new), `app/models/game.rb`, `app/models/account.rb`, `app/controllers/accounts_controller.rb`, `app/views/accounts/show.html.erb`, `config/routes.rb`, `spec/support/secrecy_routes.rb` (`PATCH /account`, `shows: :none, revealed: :none, why: "..."`), `spec/requests/sign_in_forgery_spec.rb`, `spec/models/clean_name_spec.rb`, `spec/models/clean_name_scan_spec.rb` (new: the cleaning rules appear in one file, AC-11.3), `spec/requests/account_name_spec.rb`, `spec/models/game_name_scan_spec.rb` (unchanged unless it names the moved code).

**First failing spec:** `spec/models/clean_name_spec.rb` runs spec 121's own inputs (copied from `game_name_spec.rb`, not the rules text) through `CleanName.call`, then the same inputs through `Game.clean_name` and `Account`.

`CleanName` receives the body of `Game.clean_name` unchanged and the constant `LIMIT = 40`. `Game.clean_name(value) = CleanName.call(value)` and `Game::NAME_LIMIT = CleanName::LIMIT`, so every spec 121 example passes unmodified. `Account` normalises `name` with it and validates `length <= CleanName::LIMIT`. `AccountsController#update` reads `params[:name]`, refuses over 40 characters like `GamesController#form_error` does (422, "Keep the name to 40 characters or fewer.", the cleaned name cut to 40 in the field), and redirects to `/account` otherwise. The account page shows "Signed in as <email>" and the name only in its field and that line.

The spec's AC-4.13 wording about "no log line" means a line the app writes itself; Rails' own request log lists the posted `name` as it lists every form field, exactly as spec 121 accepted for a game's name, and `name` is not added to the filter.

**Verify:** `bundle exec rspec spec/models/clean_name_spec.rb spec/models/clean_name_scan_spec.rb spec/requests/account_name_spec.rb spec/models/game_name_spec.rb spec/models/game_name_scan_spec.rb spec/requests/game_name_spec.rb spec/requests/order_secrecy_spec.rb`.

## Phase 7: The browser side

**Implements:** D13 (browser), FR-3 (Stimulus controller). **Satisfies:** AC-3.7, 3.8, 3.9, 4.7, 4.15, and the browser half of AC-4.8.
**Files:** `app/javascript/controllers/passkey_controller.js` (new), `app/views/sign_ins/show.html.erb`, `app/views/passkeys/new.html.erb`, `app/views/accounts/show.html.erb`, `spec/support/system.rb` (a `with_virtual_authenticator` helper and the `:localhost` example hook), `spec/support/sign_in_ui.rb` (new, required from `rails_helper.rb`: `sign_in_by_email_link(address)` drives the real pages with mail on only around the request for the link (mail on sets `TRUCEBEARER_HOST`, which would change the passkey origin), reads the link from `ActionMailer::Base.deliveries`, visits the link's path (not its `https://play.example.org` URL) and clicks the confirmation button, so a system spec reaches `/account` without a cookie trick and the passkey steps that follow run with the request's own origin), `spec/rails_helper.rb`, `spec/system/passkey_sign_in_spec.rb`, `spec/system/passkey_add_spec.rb`.

**First failing spec:** `spec/system/passkey_sign_in_spec.rb`, AC-3.7: headless Chrome with a virtual authenticator, served on `localhost`.

```ruby
module VirtualAuthenticatorHelper
  # overrides: the options a spec changes (user_consenting: false makes the browser raise NotAllowedError, AC-3.9, AC-4.15)
  def with_virtual_authenticator(**overrides)
    options = Selenium::WebDriver::VirtualAuthenticatorOptions.new
    options.protocol = :ctap2
    options.transport = :internal
    options.resident_key = true
    options.user_verification = true
    options.user_verified = true
    overrides.each { |name, value| options.public_send("#{name}=", value) }
    authenticator = page.driver.browser.add_virtual_authenticator(options)
    yield authenticator
  ensure
    authenticator&.remove!
  end
end

# An IP address cannot be a relying-party id, so these specs run with the server as localhost. The hook is a before hook declared
# after the driven_by one: an around hook would run before the driver is chosen, when the session is still rack_test and has no
# server. The Rails system-test server sets Capybara.always_include_port, so only the host is given.
RSpec.configure do |config|
  config.include VirtualAuthenticatorHelper, type: :system
  config.before(:each, :localhost, type: :system) { Capybara.app_host = "http://localhost" }
  config.after(:each, :localhost, type: :system) { Capybara.app_host = nil }
end
```

The Chrome reset shim in `spec/support/system.rb` clears local storage only for the server's own host (127.0.0.1); the `:localhost` examples use no local storage, and the shim is extended to clear `localhost` too so a later example cannot inherit it.

```js
// app/javascript/controllers/passkey_controller.js
import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// One controller for both ceremonies (spec D13). It does nothing the email route does not already offer, so any failure leaves that route open.
export default class extends Controller {
  static targets = [ "button", "message", "unsupported" ]
  static values = { kind: String, optionsUrl: String, url: String }

  connect() {
    const capable = typeof PublicKeyCredential !== "undefined" &&
      typeof PublicKeyCredential.parseCreationOptionsFromJSON === "function" &&
      typeof PublicKeyCredential.parseRequestOptionsFromJSON === "function"
    this.buttonTargets.forEach((button) => { button.hidden = !capable })
    this.unsupportedTargets.forEach((node) => { node.hidden = capable })
  }

  async run(event) {
    event.preventDefault()
    this.show("")
    try {
      const options = await this.post(this.optionsUrlValue)
      const credential = this.kindValue === "register"
        ? await navigator.credentials.create({ publicKey: PublicKeyCredential.parseCreationOptionsFromJSON(options) })
        : await navigator.credentials.get({ publicKey: PublicKeyCredential.parseRequestOptionsFromJSON(options) })
      const result = await this.post(this.urlValue, { credential: credential.toJSON() })
      Turbo.cache.clear() // no cached page may still say "Sign in"
      Turbo.visit(result.redirect, { action: "replace" })
    } catch (error) {
      this.show(error.name === "NotAllowedError" ? "That was cancelled. You can try again, or use the email link." : "That didn't work. You can try again, or use the email link.")
    }
  }

  async post(url, body = {}) {
    const response = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json", "Accept": "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      body: JSON.stringify(body),
      credentials: "same-origin"
    })
    if (!response.ok) throw new Error(`status ${response.status}`)
    return response.json()
  }

  show(text) { if (this.hasMessageTarget) this.messageTarget.textContent = text }
}
```

The sign-in page's button is `<button type="button" hidden data-passkey-target="button" data-action="passkey#run">Sign in with a passkey</button>`, and the account and add pages carry the register variant plus an `unsupported` sentence ("This browser can't make a passkey. You can still sign in by email."). The JSON create actions answer `{ redirect: path }`. The system specs sign in once by the email link (so no hand-made cookie), register a passkey through the account page on the virtual authenticator, sign out, and sign in with the passkey (AC-3.7, no email typed), AC-3.8 (the page with the helper functions deleted, and with the object deleted: a `Page.addScriptToEvaluateOnNewDocument` CDP call that removes them before the page's scripts run, its identifier kept and passed to `Page.removeScriptToEvaluateOnNewDocument` in an `ensure`, because the browser is reused by later examples), AC-3.9 (a cancelled ceremony: the virtual authenticator with `user_consenting = false` makes the browser raise `NotAllowedError`; and a 429 forced by 21 requests), AC-4.7 and AC-4.15.

If headless Chrome cannot run the virtual authenticator on the CI image, the specs fall back to the request specs of Phase 5 for the ceremonies and keep a system spec that stubs `navigator.credentials` in the page for the controller's behavior; the PR says which ran. The spike above passed locally, so this is the fallback and not the plan.

**Verify:** `bundle exec rspec spec/system/passkey_sign_in_spec.rb spec/system/passkey_add_spec.rb` (Chrome installed).

## Phase 8: Screens, style guide, documents, amendments

**Implements:** D8 (screens), FR-5, Story 9, Story 11. **Satisfies:** AC-7.8, 8.1, 8.3, 9.1 to 9.6, 10.1, 10.2, 11.1, 11.2.
**Files:** `app/assets/stylesheets/components.css`, `layout.css`, `app/views/styleguide/show.html.erb`, `spec/requests/styleguide_spec.rb`, `spec/styles/stylesheet_rules_spec.rb`, `spec/system/sign_in_screens_spec.rb`, `docs/design-system.md`, `spec/docs/design_system_spec.rb`, `spec/docs/spec_amendments_spec.rb`, `spec/docs/sign_in_note_spec.rb` (new), `README.md`, `CHANGELOG.md`, `docs/specs/020-base-stylesheet/spec.md`, `docs/specs/022-phase-lifecycle/spec.md`, `docs/specs/121-game-name/spec.md`, `docs/specs/042-sign-in/screens/` (screenshots).

**First failing spec:** `spec/system/sign_in_screens_spec.rb` (AC-9.1 at 360 pixels for the six pages) and the styleguide spec expecting a `notice-page` component.

CSS: `.notice-page` reuses `.stack` and `.prose` and adds only what they lack (a centered narrow column and the code field's letter-spacing); `.app-header__link` is a 44-pixel flex end item. Both sit under their own comments and weigh at most 1,000 bytes together. `spec/styles/stylesheet_rules_spec.rb` raises its limit to `34 * 1024` and gains the 1,000-byte check. `/styleguide` gains a `notice-page` section holding the "Check your email" markup with static sample text, built from `.field`, `.control` and `.button`. The amendments: spec 020 2.2.0 (the header link and the 34 KB limit), spec 022 1.12.0 (the new route rows in FR-9), spec 121 1.0.2 (`Game.clean_name` delegates), each with a row naming "spec 042", checked by `spec_amendments_spec.rb`; the version numbers are checked again after the last merge of `main`. `design-system.md`: the "Check your email" row says built (#42), `.app-header` names the account link, and the manifest paragraph says the revisit found `minimal-ui` still right because guests keep playing and the session cookie lives in the Safari tab. `README.md` gets the "Signing in" section and the six rows, and the `TRUCEBEARER_HOST` row's note; `spec/docs/sign_in_note_spec.rb` checks each variable name, the log warning, the rake and `bin/kamal app exec` line, the "choose once" origin warning and the reason for `webauthn`. `CHANGELOG.md` gets one "Added" entry under Unreleased (#42).

**Verify (the whole Issue):** `bundle exec rspec`, `bundle exec rubocop`, `bundle exec brakeman`, `bundle exec bundler-audit check --update`, each in `web/`, one at a time; then the secrecy and boundary specs by name (`order_secrecy_spec`, `resume_secrecy_spec`, `webauthn_boundary_spec`, `rules_engine_boundary_spec`) and `bin/kamal config`.

## Done-when mapping

| Done when | Proved by |
|---|---|
| Flows work in request and system specs; WebAuthn tested with the gem's `FakeClient` (real verification) in request specs and a virtual authenticator in headless Chrome for the browser side | Phases 3 to 7 |
| `bundle exec rspec`, rubocop, brakeman, bundler-audit pass | Phase 8 verify |
| Secrecy and boundary specs pass | Every phase runs the sweep; Phase 5 adds the `WebAuthn` boundary spec |
| The style guide shows `.notice-page` | Phase 8 |

## Self-review

- **Spec coverage:** D1 to D16 and FR-1 to FR-5 each sit in a phase above (D1 in 2 and 6, D2 and D5 in 3, D3 and D12 in 5, D4 in 3 and 4, D6 in 3 to 5, D7 in 2, D8 in 2 and 8, D9 in 5, D10 in 3, D11 in 1, 3 and 4, D13 in 5 and 7, D14 and D15 in 2, D16 in 1). Stories 1 to 11 map to their phases in the headers. AC-8.2 (signed-in and signed-out identical game pages) is written in Phase 2 against the secrecy sweep.
- **Risks, in order:** (1) the stylesheet total (the limit moves by amendment); (2) the gem's `RelyingParty` methods, read from the 3.5.1 source and proved by the first Phase 5 spec; (3) Kamal and an unset secret (`.kamal/secrets` gets the blank-when-unset line and the deploy spec checks it, since `bin/kamal config` does not resolve secrets); (4) a system spec's reliance on Chrome on CI, which the existing system specs already take; (5) the 24-hour mail cap counts rows, which Phase 3's spec names (AC-6.1).
- **Parts added, one reason each:** `webauthn` (security code that must not be hand-written; Rails has no passkeys yet; the maintainer chose it in #32), `passkey_challenges` (single-use challenges need an atomic delete, and the test environment's cache is a memory store), `sign_in_links` and `sessions` (single use and sign-out need rows). No other gem, no job, no JavaScript library.

## As built

Where the code differs from the plan above, and why:

- **Cancelled ceremonies in the browser specs** use a virtual authenticator with `user_verified: false` (the browser raises `NotAllowedError` at once), not `user_consenting: false`, which stalls in headless Chrome.
- **One system spec file** (`spec/system/passkey_sign_in_spec.rb`) holds the add and sign-in examples; there is no separate `passkey_add_spec.rb`.
- **The `[hidden]` rule** (`base.css`, outside every layer) is new: `.button`'s `display` otherwise kept a hidden passkey button visible. It counts toward the 1,000 byte budget of AC-9.5.
- **The link confirmation page** puts the address in its heading ("Sign in as <address>") and uses a plain "Sign in" button, so a very long address wraps at 360 pixels; the page uses `.notice-page`.
- **Passkey rows on the account page** are plain blocks with a "Remove" button, not list rows, so each is a 44 pixel target.
- **After the implementation review** (Opus, read-only, one round, no blocking findings): the pending-link and challenge cookies are deleted at sign-in and sign-out; the passkey origin must be written as a browser writes it (lower case, no default port); the passkey cap is checked in the inserting transaction; a junk link token never takes the write lock; the passkey button is disabled while a ceremony runs; `CleanName` holds `\u` escapes, not the characters; and tests were added for the ACs the reviewer found thinly covered.
