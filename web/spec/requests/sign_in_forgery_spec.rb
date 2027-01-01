require "rails_helper"

# Every POST, PATCH and DELETE of the sign-in feature, the JSON ones included, is refused without a valid token and accepted with
# one. Each phase that adds a state-changing route adds it here, with a before-and-after state check.
RSpec.describe "Forgery protection of the sign-in feature", type: :request do
  around do |example|
    original = ActionController::Base.allow_forgery_protection
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  let(:account) { make_account }

  def state = [ Account.count, Session.count, Account.pluck(:name), Passkey.count, PasskeyChallenge.count, SignInLink.count ]

  # The CSRF token the page of this browser holds, as the browser's own scripts and forms would send it.
  def token_for(browser, path = "/account")
    ActionController::Base.allow_forgery_protection = true
    browser.get path
    Nokogiri::HTML5(browser.response.body).at_css("meta[name=csrf-token]")["content"]
  end

  # Sends the request without a token and says whether it was refused; the state must not have moved.
  def refused_without_token(browser, verb, path, **options)
    ActionController::Base.allow_forgery_protection = true
    before = state
    refused = begin
      browser.public_send(verb, path, **options)
      browser.response.status == 422
    rescue ActionController::InvalidAuthenticityToken
      true
    end
    expect(refused).to be(true)
    expect(state).to eq(before)
  end

  describe "deleting the account" do
    it "refuses POST /account/delete/code without a token, making no code, and accepts it with one" do
      browser, = sign_in_session(account)
      refused_without_token(browser, :post, "/account/delete/code")
      expect(DeletionCode.count).to eq(0)

      browser.post "/account/delete/code", headers: { "X-CSRF-Token" => token_for(browser, "/account/delete") }
      expect(redirect_path(browser)).to eq("/account/delete/code")
      expect(DeletionCode.count).to eq(1)
    end

    it "refuses POST /account/delete without a token, deleting nothing, and accepts it with one" do
      browser, = sign_in_session(account)
      _row, code = DeletionCode.issue!(account)
      refused_without_token(browser, :post, "/account/delete", params: { deletion_code: code })
      expect(Account.where(id: account.id)).to exist

      browser.post "/account/delete", params: { deletion_code: code }, headers: { "X-CSRF-Token" => token_for(browser, "/account/delete") }
      expect(redirect_path(browser)).to eq("/")
      expect(Account.where(id: account.id)).to be_empty
    end
  end

  describe "asking for and spending a link" do
    it "refuses POST /sign-in/email without a token, sending and making nothing, and accepts it with one" do
      browser = open_session
      before_rows = SignInLink.count
      refused_without_token(browser, :post, "/sign-in/email", params: { email: "ann@example.org" })
      expect(SignInLink.count).to eq(before_rows)
      expect(ActionMailer::Base.deliveries).to be_empty

      browser.post "/sign-in/email", params: { email: "ann@example.org" }, headers: { "X-CSRF-Token" => token_for(browser, "/sign-in") }
      expect(redirect_path(browser)).to eq("/sign-in/check")
      expect(SignInLink.count).to eq(before_rows + 1)
    end

    it "refuses POST /sign-in/link without a token, spending nothing, and accepts it with one" do
      _row, token, = SignInLink.issue!("ann@example.org")
      browser = open_session
      refused_without_token(browser, :post, "/sign-in/link", params: { token: token })
      expect(SignInLink.last.consumed_at).to be_nil

      browser.post "/sign-in/link", params: { token: token }, headers: { "X-CSRF-Token" => token_for(browser, "/sign-in") }
      expect(redirect_path(browser)).to eq("/account/passkeys/new")
      expect(SignInLink.last.consumed_at).to be_present
    end
  end

  describe "typing a code and asking again" do
    it "refuses POST /sign-in/code and POST /sign-in/again without a token, and accepts them with one" do
      with_mail_on do
        browser = open_session
        browser.post "/sign-in/email", params: { email: "ann@example.org" }
        rows = SignInLink.count
        code = ActionMailer::Base.deliveries.last.text_part.body.to_s[/\b(\d{8})\b/, 1]

        refused_without_token(browser, :post, "/sign-in/code", params: { sign_in_code: code })
        refused_without_token(browser, :post, "/sign-in/again")
        expect(SignInLink.count).to eq(rows)
        expect(SignInLink.last.consumed_at).to be_nil

        header = { "X-CSRF-Token" => token_for(browser, "/sign-in/check") }
        browser.post "/sign-in/again", headers: header
        expect(redirect_path(browser)).to eq("/sign-in/check")
        browser.post "/sign-in/code", params: { sign_in_code: code }, headers: header
        expect(redirect_path(browser)).to eq("/account/passkeys/new")
      end
    end
  end

  describe "the account name" do
    it "refuses PATCH /account without a token, changing nothing, and accepts it with one" do
      browser, = sign_in_session(account)
      refused_without_token(browser, :patch, "/account", params: { name: "Ann" })
      expect(account.reload.name).to be_nil

      browser.patch "/account", params: { name: "Ann" }, headers: { "X-CSRF-Token" => token_for(browser) }
      expect(redirect_path(browser)).to eq("/account")
      expect(account.reload.name).to eq("Ann")
    end
  end

  describe "the passkey routes" do
    def csrf_header(browser, path) = { "X-CSRF-Token" => token_for(browser, path) }

    it "refuses the rename without a token, and accepts it with one" do
      browser, = sign_in_session(account)
      passkey = account.passkeys.create!(external_id: "x", public_key: "y", label: "Added")
      refused_without_token(browser, :patch, "/account/passkeys/#{passkey.id}", params: { name: "x" })
      expect(passkey.reload.label).to eq("Added")

      browser.patch "/account/passkeys/#{passkey.id}", params: { name: "Work laptop" }, headers: csrf_header(browser, "/account")
      expect(redirect_path(browser)).to eq("/account")
      expect(passkey.reload.label).to eq("Work laptop")
    end

    it "refuses the two JSON routes of signing in without a token, and accepts them with one" do
      browser = open_session
      refused_without_token(browser, :post, "/sign-in/passkey/options", as: :json)
      refused_without_token(browser, :post, "/sign-in/passkey", params: { credential: {} }, as: :json)

      browser.post "/sign-in/passkey/options", headers: csrf_header(browser, "/sign-in"), as: :json
      expect(browser.response).to have_http_status(:ok)
      browser.post "/sign-in/passkey", params: { credential: {} }, headers: csrf_header(browser, "/sign-in"), as: :json
      expect(browser.response).to have_http_status(:unprocessable_content) # past the token check: refused as a bad credential
    end

    it "refuses the two JSON routes of registering, and the removal, without a token, and accepts them with one" do
      browser, = sign_in_session(account)
      refused_without_token(browser, :post, "/account/passkeys/options", as: :json)
      refused_without_token(browser, :post, "/account/passkeys", params: { credential: {} }, as: :json)

      browser.post "/account/passkeys/options", headers: csrf_header(browser, "/account"), as: :json
      expect(browser.response).to have_http_status(:ok)
      browser.post "/account/passkeys", params: { credential: {} }, headers: csrf_header(browser, "/account"), as: :json
      expect(browser.response).to have_http_status(:unprocessable_content)

      passkey = account.passkeys.create!(external_id: "x", public_key: "y", label: "Added")
      refused_without_token(browser, :delete, "/account/passkeys/#{passkey.id}")
      expect(Passkey.exists?(passkey.id)).to be(true)
      browser.delete "/account/passkeys/#{passkey.id}", headers: csrf_header(browser, "/account")
      expect(redirect_path(browser)).to eq("/account")
      expect(Passkey.exists?(passkey.id)).to be(false)
    end
  end

  describe "signing out" do
    it "refuses DELETE /session without a token, and accepts it with one" do
      browser, row, = sign_in_session(account)
      refused_without_token(browser, :delete, "/session")
      expect(Session.exists?(row.id)).to be(true)

      browser.delete "/session", headers: { "X-CSRF-Token" => token_for(browser) }
      expect(redirect_path(browser)).to eq("/")
      expect(Session.exists?(row.id)).to be(false)
    end

    it "refuses DELETE /session/others without a token, and accepts it with one" do
      browser, = sign_in_session(account)
      _other, other_row, = sign_in_session(account)
      refused_without_token(browser, :delete, "/session/others")
      expect(Session.exists?(other_row.id)).to be(true)

      browser.delete "/session/others", headers: { "X-CSRF-Token" => token_for(browser) }
      expect(redirect_path(browser)).to eq("/account")
      expect(Session.exists?(other_row.id)).to be(false)
    end
  end
end
