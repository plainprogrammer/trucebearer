require "webauthn/fake_client"

# Request specs for passkeys use the gem's own fake client as the authenticator, so the real verification runs: nothing is stubbed at
# the gem boundary (spec 042 AC-3.1). The request spec host is www.example.com, so that is the origin and the relying-party id.
module FakeAuthenticator
  ORIGIN = "http://www.example.com".freeze
  RP_ID = "www.example.com".freeze

  # One authenticator per example: it holds the credentials it made, as a phone does.
  def fake_client = @fake_client ||= WebAuthn::FakeClient.new(ORIGIN, encoding: :base64url)

  def json(browser) = JSON.parse(browser.response.body)

  # Asks the real route for registration options as `browser`, and has the fake authenticator answer. Returns [options, attestation].
  def passkey_attestation(browser, client: fake_client, **overrides)
    browser.post "/account/passkeys/options", as: :json
    options = json(browser)
    [ options, client.create(challenge: options["challenge"], rp_id: RP_ID, user_verified: true, **overrides) ]
  end

  def post_passkey(browser, attestation) = browser.post("/account/passkeys", params: { credential: attestation }, as: :json)

  # Registers a passkey for the account behind `browser`, which must be signed in. Returns the stored Passkey.
  def register_passkey(browser, **overrides)
    _options, attestation = passkey_attestation(browser, **overrides)
    post_passkey(browser, attestation)
    raise "registration refused: #{browser.response.status} #{browser.response.body}" unless browser.response.successful?

    Passkey.order(:id).last
  end

  # Asks the real route for sign-in options and has the fake authenticator answer. Returns [options, assertion].
  def sign_in_assertion(browser, client: fake_client, **overrides)
    browser.post "/sign-in/passkey/options", as: :json
    options = json(browser)
    [ options, client.get(challenge: options["challenge"], rp_id: RP_ID, user_verified: true, **overrides) ]
  end

  def post_assertion(browser, assertion) = browser.post("/sign-in/passkey", params: { credential: assertion }, as: :json)
end

RSpec.configure { |config| config.include FakeAuthenticator, type: :request }
