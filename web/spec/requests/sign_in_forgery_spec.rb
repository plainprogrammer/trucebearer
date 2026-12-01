require "rails_helper"

# Every POST, PATCH and DELETE of the sign-in feature, the JSON ones included, is refused without a valid token and accepted with
# one (spec 042 AC-6.4). Each phase that adds a state-changing route adds it here, with a before-and-after state check.
RSpec.describe "Forgery protection of the sign-in feature", type: :request do
  around do |example|
    original = ActionController::Base.allow_forgery_protection
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = original
  end

  let(:account) { make_account }

  def state = [ Account.count, Session.count, Account.pluck(:name) ]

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

  describe "signing out (spec 042 D7)" do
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
