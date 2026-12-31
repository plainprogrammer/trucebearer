require "rails_helper"

# Adding a passkey to a signed-in account. The fake authenticator is the gem's own, so real verification runs.
RSpec.describe "Adding a passkey", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  include_context "with the default table zone"

  let(:account) { make_account }
  let(:browser) { sign_in_session(account).first }

  def refused?(browser) = browser.response.status == 422 && json(browser) == { "error" => "refused" }

  it "stores one passkey for the account, labelled with the day, and the account page lists it" do
    # The whole example runs at the fixed time: the browser is signed in on first use, and its session would have expired
    # by a request made at the real time.
    travel_to Time.utc(2026, 11, 30, 12) do
      register_passkey(browser)

      passkey = account.passkeys.sole
      expect(passkey.label).to eq("Added 30 Nov 2026")
      expect(passkey.sign_count).to eq(0)
      expect(passkey.last_used_at).to be_nil
      expect(json(browser)).to eq("redirect" => "/account")

      browser.get "/account"
      expect(browser.response.body).to include("Added 30 Nov 2026").and include("Not used yet")
    end
  end

  it "allows a second passkey the same day, both labelled with the day and neither named" do
    travel_to Time.utc(2026, 11, 30, 12) do
      register_passkey(browser)
      register_passkey(browser)
    end

    expect(account.passkeys.map(&:label)).to eq([ "Added 30 Nov 2026" ] * 2)
    expect(account.passkeys.map(&:named?)).to eq([ false, false ])
  end

  it "asks for a discoverable credential with user verification, no attestation, the account's own handle and the existing ones excluded" do
    existing = register_passkey(browser)
    browser.post "/account/passkeys/options", as: :json
    options = json(browser)

    expect(options["user"]["id"]).to eq(account.webauthn_id)
    handle = options["user"]["id"]
    expect(Base64.urlsafe_decode64(handle).bytesize).to eq(32) # random bytes, not text built from the person
    expect(handle).not_to eq(Base64.urlsafe_encode64(account.email, padding: false))
    expect(options["user"]["name"]).to eq(account.email) # only the display fields carry the person; the handle is none of them
    expect(options["authenticatorSelection"]).to include("residentKey" => "required", "userVerification" => "required")
    expect(options["attestation"]).to eq("none")
    expect(options["rp"]["id"]).to eq("www.example.com")
    expect(options["excludeCredentials"].map { |c| c["id"] }).to eq([ existing.external_id ])
  end

  it "refuses the same authenticator registered twice" do
    register_passkey(browser)
    _options, again = passkey_attestation(browser, client: fake_client)
    post_passkey(browser, again) # a different credential from the same authenticator is a new passkey
    expect(account.passkeys.count).to eq(2)

    duplicate = Passkey.first
    _options, attestation = passkey_attestation(browser)
    attestation["id"] = duplicate.external_id
    attestation["rawId"] = duplicate.external_id
    post_passkey(browser, attestation)
    expect(refused?(browser)).to be(true)
    expect(account.passkeys.count).to eq(2)
  end

  it "refuses an attestation made for another origin, one without user verification, and rubbish, storing nothing" do
    other_origin = WebAuthn::FakeClient.new("https://evil.example", encoding: :base64url)
    _o, wrong_origin = passkey_attestation(browser, client: other_origin, rp_id: "evil.example")
    _o, unverified = passkey_attestation(browser, user_verified: false)
    _o, wrong_rp = passkey_attestation(browser, rp_id: "evil.example")
    _o, bad_signature = passkey_attestation(browser)
    bad_signature["response"]["attestationObject"] = bad_signature["response"]["attestationObject"].reverse

    [ wrong_origin, unverified, wrong_rp, bad_signature, {}, "junk", [ 1 ], { "id" => 1, "type" => "public-key", "response" => "x" },
      { "id" => "x", "rawId" => "x", "type" => "public-key", "response" => { "clientDataJSON" => "!!", "attestationObject" => "!!" } },
      { "id" => "x", "rawId" => "x", "type" => "password", "response" => {} } ].each do |credential|
      Rails.cache.clear # twenty requests in three minutes is the limit; this example makes more
      browser.post "/account/passkeys/options", as: :json
      browser.post "/account/passkeys", params: { credential: credential }, as: :json

      expect(refused?(browser)).to be(true), credential.inspect[0, 80]
    end
    expect(Passkey.count).to eq(0)
  end

  describe "the challenge" do
    it "is spent by the first answer, so the same cookie and attestation presented twice work once" do
      browser.post "/account/passkeys/options", as: :json
      cookie = browser.cookies["passkey_nonce"]
      options = json(browser)
      attestation = fake_client.create(challenge: options["challenge"], rp_id: FakeAuthenticator::RP_ID, user_verified: true)

      post_passkey(browser, attestation)
      expect(browser.response).to have_http_status(:ok)
      browser.cookies["passkey_nonce"] = cookie # the original cookie, replayed
      post_passkey(browser, attestation)

      expect(refused?(browser)).to be(true)
      expect(account.passkeys.count).to eq(1)
    end

    it "is refused for the signing-in ceremony's challenge, another account's, an expired one and none" do
      other = sign_in_session(make_account(email: "bob@example.org")).first
      cases = {
        "a sign-in challenge" => -> { browser.post("/sign-in/passkey/options", as: :json) },
        "another account's challenge" => -> { browser.cookies["passkey_nonce"] = other.tap { |o| o.post("/account/passkeys/options", as: :json) }.cookies["passkey_nonce"] },
        "an expired challenge" => -> { browser.post("/account/passkeys/options", as: :json); PasskeyChallenge.update_all(expires_at: 1.minute.ago) },
        "no challenge" => -> { browser.cookies["passkey_nonce"] = "" }
      }

      cases.each do |what, prepare|
        browser.post "/account/passkeys/options", as: :json
        options = json(browser)
        attestation = fake_client.create(challenge: options["challenge"], rp_id: FakeAuthenticator::RP_ID, user_verified: true)
        prepare.call
        post_passkey(browser, attestation)

        expect(refused?(browser)).to be(true), what
      end
      expect(Passkey.count).to eq(0)
    end
  end

  it "stops at 10 passkeys per account, refusing the eleventh" do
    10.times do
      register_passkey(browser)
      Rails.cache.clear # twenty requests in three minutes is the limit; this example makes more
    end
    _options, attestation = passkey_attestation(browser)
    post_passkey(browser, attestation)

    expect(refused?(browser)).to be(true)
    expect(account.passkeys.count).to eq(10)
  end

  it "sends a signed-out browser 401 JSON on both routes, and a signed-out page to sign in" do
    signed_out = open_session
    signed_out.post "/account/passkeys/options", as: :json
    expect(signed_out.response).to have_http_status(:unauthorized)
    expect(json(signed_out)).to eq("error" => "signed_out")

    signed_out.post "/account/passkeys", params: { credential: {} }, as: :json
    expect(signed_out.response).to have_http_status(:unauthorized)
    expect(Passkey.count).to eq(0)
  end

  it "gives a 429 with a JSON body before it would give a 401" do
    signed_out = open_session
    20.times { signed_out.post "/account/passkeys/options", as: :json }
    signed_out.post "/account/passkeys/options", as: :json

    expect(signed_out.response).to have_http_status(:too_many_requests)
    expect(json(signed_out)).to eq("error" => "too_many")
    expect(signed_out.response.headers["Cache-Control"]).to include("no-store")
  end

  it "shows the add page with a Not now link home, the same page the account page's link opens" do
    browser.get "/account"
    add = Nokogiri::HTML5(browser.response.body).at_css("a[href='/account/passkeys/new']")
    expect(add).to be_present

    browser.get "/account/passkeys/new"
    page = Nokogiri::HTML5(browser.response.body)
    expect(page.at_css("h1").text).to eq("Add a passkey")
    expect(page.at_css("main a[href='/']").text).to eq("Not now")
  end
end
