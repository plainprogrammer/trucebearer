require "rails_helper"

# A signed-out visit to the new-game page is sent to sign in and comes back to it (docs/behavior/access.md, "Accounts and signing in").
RSpec.describe "Returning to Create a game after signing in", type: :request do
  let(:game_path) { "/games/abcdefghijkl" }

  before { ActionMailer::Base.deliveries.clear }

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

  def return_deleted?(session) = cookie_lines(session.response).any? { |line| line.start_with?("sign_in_return=;") && line.match?(/expires=Thu, 01 Jan 1970/i) }

  def visit_new_game_signed_out
    open_session.tap { |phone| phone.get "/games/new" }
  end

  it "still answers a signed-out GET /games/new with a 303 to /sign-in" do
    phone = visit_new_game_signed_out

    expect(phone.response).to have_http_status(:see_other)
    expect(redirect_path(phone)).to eq("/sign-in")
    expect(phone.response.location).not_to include("?")
  end

  it "stores the fixed path /games/new in the return cookie, whatever the request says" do
    phone = open_session
    phone.get "/games/new", params: { return_to: "//evil.example/", next: "/account" }

    expect(redirect_path(phone)).to eq("/sign-in")
    expect(decrypted_cookie_value(phone, "sign_in_return")).to eq("/games/new")
  end

  it "leaves the stored /games/new in place after a failed sign-in" do
    phone = visit_new_game_signed_out
    phone.post "/sign-in/link", params: { token: "junk" }

    expect(phone.response).to have_http_status(:unprocessable_content)
    expect(decrypted_cookie_value(phone, "sign_in_return")).to eq("/games/new")
  end

  it "lands on /games/new after the emailed link, and takes the path once" do
    phone = visit_new_game_signed_out
    sign_in_by_link(phone, make_account.email)

    expect(phone.response).to have_http_status(:see_other)
    expect(redirect_path(phone)).to eq("/games/new")
    expect(return_deleted?(phone)).to be(true)
    expect(decrypted_cookie_value(phone, "sign_in_return")).to be_nil

    phone.get "/games/new"
    expect(phone.response).to have_http_status(:ok)
  end

  it "lands on /games/new after a typed code" do
    phone = visit_new_game_signed_out
    sign_in_by_code(phone, make_account.email)

    expect(redirect_path(phone)).to eq("/games/new")
    expect(return_deleted?(phone)).to be(true)
  end

  it "answers the passkey sign-in's JSON with /games/new" do
    register_passkey(sign_in_session(make_account).first)
    phone = visit_new_game_signed_out
    sign_in_by_passkey(phone)

    expect(json(phone)).to eq("redirect" => "/games/new")
    expect(return_deleted?(phone)).to be(true)
  end

  it "sends a new account to Create a game and not to the passkey offer, as any stored return does" do
    phone = visit_new_game_signed_out
    sign_in_by_link(phone, "new-from-create@example.org")

    expect(Account.exists?(email: "new-from-create@example.org")).to be(true)
    expect(redirect_path(phone)).to eq("/games/new")

    phone = visit_new_game_signed_out
    sign_in_by_code(phone, "new-code-from-create@example.org")
    expect(redirect_path(phone)).to eq("/games/new")
  end

  it "keeps a return path an earlier page stored, so a host button does not break a claim" do
    [ game_path, "/games/abcdefghijkl/host-link?token=#{'a' * 32}", "/account" ].each do |stored|
      phone = open_session
      phone.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", stored)
      phone.get "/games/new"

      expect(redirect_path(phone)).to eq("/sign-in"), stored
      expect(cookie_line(phone.response, "sign_in_return")).to be_nil, stored
      sign_in_by_link(phone, make_account(email: "keep#{rand(10**6)}@example.org").email)
      expect(phone.response.location).to end_with(stored), stored
    end
  end

  it "stores /games/new over a cookie that holds no valid target" do
    [ "//evil.example/", "/games/abcdefghijkl/host", "not-a-cookie" ].each do |junk|
      phone = open_session
      phone.cookies["sign_in_return"] = junk == "not-a-cookie" ? junk : encrypted_cookie_value("sign_in_return", junk)
      phone.get "/games/new"

      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq("/games/new"), junk
    end
  end

  it "does not touch a stored return path when the visit is signed in" do
    phone, = sign_in_session(make_account)
    phone.cookies["sign_in_return"] = encrypted_cookie_value("sign_in_return", game_path)
    phone.get "/games/new"

    expect(phone.response).to have_http_status(:ok)
    expect(cookie_line(phone.response, "sign_in_return")).to be_nil
  end

  it "stores no return for a JSON request, which gets its 401" do
    phone = open_session
    phone.get "/games/new", headers: { "Accept" => "application/json" }

    expect(phone.response).to have_http_status(:unauthorized)
    expect(phone.cookies["sign_in_return"]).to be_blank
  end

  it "stores no return for a signed-out POST /games, which gets a 303 to /sign-in" do
    phone = open_session
    phone.post "/games", params: { power: "england" }

    expect(redirect_path(phone)).to eq("/sign-in")
    expect(phone.cookies["sign_in_return"]).to be_blank
  end

  it "applies to a native shell too: a new account made in a shell not offered passkeys lands on /games/new" do
    with_env({}) do # an instance that names no app, so the shell is not offered passkeys
      shell = { "User-Agent" => NativeAgents::IOS }
      phone = open_session
      phone.get "/games/new", headers: shell
      expect(redirect_path(phone)).to eq("/sign-in")

      _row, token, _code = SignInLink.issue!("shell-new-game@example.org")
      phone.get "/sign-in/link", params: { token: token }, headers: shell
      phone.post "/sign-in/link", params: { token: token }, headers: shell

      expect(Account.exists?(email: "shell-new-game@example.org")).to be(true)
      expect(redirect_path(phone)).to eq("/games/new")
    end
  end
end
