# Plan: Serve the iOS association file, and offer passkeys to a shell only on an associated instance

**Spec:** `web/docs/specs/242-ios-association-and-passkey-offer/spec.md` (Approved)
**Branch:** `plainprogrammer/serve-the-ios-association-file-and-offer-passkey`
**Working directory for every command:** `web/`

## Global Constraints

- One side only: nothing outside `web/` changes, and nothing under `mobile/` is read or changed. The deliverable is one `web/` pull request.
- Test first on every code step: write the failing spec, run it and see it fail for the stated reason, then write the minimum code.
- No new gem, no JavaScript, no database change.
- A code comment or test description gives the reason itself or points at a document heading in one line, such as `(docs/behavior/native-shells.md, "The association file")`. Never cite a spec number. `spec/docs/doc_pointers_spec.rb` fails on a pointer whose heading does not exist, so Phase 4 creates every heading the earlier phases point at, and the pointers are checked in Phase 4.
- Never run `kamal`, never create or push a tag, never commit a real server address.
- The shared sentence is exactly: `Passkeys work in your browser on this server, not in this app.`
- Commands run from `web/`. "Fast suite" means `bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"`; system specs need Chrome and run in Phase 5.

## Goal

Add one optional setting, `TRUCEBEARER_IOS_APP_ID`. When it is set the instance serves Apple's association file with no session; when it is unset that address is a 404. A native iOS shell is offered passkeys only when the setting is set; every other shell sees one sentence in their place; a browser sees no change.

## Gates

- **Simplicity:** three components: one small module (`NativeAssociation`), one controller (`AppAssociationsController`), and a view change behind one helper (`passkeys_offered?`) plus one partial. No new dependency.
- **Anti-abstraction:** the module is plain functions over the environment, as `SignInSettings` is; the controller copies the path-configuration controller's caching; the shell test is Turbo-Rails' own `hotwire_native_app?` plus one substring check.
- **Integration-first:** the file's shape and address are fixed by tests in Phase 2 before the controller exists; the offer rule is fixed by the module's spec in Phase 1 before any view changes.

---

## Phase 0: Baseline, and the documents first

**Implements:** Story 6 (the documents) | **Satisfies:** AC-6.1, AC-6.2 | **Files:** `README.md`, `docs/behavior/native-shells.md`, `spec/docs/sign_in_note_spec.rb` (step 0.3) | **Interfaces:** headings `"The association file"` and `"Passkeys in a shell"`

- [ ] **0.1** Run the fast suite and record that it passes before any change.

```
bundle exec rspec --exclude-pattern "spec/system/**/*_spec.rb"
```
Expected: `0 failures`. If anything fails, stop and report; do not start on a red baseline.

- [ ] **0.2** After the plan is approved, write it to `docs/specs/242-ios-association-and-passkey-offer/plan.md` and commit the spec and the plan together as the first commit (doc-first).

```
git add docs/specs/242-ios-association-and-passkey-offer
git commit -m "Specify the iOS association file and the shell's passkey offer (#242)"
```

- [ ] **0.3** Write the documents first, so every pointer a code comment makes has a heading to land on and the suite stays green commit by commit. Apply steps 4.1 (the two `native-shells.md` sections and the intro edits) and 4.2 (the README row and paragraph, preceded by its failing check) now; their text is under Phase 4. Run `bundle exec rspec spec/docs`. Expected: `0 failures`. Commit: `git add -A . && git commit -m "Document the association file and the shell's passkey offer (#242)"`.

---

## Phase 1: The setting

**Implements:** FR-1 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4 | **Interfaces:** `NativeAssociation.ios_app_id(env = ENV) -> String | nil` (raises `ArgumentError` on a malformed value); `NativeAssociation.ios_shell?(user_agent) -> bool`; `NativeAssociation.passkeys_offered_to_shell?(user_agent, env = ENV) -> bool`; `NativeAssociation.ios_association(app_id) -> Hash`; constants `IOS_APP_ID`, `FILE_PATH`
**Files:** create `lib/native_association.rb`, `config/initializers/native_association.rb`, `spec/lib/native_association_spec.rb`; modify `config/deploy.yml`, `spec/support/deploy_config.rb`, `spec/support/sign_in_env.rb`, `spec/config/deploy_config_spec.rb`

**Goal:** One module that reads and validates the setting, knows the iOS shell token, and builds the file's contents. `lib/` is autoloaded only after initializers, so (as `SignInSettings` does) an initializer requires it and checks the value at boot.

- [ ] **1.1 Write the failing module spec.** `spec/lib/native_association_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe NativeAssociation do
  let(:good) { "ABCDE12345.app.trucebearer.ios" }
  def env(value) = { "TRUCEBEARER_IOS_APP_ID" => value }

  describe ".ios_app_id" do
    it "is nil when the setting is unset, empty or only whitespace" do
      [ {}, env(""), env("   \n") ].each { |given| expect(described_class.ios_app_id(given)).to be_nil, given.inspect }
    end

    it "returns a team ID and a bundle identifier, with surrounding whitespace removed" do
      expect(described_class.ios_app_id(env(" #{good} "))).to eq(good)
      expect(described_class.ios_app_id(env("0123456789.a-b.c9"))).to eq("0123456789.a-b.c9")
    end

    it "refuses any other value, naming the setting and showing the form" do
      bad = [ "ABCDE12345", "abcde12345.app.x", "ABCDE1234.app.x", "ABCDE123456.app.x", "ABCDE12345.", "ABCDE12345..x",
              "ABCDE12345.app.", "ABCDE12345.app x", "\"#{good}\"", "'#{good}'", "ABCDE12345.app_x", "ABCDE12345.#{good}\n#{good}" ]
      bad.each do |value|
        expect { described_class.ios_app_id(env(value)) }
          .to raise_error(ArgumentError, /TRUCEBEARER_IOS_APP_ID.*ABCDE12345\.app\.trucebearer\.ios/), value.inspect
      end
    end
  end

  describe ".ios_shell?" do
    it "is true only for an agent that carries the Hotwire Native iOS token" do
      expect(described_class.ios_shell?(NativeAgents::IOS)).to be(true)
      [ NativeAgents::ANDROID, NativeAgents::LEGACY, NativeAgents::CHROME, "Hotwire Native", "Turbo Native", "", nil ].each do |agent|
        expect(described_class.ios_shell?(agent)).to be(false), agent.inspect
      end
    end
  end

  describe ".passkeys_offered_to_shell?" do
    it "is true for an iOS shell exactly when the setting is set" do
      expect(described_class.passkeys_offered_to_shell?(NativeAgents::IOS, env(good))).to be(true)
      expect(described_class.passkeys_offered_to_shell?(NativeAgents::IOS, env(""))).to be(false)
      expect(described_class.passkeys_offered_to_shell?(NativeAgents::IOS, {})).to be(false)
    end

    it "is false for every other shell, whatever the setting" do
      [ NativeAgents::ANDROID, NativeAgents::LEGACY, "Hotwire Native" ].each do |agent|
        expect(described_class.passkeys_offered_to_shell?(agent, env(good))).to be(false), agent
      end
    end
  end

  describe ".ios_association" do
    it "names the app for passkeys and for every link, and nothing else" do
      expect(described_class.ios_association(good)).to eq(
        "applinks" => { "details" => [ { "appIDs" => [ good ], "components" => [ { "/" => "*" } ] } ] },
        "webcredentials" => { "apps" => [ good ] }
      )
    end
  end

  describe "the boot check" do
    it "stops the app on a malformed value, and passes on a good or an unset one" do
      initializer = Rails.root.join("config/initializers/native_association.rb")

      with_env("TRUCEBEARER_IOS_APP_ID" => "nope") do
        expect { load initializer }.to raise_error(ArgumentError, /TRUCEBEARER_IOS_APP_ID/)
      end
      with_env("TRUCEBEARER_IOS_APP_ID" => good) { expect { load initializer }.not_to raise_error }
      with_env({}) { expect { load initializer }.not_to raise_error }
    end
  end
end
```

- [ ] **1.2 Run it and see it fail.**

```
bundle exec rspec spec/lib/native_association_spec.rb
```
Expected: fails with `uninitialized constant NativeAssociation`.

- [ ] **1.3 Add the setting to the spec helpers** so a developer's exported shell cannot change an example. In `spec/support/sign_in_env.rb`, add `TRUCEBEARER_IOS_APP_ID` to `VARIABLES` (and update its header comment to say it also covers the native app setting):

```ruby
  VARIABLES = %w[
    TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM TRUCEBEARER_SMTP_PORT TRUCEBEARER_SMTP_USERNAME
    TRUCEBEARER_SMTP_PASSWORD TRUCEBEARER_PASSKEY_ORIGIN TRUCEBEARER_HOST TRUCEBEARER_IOS_APP_ID
  ].freeze
```
In `spec/support/deploy_config.rb`, add `TRUCEBEARER_IOS_APP_ID` to `VARIABLES`:

```ruby
  VARIABLES = %w[ TRUCEBEARER_HOST TRUCEBEARER_CABLE_ORIGINS TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON
                  TRUCEBEARER_OPERATOR_CONTACT TRUCEBEARER_SOURCE_URL TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM
                  TRUCEBEARER_SMTP_PORT TRUCEBEARER_SMTP_USERNAME TRUCEBEARER_PASSKEY_ORIGIN TRUCEBEARER_IOS_APP_ID
                  TRUCEBEARER_SMTP_PASSWORD ].freeze
```

- [ ] **1.4 Write the module.** `lib/native_association.rb`:

```ruby
# The native app an instance vouches for, and the one rule for who is offered passkeys
# (docs/behavior/native-shells.md, "The association file"). Every method takes the environment as an argument, so a spec
# can give it any value without touching ENV.
module NativeAssociation
  IOS_APP_ID = "TRUCEBEARER_IOS_APP_ID".freeze
  FILE_PATH = "/.well-known/apple-app-site-association".freeze
  # The token a Hotwire Native iOS shell puts in its user agent. Turbo Native's older marker alone does not name a platform.
  IOS_TOKEN = "Hotwire Native iOS".freeze
  # A team ID (ten upper-case letters or digits), a dot, and a bundle identifier of letters, digits, hyphens and dots, no empty part.
  IOS_APP_ID_FORM = /\A[A-Z0-9]{10}\.[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\z/

  # The app the instance names, nil when it names none. A value that is not in the form stops the app, as a malformed
  # TRUCEBEARER_PASSKEY_ORIGIN does.
  def self.ios_app_id(env = ENV)
    raw = env[IOS_APP_ID].to_s.strip.presence
    return unless raw
    raise ArgumentError, "#{IOS_APP_ID} must be a team ID and a bundle identifier, such as ABCDE12345.app.trucebearer.ios, not #{raw.inspect}" unless raw.match?(IOS_APP_ID_FORM)

    raw
  end

  def self.ios_shell?(user_agent) = user_agent.to_s.include?(IOS_TOKEN)

  # Today only iOS has a setting, so no other platform's shell is ever offered passkeys. A platform that gains a setting is added here.
  def self.passkeys_offered_to_shell?(user_agent, env = ENV) = ios_shell?(user_agent) && ios_app_id(env).present?

  # Apple's association file: the app is named for passkeys (webcredentials) and for links on every page (applinks), never a list of pages.
  def self.ios_association(app_id)
    {
      "applinks" => { "details" => [ { "appIDs" => [ app_id ], "components" => [ { "/" => "*" } ] } ] },
      "webcredentials" => { "apps" => [ app_id ] }
    }
  end
end
```
`config/initializers/native_association.rb`:

```ruby
# The native app setting is checked once, at boot. lib/ is autoloaded only after the initializers have run, so the file is required here,
# the way config/initializers/sign_in_settings.rb requires its own.
require_relative "../../lib/native_association"

# A malformed value stops the app with a clear message rather than serving a file Apple would refuse.
NativeAssociation.ios_app_id
```

- [ ] **1.5 Run the module spec and see it pass.**

```
bundle exec rspec spec/lib/native_association_spec.rb
```
Expected: `0 failures`.

- [ ] **1.6 Write the failing deploy-config spec.** In `spec/config/deploy_config_spec.rb`, add after the "sign-in mail settings" describe:

```ruby
  describe "the native app setting" do
    it "passes TRUCEBEARER_IOS_APP_ID as a clear value, squished, and never as a secret" do
      set = DeployConfig.load(deploy_env.merge("TRUCEBEARER_IOS_APP_ID" => "  ABCDE12345.app.trucebearer.ios \n"))

      expect(set.dig("env", "clear", "TRUCEBEARER_IOS_APP_ID")).to eq("ABCDE12345.app.trucebearer.ios")
      expect(set.dig("env", "secret")).not_to include("TRUCEBEARER_IOS_APP_ID")
    end

    it "renders an empty string when unset, which the app treats as naming no app" do
      expect(deploy.dig("env", "clear", "TRUCEBEARER_IOS_APP_ID")).to eq("")
    end
  end
```
Run `bundle exec rspec spec/config/deploy_config_spec.rb -e "native app setting"`. Expected: fails (`expected: ""` against `nil`).

- [ ] **1.7 Add the line to `config/deploy.yml`**, after the `TRUCEBEARER_PASSKEY_ORIGIN` line:

```yaml
    # The native app this instance vouches for (docs/behavior/native-shells.md, "The association file"): a team ID and a bundle
    # identifier, such as ABCDE12345.app.trucebearer.ios. Optional, and not a secret; unset means no app is named.
    TRUCEBEARER_IOS_APP_ID: <%= ENV["TRUCEBEARER_IOS_APP_ID"].to_s.split.join(" ").to_json %>
```

- [ ] **1.8 Run and see it pass,** plus the neighbouring deploy checks.

```
bundle exec rspec spec/config/deploy_config_spec.rb spec/docs/self_host_note_spec.rb
```
Expected: `0 failures` (`self_host_note_spec` passes because step 0.3 put the variable in the README table).

- [ ] **1.9 Commit.** `git add lib config spec && git commit -m "Add the TRUCEBEARER_IOS_APP_ID setting (#242)"`

---

## Phase 2: The association file

**Implements:** FR-2 | **Satisfies:** AC-2.1, AC-2.2, AC-2.3, AC-2.4, AC-2.5, AC-2.6, AC-2.7, AC-2.8, AC-2.9, AC-2.10 | **Interfaces:** `GET /.well-known/apple-app-site-association` (and HEAD); route name `apple_app_site_association`; `AppAssociationsController#show`
**Files:** create `app/controllers/app_associations_controller.rb`, `spec/requests/app_association_spec.rb`; modify `config/routes.rb`, `spec/support/native_pages.rb`, `spec/support/secrecy_routes.rb`, `spec/config/production_config_spec.rb`

**Goal:** The address answers the file as JSON with no session when the setting is set, and an ordinary 404 otherwise. The controller does not inherit `ApplicationController` (as the path-configuration controller does), so it turns no browser away, reads no cookie and sets none. The 404 is a `RoutingError`, so the body is the one an unknown path gets.

- [ ] **2.1 Write the failing request spec.** `spec/requests/app_association_spec.rb`:

```ruby
require "rails_helper"

# The association file Apple's servers fetch (docs/behavior/native-shells.md, "The association file").
RSpec.describe "The iOS association file", type: :request do
  let(:app_id) { "ABCDE12345.app.trucebearer.ios" }
  let(:address) { "/.well-known/apple-app-site-association" }

  # With detailed exceptions the test app draws a debug page; without them it draws the public 404, which is what a person gets.
  around do |example|
    original = Rails.application.env_config["action_dispatch.show_detailed_exceptions"]
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = false
    example.run
  ensure
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = original
  end

  def named(value = app_id, &block) = with_env({ "TRUCEBEARER_IOS_APP_ID" => value }, &block)
  def unknown_body = (get("/.well-known/nothing-here") && response.body)

  context "with the setting set" do
    it "answers 200 JSON that names the app for passkeys and for every page" do
      named { get address }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
      expect(response.parsed_body).to eq(
        "applinks" => { "details" => [ { "appIDs" => [ app_id ], "components" => [ { "/" => "*" } ] } ] },
        "webcredentials" => { "apps" => [ app_id ] }
      )
      expect(response).not_to be_redirect
    end

    it "is the same for every client, and sets and deletes no cookie" do
      named do
        get address
        plain = response.body
        expect(response.headers["Set-Cookie"]).to be_nil

        member, = sign_in_session(make_account)
        hosted = create_game.session
        forged = open_session.tap { |session| session.cookies["account_session"] = "forged" }
        clients = [ [ member, {} ], [ hosted, {} ], [ forged, {} ], [ open_session, { "User-Agent" => nil } ],
                    [ open_session, { "User-Agent" => NativeAgents::OLD_CHROME } ], [ open_session, { "User-Agent" => NativeAgents::IOS } ] ]
        clients.each do |session, headers|
          session.get address, headers: headers
          expect(session.response).to have_http_status(:ok), headers.inspect
          expect(session.response.body).to eq(plain), headers.inspect
          expect(session.response.headers["Set-Cookie"]).to be_nil, headers.inspect
        end
      end
    end

    it "caches for five minutes, with a weak tag, and answers a matching tag with 304" do
      named do
        get address
        expect(response.headers["Cache-Control"]).to eq("max-age=300, public")
        tag = response.headers["ETag"]
        expect(tag).to start_with("W/")

        get address, headers: { "If-None-Match" => tag }
        expect(response).to have_http_status(:not_modified)
        expect(response.body).to be_empty
      end
    end

    it "answers HEAD like GET without a body, and every other method with 404" do
      named do
        get address
        headers = response.headers.slice("Content-Type", "Cache-Control", "ETag")

        head address
        expect(response).to have_http_status(:ok)
        expect(response.body).to be_empty
        expect(response.headers.slice("Content-Type", "Cache-Control", "ETag")).to eq(headers)

        %i[post put patch delete].each do |verb|
          public_send(verb, address)
          expect(response).to have_http_status(:not_found), verb.to_s
        end
      end
    end

    it "answers only the one address: no suffix, no trailing slash, no other well-known address" do
      named do
        [ "#{address}.json", "#{address}/", "/apple-app-site-association", "/.well-known/assetlinks.json", "/.well-known/security.txt" ].each do |other|
          get other
          expect(response).to have_http_status(:not_found), other
        end
      end
    end
  end

  context "with the setting unset" do
    it "answers 404 with the body an unknown address gets, and no cookie" do
      [ nil, "", "   " ].each do |value|
        with_env(value.nil? ? {} : { "TRUCEBEARER_IOS_APP_ID" => value }) do
          get address
          missing = response
          expect(missing).to have_http_status(:not_found), value.inspect
          expect(missing.headers["Set-Cookie"]).to be_nil
          expect(missing.body).to eq(unknown_body), value.inspect
        end
      end
    end
  end
end
```

- [ ] **2.2 Run it and see it fail.** `bundle exec rspec spec/requests/app_association_spec.rb`. Expected: every "set" example fails with `404` where `200` is expected (the route does not exist). Also write the first production example of step 2.8 now; it fails with 404 as well.

- [ ] **2.3 Add the route.** In `config/routes.rb`, after the `native/path-configuration/v1.json` route:

```ruby
  # The file that lets a native app use this instance's passkeys and open its links, served only when the instance names an app
  # (docs/behavior/native-shells.md, "The association file"). The literal address, no format suffix, as Apple requires.
  get ".well-known/apple-app-site-association" => "app_associations#show", as: :apple_app_site_association, format: false
```

- [ ] **2.4 Write the controller.** `app/controllers/app_associations_controller.rb`:

```ruby
# The association file for the one iOS app the instance names. Like the navigation rules, it does not inherit ApplicationController, so
# it turns no browser away, reads no cookie and sets none: Apple's servers fetch it with no session
# (docs/behavior/native-shells.md, "The association file").
class AppAssociationsController < ActionController::Base
  # An instance that names no app has no such file, and the address is an ordinary 404: a RoutingError draws the page an unknown path gets.
  # The router strips a trailing slash before the action runs, so the address as the client sent it is checked here.
  def show
    app_id = NativeAssociation.ios_app_id
    raise ActionController::RoutingError, "Not Found" unless app_id && request.original_fullpath.split("?", 2).first == NativeAssociation::FILE_PATH

    body = JSON.generate(NativeAssociation.ios_association(app_id))
    # `fresh_when` is not used: its etaggers read the flash, which loads the session and can set a cookie on a public response.
    expires_in 5.minutes, public: true
    response.weak_etag = body
    request.fresh?(response) ? head(:not_modified) : render(json: body)
  end
end
```

- [ ] **2.5 Run the request spec and see it pass.** `bundle exec rspec spec/requests/app_association_spec.rb`. Expected: `0 failures`.

- [ ] **2.6 Write the failing route-table checks.** Run first, without editing the tables: `bundle exec rspec spec/requests/native_rules_routes_spec.rb spec/requests/order_secrecy_spec.rb`. Expected: both fail, naming `GET /.well-known/apple-app-site-association` as an unclassified route (AC-2.9's "the suite fails if it is not").

- [ ] **2.7 Classify the route.** In `spec/support/native_pages.rb`, add `"GET /.well-known/apple-app-site-association" => :not_a_page,` after the `/native/path-configuration/v1.json` entry. In `spec/support/secrecy_routes.rb`, add after that route's entry:

```ruby
    "GET /.well-known/apple-app-site-association" => { shows: :none, revealed: :none, sweep: ->(_c) { "/.well-known/apple-app-site-association" }, why: "the association file for the native app an instance names: one document, the same for every viewer, no cookie read or set, no game data; a 404 when no app is named" },
```
In `spec/requests/native_rules_routes_spec.rb` line 47 (and the title of the example at line 46, which names the four routes), add `/.well-known/apple-app-site-association` to the `%w[...]` list of paths asserted `:not_a_page`.

- [ ] **2.8 Write the production checks** (AC-2.10). Write the first example below at step 2.2, with the request spec, and see it fail with a 404 there; the second is a guard that passes at once. In `spec/config/production_config_spec.rb`, inside `describe "with the SSL middleware that force_ssl adds"`, add:

```ruby
    it "answers the association file over https with no redirect, which Apple's fetch needs" do
      with_env("TRUCEBEARER_IOS_APP_ID" => "ABCDE12345.app.trucebearer.ios") do
        response = Rack::MockRequest.new(ActionDispatch::SSL.new(Rails.application))
                                    .get("https://www.example.com/.well-known/apple-app-site-association", "REMOTE_ADDR" => "203.0.113.7")

        expect(response.status).to eq(200)
        expect(response.headers["location"]).to be_nil
      end
    end
```
Add above it, in the live-lines examples, one that pins the exemptions to the health check alone, so the file is held to the host check with the instance's own host (which is what Apple sends):

```ruby
  it "exempts nothing but the health check from the https redirect and the host check, so the association file is served on the instance's own host" do
    expect(live_lines.scan(%r{request\.path == "([^"]+)"})).to eq([ [ "/up" ], [ "/up" ] ])
  end
```

- [ ] **2.9 Run the checks.** `bundle exec rspec spec/requests/native_rules_routes_spec.rb spec/requests/order_secrecy_spec.rb spec/config/production_config_spec.rb spec/requests/app_association_spec.rb`. Expected: `0 failures`.

- [ ] **2.10 Commit.** `git add app config spec && git commit -m "Serve the iOS association file when the instance names an app (#242)"`

---

## Phase 3: The passkey offer in a shell

**Implements:** FR-3, FR-4 | **Satisfies:** AC-3.1, AC-3.2, AC-3.3, AC-4.1, AC-4.2, AC-4.3, AC-4.4, AC-4.5, AC-4.6, AC-4.7, AC-4.8, AC-4.9, AC-5.1, AC-5.2 | **Interfaces:** `passkeys_offered?` (controller method and view helper, in `Authentication`); partial `passkeys/_elsewhere`
**Files:** create `app/views/passkeys/_elsewhere.html.erb`, `spec/requests/passkey_offer_in_shell_spec.rb`; modify `app/controllers/concerns/authentication.rb`, `app/views/sign_ins/show.html.erb`, `app/views/passkeys/new.html.erb`, `app/views/accounts/show.html.erb`, `spec/requests/native_header_spec.rb`

**Goal:** One rule, `passkeys_offered?`, decides all three pages and the post-sign-up landing: a browser is always offered passkeys; a shell only when `NativeAssociation` says so. Where it is false each page shows the shared sentence in place of the passkey control.

- [ ] **3.1 Write the failing request spec.** `spec/requests/passkey_offer_in_shell_spec.rb`:

```ruby
require "rails_helper"

# Who is offered passkeys, and what a shell not offered them sees instead (docs/behavior/native-shells.md, "Passkeys in a shell").
RSpec.describe "The passkey offer in a native shell", type: :request do
  let(:app_id) { "ABCDE12345.app.trucebearer.ios" }
  let(:sentence) { "Passkeys work in your browser on this server, not in this app." }
  let(:account) { make_account }

  def native(agent) = { "User-Agent" => agent }
  def page(session = self) = Nokogiri::HTML5(session.response.body)
  def sentences(doc) = doc.at_css("main").text.scan(sentence).size
  # A passkey control: the passkey controller's element, or the address of a passkey ceremony.
  def control?(doc) = doc.css("[data-controller~=passkey], [data-passkey-target]").any? || doc.to_html.match?(%r{/sign-in/passkey|/account/passkeys(?:/options)?"})
  # The sign-in page as a signed-out client sees it, and the add and account pages as the signed-in account sees them.
  def pages_for(agent, member = sign_in_session(account).first)
    get "/sign-in", headers: native(agent)
    sign_in = page
    member.get "/account/passkeys/new", headers: native(agent)
    add = page(member)
    member.get "/account", headers: native(agent)
    { sign_in: sign_in, add: add, account: page(member) }
  end
  def named(&block) = with_env({ "TRUCEBEARER_IOS_APP_ID" => app_id }, &block)
  def unnamed(&block) = with_env({}, &block)

  context "an iOS shell on an instance that names an app" do
    it "is offered passkeys on all three pages and sees no sentence" do
      named do
        pages = pages_for(NativeAgents::IOS)

        expect(control?(pages[:sign_in])).to be(true)
        expect(pages[:add].text).to include("Add a passkey on this device")
        expect(pages[:add].css("[data-controller~=passkey]")).not_to be_empty
        expect(pages[:account].css("a[href='/account/passkeys/new']").map(&:text)).to include("Add a passkey")
        pages.each_value { |doc| expect(sentences(doc)).to eq(0) }
      end
    end
  end

  context "an iOS shell on an instance that names no app" do
    it "sees the sentence once, in place of the control, on the sign-in page, before the email form" do
      unnamed do
        get "/sign-in", headers: native(NativeAgents::IOS)

        expect(control?(page)).to be(false)
        expect(sentences(page)).to eq(1)
        intro = response.body.index("we email you a link.")
        expect(intro).to be < response.body.index(sentence)
        expect(response.body.index(sentence)).to be < response.body.index('action="/sign-in/email"')
        expect(page.at_css("form[action='/sign-in/email']")).to be_present
      end
    end

    it "sees the sentence and Not now on the add page, and no control and no claim that a passkey can be made" do
      unnamed do
        doc = pages_for(NativeAgents::IOS)[:add]

        expect(control?(doc)).to be(false)
        expect(sentences(doc)).to eq(1)
        expect(doc.at_css("h1").text).to eq("Add a passkey")
        expect(doc.text).not_to include("This browser can't make a passkey")
        expect(doc.text).not_to include("stays on this device")
        expect(doc.at_css("main a[href='/']").text).to eq("Not now")
      end
    end

    it "lists the account's passkeys with Remove, drops the Add link and shows the sentence once" do
      unnamed do
        member, = sign_in_session(account)
        register_passkey(member)
        _options, again = passkey_attestation(member, client: fake_client) # a second authenticator, as passkey_registration_spec does
        post_passkey(member, again)
        expect(account.passkeys.count).to eq(2)
        doc = pages_for(NativeAgents::IOS, member)[:account]

        expect(doc.css("a[href^='/account/passkeys/'][href$='/remove']").size).to eq(2)
        expect(doc.css("a[href='/account/passkeys/new']")).to be_empty
        expect(sentences(doc)).to eq(1)
      end
    end

    it "keeps the no-passkey line and shows the sentence once when the account has none" do
      unnamed do
        doc = pages_for(NativeAgents::IOS)[:account]

        expect(doc.text).to include("No passkey yet. You can always sign in with an emailed link.")
        expect(doc.css("a[href='/account/passkeys/new']")).to be_empty
        expect(sentences(doc)).to eq(1)
      end
    end

    it "signs in with the emailed code as a browser does, and lands a new account on the home page" do
      unnamed do
        ActionMailer::Base.deliveries.clear
        with_mail_on do
          post "/sign-in/email", params: { email: "new@example.org" }, headers: native(NativeAgents::IOS)
          code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
          post "/sign-in/code", params: { sign_in_code: code }, headers: native(NativeAgents::IOS)
        end

        expect(response).to redirect_to("/")
        get "/account", headers: native(NativeAgents::IOS)
        expect(response).to have_http_status(:ok)
      end
    end
  end

  it "lands a new account on the add-a-passkey page in an iOS shell when the instance names an app, as it does for a browser" do
    # with_env unsets every setting it is not given, so mail and the app setting go in one call.
    settings = { "TRUCEBEARER_IOS_APP_ID" => app_id, "TRUCEBEARER_SMTP_ADDRESS" => "smtp.example.org",
                 "TRUCEBEARER_MAIL_FROM" => "play@example.org", "TRUCEBEARER_HOST" => "play.example.org" }
    with_env(settings) do
      [ NativeAgents::IOS, NativeAgents::CHROME ].each_with_index do |agent, index|
        phone = open_session
        ActionMailer::Base.deliveries.clear
        phone.post "/sign-in/email", params: { email: "new#{index}@example.org" }, headers: native(agent)
        code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
        phone.post "/sign-in/code", params: { sign_in_code: code }, headers: native(agent)

        expect(phone.response.location).to end_with("/account/passkeys/new"), agent
      end
    end
  end

  it "still sends a new account in a shell that is not offered passkeys to a stored return path first" do
    claim_path = "/games/abcdefghijkl/host-link?token=#{'a' * 32}"
    unnamed do
      phone = open_session.tap { |session| session.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", claim_path) }
      _row, token, _code = SignInLink.issue!("return@example.org")
      phone.get "/sign-in/link", params: { token: token }, headers: native(NativeAgents::IOS)
      phone.post "/sign-in/link", params: { token: token }, headers: native(NativeAgents::IOS)

      expect(phone.response.location).to end_with(claim_path)
    end
  end

  context "a shell that is not an iOS shell" do
    [ [ "Android", NativeAgents::ANDROID ], [ "a Turbo Native iOS-only agent", NativeAgents::LEGACY ],
      [ "a marker with no platform", "Mozilla/5.0 Hotwire Native" ] ].each do |name, agent|
      it "sees the sentence on all three pages for #{name}, whatever the setting" do
        [ method(:named), method(:unnamed) ].each do |setting|
          setting.call do
            pages = pages_for(agent)

            pages.each_value do |doc|
              expect(control?(doc)).to be(false)
              expect(sentences(doc)).to eq(1)
            end
            expect(pages[:account].css("a[href='/account/passkeys/new']")).to be_empty
          end
        end
      end
    end
  end

  def normalize(doc)
    doc.css("input[name=authenticity_token], meta[name=csrf-token], meta[name=csp-nonce]").each(&:remove)
    doc.to_html.gsub(/\s+/, " ")
  end

  context "a browser" do
    let(:safari) { "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Mobile/15E148 Safari/604.1" }

    it "sees the same three pages with the setting set and unset, apart from per-request values, and never the sentence" do
      [ NativeAgents::CHROME, safari, nil ].each do |agent|
        member, = sign_in_session(account)
        set = named { pages_for(agent, member) }
        unset = unnamed { pages_for(agent, member) }

        set.each do |key, doc|
          expect(normalize(doc)).to eq(normalize(unset[key])), "#{agent.inspect} #{key}"
          expect(sentences(doc)).to eq(0)
          expect(sentences(unset[key])).to eq(0)
        end
      end
    end
  end

  it "leaves the passkey endpoints as they are for a shell on an instance that names no app" do
    unnamed do
      member, = sign_in_session(account)
      [ NativeAgents::IOS, NativeAgents::CHROME ].each do |agent|
        post "/sign-in/passkey/options", as: :json, headers: native(agent)
        expect(response).to have_http_status(:ok), agent
        expect(response.parsed_body["rpId"]).to eq("www.example.com"), agent

        member.post "/account/passkeys/options", as: :json, headers: native(agent)
        expect(member.response).to have_http_status(:ok), agent
        expect(member.response.parsed_body["challenge"]).to be_present, agent
      end
    end
  end
end
```
`register_passkey(session)`, `passkey_attestation(session, client: fake_client)` and `post_passkey(session, attestation)` are the existing request-spec helpers (`spec/support/fake_authenticator.rb`), used as `passkey_registration_spec.rb` uses them; `encrypted_cookie_value` is the one `sign_in_return_spec.rb` uses to craft the return cookie.

- [ ] **3.2 Run it and see it fail.** `bundle exec rspec spec/requests/passkey_offer_in_shell_spec.rb`. Expected: the "names no app" and "not an iOS shell" examples fail because the pages still hold the passkey control and no sentence; the "names an app" and browser examples pass.

- [ ] **3.3 Add the rule.** In `app/controllers/concerns/authentication.rb`, extend `included` and add the method and the landing change:

```ruby
  included do
    before_action :resume_session
    helper_method :signed_in?, :passkeys_offered?
  end
```
```ruby
  # A browser is always offered passkeys. A native shell is offered them only on an instance that names an app for its platform,
  # because a web view hands passkeys only to an app its site is associated with (docs/behavior/native-shells.md, "Passkeys in a shell").
  def passkeys_offered? = !hotwire_native_app? || NativeAssociation.passkeys_offered_to_shell?(request.user_agent)
```
and replace `landing_path`:

```ruby
  # Where a successful sign-in lands: the stored return path once (docs/behavior/access.md, "Accounts and signing in"), for an account made
  # just now "Add a passkey" where passkeys are offered, otherwise the home page.
  def landing_path(account_made) = take_return || (account_made && passkeys_offered? ? new_account_passkey_path : root_path)
```

- [ ] **3.4 Add the partial.** `app/views/passkeys/_elsewhere.html.erb`:

```erb
<p>Passkeys work in your browser on this server, not in this app.</p>
```

- [ ] **3.5 Sign-in page.** In `app/views/sign_ins/show.html.erb`, replace the passkey block (the comment line through its closing `</div>`) with:

```erb
  <% if passkeys_offered? %>
    <%# The passkey button stays hidden until the controller finds the browser can do passkeys; the email form below always works. %>
    <div class="stack" data-controller="passkey" data-passkey-kind-value="authenticate"
         data-passkey-options-url-value="<%= sign_in_passkey_options_path %>" data-passkey-url-value="<%= sign_in_passkey_path %>">
      <button type="button" class="button" hidden data-passkey-target="button" data-action="passkey#run">Sign in with a passkey</button>
      <p role="status" data-passkey-target="message"></p>
    </div>
  <% else %>
    <%# A shell on an instance that names no app cannot use passkeys, so it is told where they work instead of being given a button that fails. %>
    <%= render "passkeys/elsewhere" %>
  <% end %>
```

- [ ] **3.6 Add-a-passkey page.** Replace the whole body of `app/views/passkeys/new.html.erb` (keeping its two `content_for` lines) with:

```erb
<% if passkeys_offered? %>
<div class="stack" data-controller="passkey" data-passkey-kind-value="register"
     data-passkey-options-url-value="<%= account_passkey_options_path %>" data-passkey-url-value="<%= account_passkeys_path %>">
  <h1>Add a passkey</h1>
  <p>A passkey signs you in with your fingerprint, face or screen lock, with no email to wait for. It stays on this device, or syncs through your phone's account.</p>
  <%# Hidden until the controller finds the browser can make one; without scripts the sentence below shows instead. %>
  <button type="button" class="button" hidden data-passkey-target="button" data-action="passkey#run">Add a passkey on this device</button>
  <p data-passkey-target="unsupported">This browser can't make a passkey. You can still sign in by email.</p>
  <p role="status" data-passkey-target="message"></p>
  <%= link_to "Not now", root_path, class: "button button--secondary" %>
</div>
<% else %>
<div class="stack">
  <h1>Add a passkey</h1>
  <%= render "passkeys/elsewhere" %>
  <%= link_to "Not now", root_path, class: "button button--secondary" %>
</div>
<% end %>
```

- [ ] **3.7 Account page.** In `app/views/accounts/show.html.erb`, replace the single line `<%= link_to "Add a passkey", new_account_passkey_path, class: "button button--secondary" %>` with:

```erb
    <% if passkeys_offered? %>
      <%= link_to "Add a passkey", new_account_passkey_path, class: "button button--secondary" %>
    <% else %>
      <%= render "passkeys/elsewhere" %>
    <% end %>
```

- [ ] **3.8 Run the new spec and see it pass.** `bundle exec rspec spec/requests/passkey_offer_in_shell_spec.rb`. Expected: `0 failures`.

- [ ] **3.9 Run the existing shell/browser specs and see the known one fail.** `bundle exec rspec spec/requests/native_header_spec.rb spec/requests/account_name_spec.rb spec/requests/passkey_registration_spec.rb spec/requests/sign_in_code_spec.rb spec/requests/sign_in_link_spec.rb spec/requests/sign_in_return_spec.rb`. Expected: only `native_header_spec.rb`'s "native equals browser" examples for `/sign-in` and `/account` fail (an iOS shell on an instance naming no app now differs by the sentence); everything else passes. If anything else fails, stop and report it.

- [ ] **3.10 Update the equality spec.** In `spec/requests/native_header_spec.rb`, change the `describe "native equals browser, minus the header and the home row"` so its examples run on an instance that names an app, where the shell's pages differ from a browser's only by the header and the home row:

```ruby
  describe "native equals browser, minus the header and the home row, on an instance that names the app" do
    # Where an instance names no app, a shell is shown one sentence in place of each passkey control (passkey_offer_in_shell_spec).
    around { |example| with_env({ "TRUCEBEARER_IOS_APP_ID" => "ABCDE12345.app.trucebearer.ios" }) { example.run } }
```
(the existing `def strip`, `paths` and examples stay inside, unchanged).

- [ ] **3.11 Run the full set from 3.9 again.** Expected: `0 failures`.

- [ ] **3.12 Commit.** `git add app spec && git commit -m "Offer passkeys to a shell only on an instance that names its app (#242)"`

---

## Phase 4: Documents, and retiring the spec

**Implements:** Story 6 (the rest) | **Satisfies:** AC-6.3, AC-6.4 (AC-6.1 and AC-6.2 are delivered at step 0.3) | **Interfaces:** headings `"The association file"` and `"Passkeys in a shell"` in `docs/behavior/native-shells.md`
**Files:** modify `docs/behavior/access.md`, `docs/design-system.md`, `docs/README.md`, `CHANGELOG.md`; delete `docs/specs/242-ios-association-and-passkey-offer/`

**Goal:** The rule is written once, as present-tense facts, in `native-shells.md`; the README says what the setting does for an operator; the three documents that said a shell equals a browser say what changed; the spec and plan are deleted in this same pull request.

- [ ] **4.1 `docs/behavior/native-shells.md`** (applied at step 0.3). Change the opening paragraph's second sentence to: `A shell is a thin wrapper around the app's own pages (...), so this document is the one thing the app offers it beyond pages, with the association file and the passkey offer below. A shell never needs the rules.` Change the "An instance without it" section's last sentences to end: `...and the app asks nothing of it: no shell version, no header. The shell works against any instance at any release, so nothing the app serves here is required. Besides the layout's header, the app reads a shell's user agent for the passkey offer ("Passkeys in a shell").` In "Keeping the rules in step with the routes", add the association file to the list of routes that are not pages (the health check, the manifest, this document, the style guide). Then append, before "Keeping the rules in step with the routes":

```markdown
## The association file

`GET /.well-known/apple-app-site-association` answers the association file for the one iOS app the instance names, to any client, with no session. An instance names its app in `TRUCEBEARER_IOS_APP_ID` (not a secret, optional): a team ID and a bundle identifier, such as `ABCDE12345.app.trucebearer.ios`. A value in any other form stops the app at start, as a malformed `TRUCEBEARER_PASSKEY_ORIGIN` does. The decision behind it is in `docs/architecture.md`, "The boundary between the app and the native shells", "Association with an instance".

- **The shape** is Apple's: `webcredentials.apps` holds the app, and `applinks.details` holds one entry whose `appIDs` holds the app and whose `components` is `[{ "/": "*" }]`, so the app opens every page of the instance and no list of pages exists to keep in step. Nothing else is in the file. It is served as `application/json`, because Apple's documentation names no type and that is the one every client reads.
- **Apple's rules for the address** are that it is the literal `/.well-known/apple-app-site-association` over HTTPS with a valid certificate, with no redirect and no file extension. The route has no format suffix, a trailing slash and every other `/.well-known/` path answer 404, and production exempts only the health check from the https redirect and the host check, so Apple's fetch reaches the file on the instance's own host.
- **The same bytes for every client.** The controller does not inherit `ApplicationController`, so it turns no browser away and reads and sets no cookie. A signed-in account, a seat cookie, a forged cookie, an old browser and no user agent get the same body. HEAD answers like GET without a body; every other method is 404.
- **Caching** is as for the rules: `Cache-Control: public, max-age=300`, a weak `ETag` and 304 on a match, with no `fresh_when` for the same reason. Apple's servers fetch the file when an app is installed and about weekly afterwards, so a change to the setting reaches phones within about a week.
- **With the setting unset, empty or only whitespace** the address is an ordinary 404, with the page an unknown path gets, and nothing else about the instance changes.
- **The route is classified as not a page and as showing nothing** in `spec/support/native_pages.rb` and `spec/support/secrecy_routes.rb`.

## Passkeys in a shell

A web view hands passkeys only to an app its site is associated with, so a shell is offered passkeys only on an instance that names an app for its platform. A request is a shell's when its user agent carries Hotwire Native's marker (`hotwire_native_app?`); it is an iOS shell when it also carries `Hotwire Native iOS`. A browser, and a request with no user agent, is always offered passkeys and sees no change.

- **One rule for three pages.** An iOS shell is offered passkeys exactly when `TRUCEBEARER_IOS_APP_ID` is set. Every other shell (Android, a marker with no platform, the older `Turbo Native iOS` alone) is never offered them, because no other platform has a setting yet; the Android shell's setting and file are settled when it is built (`docs/architecture.md`, "The boundary between the app and the native shells").
- **What a shell not offered passkeys sees** is one sentence, "Passkeys work in your browser on this server, not in this app.", in place of the passkey control. On the sign-in page it follows the introduction and comes before the email form. On the add-a-passkey page it replaces the control and the line about browsers that cannot make a passkey, the page keeps its heading and "Not now", and no introduction promises a passkey here. On the account page it replaces the "Add a passkey" link in the Passkeys section, and the passkeys the account already has stay listed with their "Remove" links, because removing one is a plain form and works in a shell.
- **Signing in still works.** The emailed link and the typed code sign in as in a browser. A new account made in a shell that is not offered passkeys lands on the home page, not on the add-a-passkey page; where passkeys are offered it lands there as a browser does. A stored return path wins in both cases.
- **The passkey endpoints do not change.** The app hides the offer and never blocks a ceremony, so a client that posts to them behaves as a browser does.
- **A shell's pages equal a browser's** apart from the header and the home row (`docs/design-system.md`, "Stylesheet rules", the frame inside a native shell), and, on an instance that names no app for the shell's platform, this sentence.
```

- [ ] **4.2 `README.md`** (applied at step 0.3). First add this failing check to `spec/docs/sign_in_note_spec.rb` and see it fail:

```ruby
  it "names the native app setting, says a change reaches phones within about a week, and says self-built apps are unsupported" do
    expect(section).to include("`TRUCEBEARER_IOS_APP_ID`").and include("about a week")
    expect(section).to include("does not support such builds")
  end
```
Then add a table row after the `TRUCEBEARER_PASSKEY_ORIGIN` row in "Variables and secrets":

```markdown
| `TRUCEBEARER_IOS_APP_ID` | Deploy machine's shell, optional | No | The one iOS app this instance vouches for, as a team ID and a bundle identifier, such as `ABCDE12345.app.trucebearer.ios`. Set, the instance serves Apple's association file at `/.well-known/apple-app-site-association`, so that app can use its passkeys and open its links. Unset, that address is a 404 and a native shell is shown one sentence in place of passkeys. A value in any other form stops the app at start. |
```
and a paragraph after "The passkey origin." in "Signing in":

```markdown
**Naming a native app.** `TRUCEBEARER_IOS_APP_ID` names the one iOS app the instance vouches for, such as `ABCDE12345.app.trucebearer.ios` (the Apple team ID, a dot, and the app's bundle identifier). Set, the instance serves Apple's association file at `/.well-known/apple-app-site-association`, which lets that app use the instance's passkeys and open its links. Apple's servers fetch the file when the app is installed and about once a week afterwards, so a change reaches phones within about a week. Unset, the address is a 404 and a native shell sees the emailed code and one sentence saying that passkeys work in the browser on this server; browsers see no difference either way. On a self-hosted instance this only helps with an app you build and sign yourself, with your own domain declared in it. The project does not support such builds. The hosted instance names the Trucebearer app.
```

- [ ] **4.3 `docs/behavior/access.md`.** Change the route-table rows to: `| `/sign-in` | GET | The page: a passkey button (hidden until the browser can) and the email form; a native shell on an instance that names no app for its platform sees one sentence in place of the button (`native-shells.md`, "Passkeys in a shell") |` and `| `/account/passkeys/new` | GET | The "Add a passkey" page (also where a new account is sent, except a shell that is not offered passkeys, which is sent home) |`. Add one sentence at the end of the "Passkeys." bullet (line 17): ` A native shell is offered passkeys only on an instance that names its app (docs/behavior/native-shells.md, "Passkeys in a shell").` Line 10 says a new account is sent to "Add a passkey": add "except a shell that is not offered passkeys, which is sent home". In `docs/README.md` (the index), add "and the association file and the passkey offer" to the `native-shells.md` row's description.

- [ ] **4.4 `docs/design-system.md`.** In the "The frame inside a native shell" paragraph, change "The two variants differ only in markup built per request:" to "The two variants differ only in markup built per request, and, on an instance that names no app for the shell's platform, in one sentence that takes the place of each passkey control (`docs/behavior/native-shells.md`, \"Passkeys in a shell\"):".

- [ ] **4.5 `CHANGELOG.md`.** Under `## Unreleased` / `### Added`:

```markdown
- Native app association (#242). `TRUCEBEARER_IOS_APP_ID` names the one iOS app an instance vouches for; set, the instance serves Apple's association file at `/.well-known/apple-app-site-association` with no session, and unset that address is a 404. A native iOS shell is offered passkeys only on an instance that names its app; any other shell sees one sentence saying passkeys work in the browser on this server, and a new account made in it lands on the home page. Browsers see no change. Documented in `web/README.md`, "Signing in", and `docs/behavior/native-shells.md`.
```

- [ ] **4.6 Run the document checks.** `bundle exec rspec spec/docs spec/config/deploy_config_spec.rb`. Expected: `0 failures` (this includes `doc_pointers_spec`, which checks every `(docs/behavior/native-shells.md, "...")` pointer from Phases 1-3 resolves to a heading, and `self_host_note_spec`). Fix any heading or table mismatch; do not weaken a check.

- [ ] **4.7 Retire the spec.** `git rm -r docs/specs/242-ios-association-and-passkey-offer`. Then confirm nothing cites a spec number: `grep -rn "242-ios\|specs/242" app lib config spec docs README.md CHANGELOG.md` must print nothing, and `bundle exec rspec spec/docs/retired_specs_spec.rb` passes.

- [ ] **4.8 Commit.** `git add -A . && git commit -m "Update the other documents and retire the spec (#242)"`

---

## Phase 5: Integration verification and media

**Implements:** all | **Satisfies:** all (end to end) | **Files:** create `spec/system/native_passkey_offer_media_spec.rb` | **Interfaces:** none

- [ ] **5.1 The full suite, system specs included.** `bundle exec rspec`. Expected: `0 failures`. Needs Chrome. If a system spec for the sign-in or add-a-passkey page fails, read it: a browser's page must be unchanged.

- [ ] **5.2 Lint.** `bin/rubocop`. Expected: `no offenses detected`. CI runs only `bundle exec rspec`, so brakeman is not part of this check.

- [ ] **5.3 The three behaviors, by hand against the dev server.** `bin/rails server`, then with `curl -s -o /dev/null -w "%{http_code}\n" localhost:3000/.well-known/apple-app-site-association` expect `404`; restart with `TRUCEBEARER_IOS_APP_ID=ABCDE12345.app.trucebearer.ios bin/rails server` and expect `200` and `curl -s localhost:3000/.well-known/apple-app-site-association` to print the JSON; a malformed `TRUCEBEARER_IOS_APP_ID=nope bin/rails server` must refuse to start naming the setting.

- [ ] **5.4 Media spec** (AGENTS.md "Pull request media": the change alters a screen). `spec/system/native_passkey_offer_media_spec.rb`, following `spec/system/native_header_media_spec.rb`:

```ruby
require "rails_helper"

# The sign-in, add-a-passkey and account pages in an iOS shell on an instance that names no app, and the same sign-in page where it names one.
RSpec.describe "Pull request media: the passkey offer in a native shell", type: :system, media: true do
  it "captures the sentence in place of the passkey control, and the control where an app is named" do
    with_viewport(360, 640) do
      with_env({}) do
        with_user_agent(NativeAgents::IOS) { visit "/sign-in"; media.screenshot("sign-in-shell-no-app") }
      end
      with_env({ "TRUCEBEARER_IOS_APP_ID" => "ABCDE12345.app.trucebearer.ios" }) do
        with_user_agent(NativeAgents::IOS) { visit "/sign-in"; media.screenshot("sign-in-shell-named-app") }
      end
      visit "/sign-in"
      media.screenshot("sign-in-browser")
    end

    sign_in_browser(host_account)
    with_viewport(360, 640) do
      with_env({}) do
        with_user_agent(NativeAgents::IOS) do
          visit "/account/passkeys/new"
          media.screenshot("add-passkey-shell-no-app")
          visit "/account"
          media.screenshot("account-shell-no-app")
        end
      end
    end
  end
end
```
The Capybara server runs in this process, so `with_env` changes what it reads. If `with_env` is not available in system specs, `include SignInEnv` in this file. The browser check in 5.1's neighbours (`with_user_agent`'s own comment) applies: the iOS agent used is one the browser check lets through.

- [ ] **5.5 Push the branch and open the draft pull request** with the spec's six stories as the checklist, `Closes #242`, and the attribution line. Do not merge; do not tag; do not deploy.

- [ ] **5.6 With the draft pull request open,** run `MEDIA=1 bin/pr-media --only spec/system/native_passkey_offer_media_spec.rb <pull request number>` and paste the Markdown it prints into the description. Never commit the media.

## Spec Coverage

| Requirement | Phase |
|---|---|
| FR-1 (setting) | 1 |
| FR-2 (file) | 2 |
| FR-3 (who is offered) | 3 |
| FR-4 (the sentence) | 3 |
| Story 6 / AC-6.x | 4 |
| AC-2.10 (production) | 2.8 |
| NFR security (no cookie, no Host-derived data) | 2.1, 2.4 |

## Quickstart Validation

After Phase 5: the fast suite and the full suite are green; the curl checks in 5.3 behave as written; `git status` shows no file outside `web/`; `docs/specs/242-*` no longer exists.
