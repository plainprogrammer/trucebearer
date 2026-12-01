require "rails_helper"

# Signing out, ending the other sessions, and what a bad cookie does (spec 042 D7, AC-4.6, AC-4.14, AC-5.1 to AC-5.3).
RSpec.describe "Sessions", type: :request do
  let(:account) { make_account }

  def cookie_deleted?(response) = cookie_lines(response).any? { |line| line.start_with?("account_session=;") || line.include?("account_session=; ") }

  describe "signing out (AC-4.6)" do
    it "deletes the row and the cookie, goes home, and the token no longer works" do
      browser, row, _token = sign_in_session(account)
      browser.get "/account"
      expect(browser.response).to have_http_status(:ok)

      browser.delete "/session"
      expect(redirect_path(browser)).to eq("/")
      expect(Session.exists?(row.id)).to be(false)
      expect(cookie_deleted?(browser.response)).to be(true)

      replay = open_session
      replay.cookies["account_session"] = signed_cookie_value("account_session", _token)
      replay.get "/account"
      expect(redirect_path(replay)).to eq("/sign-in")
    end

    it "is a harmless redirect when nobody is signed in" do
      delete "/session"

      expect(response).to redirect_to("/")
    end

    it "sends a signed-out browser from the account page to the sign-in page, with no return address" do
      get "/account"

      expect(response).to redirect_to("/sign-in")
    end
  end

  describe "signing out of other devices (AC-4.14)" do
    it "ends every other session of the account and keeps this one" do
      first, first_row, = sign_in_session(account)
      second, second_row, = sign_in_session(account)

      first.delete "/session/others"
      expect(redirect_path(first)).to eq("/account")
      expect(Session.exists?(first_row.id)).to be(true)
      expect(Session.exists?(second_row.id)).to be(false)

      second.get "/account"
      expect(redirect_path(second)).to eq("/sign-in")
      first.get "/account"
      expect(first.response).to have_http_status(:ok)
    end

    it "changes nothing, and is no error, with only one session" do
      only, row, = sign_in_session(account)

      only.delete "/session/others"

      expect(redirect_path(only)).to eq("/account")
      expect(Session.exists?(row.id)).to be(true)
    end

    it "leaves another account's sessions alone" do
      other, other_row, = sign_in_session(make_account(email: "bob@example.org"))
      mine, = sign_in_session(account)

      mine.delete "/session/others"

      expect(Session.exists?(other_row.id)).to be(true)
      other.get "/account"
      expect(other.response).to have_http_status(:ok)
    end

    it "needs an account" do
      delete "/session/others"

      expect(response).to redirect_to("/sign-in")
    end
  end

  describe "a session's life (AC-5.1)" do
    it "still works after 29 days and moves its last-seen time forward; not after 31, and the cookie goes" do
      browser, row, = sign_in_session(account)

      travel_to 29.days.from_now do
        browser.get "/account"
        expect(browser.response).to have_http_status(:ok)
        expect(row.reload.last_seen_at).to be > 1.day.ago
      end
      travel_to 61.days.from_now do # 31 days after the touch above
        browser.get "/account"
        expect(redirect_path(browser)).to eq("/sign-in")
        expect(cookie_deleted?(browser.response)).to be(true)
      end
    end

    it "does not write the row again within an hour of the last touch (AC-5.2)" do
      browser, row, = sign_in_session(account)
      browser.get "/account"
      first = row.reload.last_seen_at

      travel_to 30.minutes.from_now do
        browser.get "/account"
        expect(row.reload.last_seen_at).to eq(first)
      end
    end
  end

  describe "a bad cookie (AC-5.3)" do
    it "signs the browser out, deletes the cookie, and fails no request" do
      _browser, _row, token = sign_in_session(account)
      good = signed_cookie_value("account_session", token)
      forged = {
        "a raw token" => token,
        "an unsigned value" => "junk",
        "a tampered value" => good.sub(/.\z/) { |c| c == "A" ? "B" : "A" },
        "another cookie's signature" => signed_cookie_value("seat_abc", token),
        "a signed unknown token" => signed_cookie_value("account_session", "no-such-token")
      }

      forged.each do |what, value|
        phone = open_session
        phone.cookies["account_session"] = value
        phone.get "/"

        expect(phone.response).to have_http_status(:ok), what
        expect(cookie_deleted?(phone.response)).to be(true), what
        phone.get "/account"
        expect(redirect_path(phone)).to eq("/sign-in"), what
      end
    end

    it "asks nothing of the database when there is no cookie" do
      queries = []
      counter = ->(*, payload) { queries << payload[:sql] if payload[:sql].match?(/\bsessions\b/) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get "/" }

      expect(queries).to be_empty
    end
  end
end
