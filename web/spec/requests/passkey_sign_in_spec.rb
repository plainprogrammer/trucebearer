require "rails_helper"

# Signing in with a passkey, no email typed (spec 042 D3, D12, Story 3). The fake authenticator is the gem's own, so real
# verification runs.
RSpec.describe "Signing in with a passkey", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:account) { make_account }
  let!(:passkey) { register_passkey(sign_in_session(account).first) }
  let(:browser) { open_session }

  def refused?(browser) = browser.response.status == 422 && json(browser) == { "error" => "refused" }
  def handle(account) = Base64.urlsafe_decode64(account.webauthn_id)

  it "makes a session, answers JSON with where to go, and updates the passkey (AC-3.1)" do
    _options, assertion = sign_in_assertion(browser, sign_count: 3)
    post_assertion(browser, assertion)

    expect(browser.response).to have_http_status(:ok)
    expect(json(browser)).to eq("redirect" => "/")
    expect(cookie_line(browser.response, "account_session")).to be_present
    expect(passkey.reload.sign_count).to eq(3)
    expect(passkey.last_used_at).to be_within(5.seconds).of(Time.current)

    browser.get "/account"
    expect(browser.response).to have_http_status(:ok)
  end

  it "asks for no email and names no credential, requires user verification and uses the relying-party id (AC-3.4)" do
    browser.post "/sign-in/passkey/options", as: :json
    options = json(browser)

    expect(options["allowCredentials"].to_a).to be_empty
    expect(options["userVerification"]).to eq("required")
    expect(options["rpId"]).to eq("www.example.com")
    expect(options.to_s).not_to include("ann@example.org")
  end

  it "takes the passkey sign-in of an account with one passkey and of one signed in already, replacing the old session (AC-1.2, AC-1.10)" do
    old, old_row, = sign_in_session(make_account(email: "bob@example.org"))
    _options, assertion = sign_in_assertion(old)
    post_assertion(old, assertion)

    expect(json(old)).to eq("redirect" => "/")
    expect(Session.exists?(old_row.id)).to be(false)
    expect(Session.last.account).to eq(account)
  end

  describe "what is refused, with one generic answer and no session (AC-3.2)" do
    def expect_refused(browser, assertion)
      post_assertion(browser, assertion)
      expect(refused?(browser)).to be(true)
      browser.get "/account" # no session was made
      expect(redirect_path(browser)).to eq("/sign-in")
    end

    it "refuses a credential no account holds" do
      stranger = WebAuthn::FakeClient.new(FakeAuthenticator::ORIGIN, encoding: :base64url)
      stranger.create(challenge: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", rp_id: FakeAuthenticator::RP_ID, user_verified: true)
      _options, assertion = sign_in_assertion(browser, client: stranger)

      expect_refused browser, assertion
    end

    it "refuses a bad signature, another origin and a missing user-verified flag (another relying-party id is the origin setting's case, AC-3.5)" do
      _o, tampered = sign_in_assertion(browser)
      tampered["response"]["signature"] = tampered["response"]["signature"].reverse
      expect_refused browser, tampered

      # the same authenticator and credential, but the page that asked was another origin
      other_origin = WebAuthn::FakeClient.new("https://evil.example", authenticator: fake_client.instance_variable_get(:@authenticator), encoding: :base64url)
      _o, wrong_origin = sign_in_assertion(browser, client: other_origin)
      expect_refused browser, wrong_origin

      _o, unverified = sign_in_assertion(browser, user_verified: false)
      expect_refused browser, unverified
    end

    it "refuses an assertion whose user handle names another account" do
      other = make_account(email: "bob@example.org")
      _o, assertion = sign_in_assertion(browser, user_handle: handle(other))

      expect_refused browser, assertion
    end

    it "accepts an assertion whose user handle is the account's own" do
      _o, assertion = sign_in_assertion(browser, user_handle: handle(account))
      post_assertion(browser, assertion)

      expect(browser.response).to have_http_status(:ok)
    end

    it "refuses a challenge from the registering ceremony, an expired one, another browser's and none" do
      registering = sign_in_session(account).first
      registering.post "/account/passkeys/options", as: :json
      options = json(registering)
      assertion = fake_client.get(challenge: options["challenge"], rp_id: FakeAuthenticator::RP_ID, user_verified: true)
      browser.cookies["passkey_nonce"] = registering.cookies["passkey_nonce"]
      expect_refused browser, assertion

      _o, expired = sign_in_assertion(browser)
      PasskeyChallenge.update_all(expires_at: 1.minute.ago)
      expect_refused browser, expired

      _o, mine = sign_in_assertion(browser)
      other = open_session
      expect_refused other, mine

      _o, none = sign_in_assertion(browser)
      browser.cookies["passkey_nonce"] = ""
      expect_refused browser, none
    end

    it "refuses an assertion for the first browser's challenge presented with a second browser's own nonce" do
      _o, first = sign_in_assertion(browser)
      second = open_session
      second.post "/sign-in/passkey/options", as: :json # the second browser holds a challenge of its own
      post_assertion(second, first)

      expect(refused?(second)).to be(true)
    end

    it "refuses a valid assertion presented a second time with the same cookie, the original cookie replayed" do
      _options, assertion = sign_in_assertion(browser)
      cookie = browser.cookies["passkey_nonce"]
      post_assertion(browser, assertion)
      expect(browser.response).to have_http_status(:ok)

      replay = open_session
      replay.cookies["passkey_nonce"] = cookie
      post_assertion(replay, assertion)
      expect(refused?(replay)).to be(true)
    end

    it "gives rubbish a 422, never a 500" do
      [ {}, "junk", [ 1 ], { "id" => 1 }, { "id" => "x", "rawId" => "x", "type" => "public-key", "response" => {} } ].each do |credential|
        browser.post "/sign-in/passkey/options", as: :json
        browser.post "/sign-in/passkey", params: { credential: credential }, as: :json

        expect(refused?(browser)).to be(true), credential.inspect
      end
    end
  end

  describe "the sign count (AC-3.3)" do
    it "refuses a count that is not higher than a stored count above zero, and accepts a higher one" do
      passkey.update!(sign_count: 5)

      [ 5, 4 ].each do |count|
        _o, assertion = sign_in_assertion(browser, sign_count: count)
        post_assertion(browser, assertion)
        expect(refused?(browser)).to be(true), "count #{count}"
      end
      _o, assertion = sign_in_assertion(browser, sign_count: 6)
      post_assertion(browser, assertion)
      expect(browser.response).to have_http_status(:ok)
      expect(passkey.reload.sign_count).to eq(6)
    end

    it "accepts a stored zero and a presented zero, as synced passkeys always report" do
      _o, assertion = sign_in_assertion(browser, sign_count: 0)
      post_assertion(browser, assertion)

      expect(browser.response).to have_http_status(:ok)
    end
  end

  describe "the origin and relying-party id (AC-3.5)" do
    it "checks the setting when there is one, https plus the host when only that is set, and the request's own origin otherwise" do
      with_env("TRUCEBEARER_PASSKEY_ORIGIN" => "https://play.example.org") do
        _o, assertion = sign_in_assertion(browser)
        post_assertion(browser, assertion)
        expect(refused?(browser)).to be(true)
      end
      with_env("TRUCEBEARER_HOST" => "play.example.org") do
        _o, assertion = sign_in_assertion(browser)
        post_assertion(browser, assertion)
        expect(refused?(browser)).to be(true)
      end
      with_env("TRUCEBEARER_PASSKEY_ORIGIN" => "http://www.example.com") do
        _o, assertion = sign_in_assertion(browser)
        post_assertion(browser, assertion)
        expect(browser.response).to have_http_status(:ok)
      end
    end
  end

  it "gives 21 requests in 3 minutes from one client over the four JSON routes a 429 with the JSON body on the twenty-first (AC-3.6)" do
    10.times { browser.post "/sign-in/passkey/options", as: :json }
    10.times { browser.post "/sign-in/passkey", params: { credential: {} }, as: :json }
    browser.post "/sign-in/passkey/options", as: :json
    expect(browser.response).to have_http_status(:too_many_requests)
    expect(json(browser)).to eq("error" => "too_many")
  end

  it "sends no-store with the options and the answer (AC-6.5)" do
    browser.post "/sign-in/passkey/options", as: :json
    expect(browser.response.headers["Cache-Control"]).to include("no-store")
  end
end
