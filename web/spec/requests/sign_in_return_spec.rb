require "rails_helper"

# What a sign-in does with the return cookie (spec 043 D12, AC-4.9 landings, 4.10, 4.11, 4.12). Nothing stores the cookie yet, so
# each example crafts it the way the app would write it.
RSpec.describe "Returning after sign-in", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:claim_path) { "/games/abcdefghijkl/host-link?token=#{'a' * 32}" }

  before { ActionMailer::Base.deliveries.clear }

  def phone_with(path)
    open_session.tap { |phone| phone.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", path) }
  end

  def sign_in_by_link(session, email)
    _row, token, _code = SignInLink.issue!(email)
    session.get "/sign-in/link", params: { token: token }
    session.post "/sign-in/link", params: { token: token }
  end

  def sign_in_by_code(session, email)
    with_mail_on do
      session.post "/sign-in/email", params: { email: email }
      code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
      session.post "/sign-in/code", params: { sign_in_code: code }
    end
  end

  def sign_in_by_passkey(session)
    _options, assertion = sign_in_assertion(session)
    post_assertion(session, assertion)
  end

  def cookie_deleted?(session, name = "sign_in_return") = cookie_lines(session.response).any? { |line| line.start_with?("#{name}=;") && line.match?(/expires=Thu, 01 Jan 1970/i) }
  def untouched?(session) = cookie_line(session.response, "sign_in_return").nil?

  it "goes to a stored claim path once after a successful link sign-in, and deletes the cookie" do
    account = make_account
    phone = phone_with(claim_path)
    sign_in_by_link(phone, account.email)

    expect(redirect_path(phone)).to eq("/games/abcdefghijkl/host-link")
    expect(phone.response.location).to end_with(claim_path)
    expect(cookie_line(phone.response, "sign_in_return")).to match(/expires=Thu, 01 Jan 1970/i)

    other = open_session # the same sign-in with no cookie lands where spec 042 sends it
    sign_in_by_link(other, account.email)
    expect(redirect_path(other)).to eq("/")
  end

  it "goes to a stored claim path without a token, and to a stored game page, after a link sign-in" do
    [ "/games/abcdefghijkl/host-link", "/games/abcdefghijkl" ].each do |path|
      phone = phone_with(path)
      sign_in_by_link(phone, make_account(email: "ann#{rand(10**6)}@example.org").email)

      expect(redirect_path(phone)).to eq(URI(path).path)
      expect(cookie_deleted?(phone)).to be(true)
    end
  end

  it "goes to a stored path after a typed-code sign-in and deletes the cookie" do
    account = make_account
    phone = phone_with(claim_path)
    sign_in_by_code(phone, account.email)

    expect(phone.response).to have_http_status(:see_other)
    expect(phone.response.location).to end_with(claim_path)
    expect(cookie_deleted?(phone)).to be(true)
  end

  it "answers the passkey sign-in's JSON with the stored path, and deletes the cookie" do
    account = make_account
    register_passkey(sign_in_session(account).first)
    phone = phone_with(claim_path)
    sign_in_by_passkey(phone)

    expect(phone.response).to have_http_status(:ok)
    expect(json(phone)).to eq("redirect" => claim_path)
    expect(cookie_deleted?(phone)).to be(true)

    other = open_session # no cookie, so the root as before
    sign_in_by_passkey(other)
    expect(json(other)).to eq("redirect" => "/")
  end

  it "goes to the path and not to add-a-passkey for a new account, by link and by code (AC-4.10)" do
    phone = phone_with(claim_path)
    sign_in_by_link(phone, "new-link@example.org")
    expect(Account.exists?(email: "new-link@example.org")).to be(true)
    expect(phone.response.location).to end_with(claim_path)

    phone = phone_with(claim_path)
    sign_in_by_code(phone, "new-code@example.org")
    expect(Account.exists?(email: "new-code@example.org")).to be(true)
    expect(phone.response.location).to end_with(claim_path)
  end

  it "ignores a path that is not a target, whole, deletes the cookie, and lands where spec 042 does (AC-4.11)" do
    [ "//evil.example/", "https://evil.example/", "/games/abcdefghijkl/host", "/games/abcdefghijkl/host-link?x=1",
      "/games/abcdefghijkl/host-link?token=#{'a' * 65}", "/games/abcdefghijkl/host-link\n", "/games/abcdefghijklm",
      "/games/abcdefghijkl/", "/games/abcdefghijkl?x=1", "/games/abcdefghijkl/host-link?token=a%0a" ].each do |path|
      phone = phone_with(path)
      sign_in_by_link(phone, "new#{rand(10**6)}@example.org") # no account yet, so the link makes one

      expect(redirect_path(phone)).to eq("/account/passkeys/new"), path.inspect
      expect(cookie_deleted?(phone)).to be(true), path.inspect
    end

    existing = make_account
    phone = phone_with("//evil.example/")
    sign_in_by_link(phone, existing.email)
    expect(redirect_path(phone)).to eq("/")
  end

  it "ignores a forged, tampered and expired cookie, and deletes it" do
    account = make_account
    forged = open_session.tap { |phone| phone.cookies["sign_in_return"] = "not-a-cookie" }
    plain = open_session.tap { |phone| phone.cookies["sign_in_return"] = claim_path } # unencrypted, so unreadable
    tampered = phone_with(claim_path).tap { |phone| phone.cookies["sign_in_return"] = phone.cookies["sign_in_return"].reverse }
    [ forged, plain, tampered ].each do |phone|
      sign_in_by_link(phone, account.email)

      expect(redirect_path(phone)).to eq("/")
      expect(cookie_deleted?(phone)).to be(true)
    end

    request = ActionDispatch::Request.new(Rails.application.env_config.dup)
    request.cookie_jar.encrypted[:sign_in_return] = { value: claim_path, expires: 30.minutes.from_now }
    phone = open_session.tap { |session| session.cookies["sign_in_return"] = request.cookie_jar[:sign_in_return] }
    travel(31.minutes) { sign_in_by_link(phone, account.email) }
    expect(redirect_path(phone)).to eq("/")
  end

  describe "a failed sign-in leaves the cookie (AC-4.11)" do
    it "after an invalid link" do
      phone = phone_with(claim_path)
      phone.post "/sign-in/link", params: { token: "junk" }

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(untouched?(phone)).to be(true)
      expect(phone.cookies["sign_in_return"]).to be_present
    end

    it "after a wrong code" do
      account = make_account
      phone = phone_with(claim_path)
      with_mail_on do
        phone.post "/sign-in/email", params: { email: account.email }
        code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]
        phone.post "/sign-in/code", params: { sign_in_code: (code.to_i + 1).to_s.rjust(8, "0") }
      end

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(untouched?(phone)).to be(true)
      expect(phone.cookies["sign_in_return"]).to be_present
    end

    it "after a refused passkey" do
      phone = phone_with(claim_path)
      stranger = WebAuthn::FakeClient.new(FakeAuthenticator::ORIGIN, encoding: :base64url)
      stranger.create(challenge: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", rp_id: FakeAuthenticator::RP_ID, user_verified: true)
      _options, assertion = sign_in_assertion(phone, client: stranger)
      post_assertion(phone, assertion)

      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(untouched?(phone)).to be(true)
      expect(phone.cookies["sign_in_return"]).to be_present
    end
  end

  it "is deleted by signing out (AC-4.12)" do
    phone, = sign_in_session(make_account)
    phone.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", claim_path)
    phone.delete "/session"

    expect(redirect_path(phone)).to eq("/")
    expect(cookie_deleted?(phone)).to be(true)
  end
end
