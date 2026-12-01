require "rails_helper"

# Spec 044 Story 7 and D9, D15: the account page lists the seats the account holds, and a claim is released from it.
RSpec.describe "Your seats and releasing one", type: :request do
  around { |example| with_passphrase { example.run } }

  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }
  let(:older) { create_game(power: "germany", name: "Friday table") }
  let(:newer) { create_game(power: "england") }
  let(:france_old) { older.game.take_seat!("france") }
  let(:italy_new) { newer.game.take_seat!("italy") }

  def page(session) = Nokogiri::HTML5(session.response.body)
  def stranger?(session) = session.response.status == 404
  def phone(account = ann) = sign_in_session(account).first

  describe "the account page (AC-7.1)" do
    it "lists the claimed seats newest game first, each with the game, the power, Open and Release" do
      france_old.first.claim_by(ann)
      italy_new.first.claim_by(ann)
      browser = phone
      browser.get "/account"
      section = page(browser).at_css("section[aria-labelledby=seats-heading]")

      expect(section.at_css("h2").text).to eq("Your seats")
      rows = section.css("[data-seat]")
      expect(rows.map { |row| row["data-seat"] }).to eq([ newer.game.public_id, older.game.public_id ])
      expect(rows.first.text).to include("Started").and include("Italy")
      expect(rows.last.text).to include("Friday table").and include("France")
      expect(rows.first.css("a").map { |a| [ a.text.strip, a["href"] ] }).to eq(
        [ [ "Open", "/games/#{newer.game.public_id}" ], [ "Release", "/account/seats/#{newer.game.public_id}/release" ] ]
      )
      expect(rows.first.css("a").map { |a| a["aria-label"] }).to all(be_present)
      expect(browser.response.headers["Cache-Control"]).to include("no-store")
    end

    it "says there is none, and lists no one else's seat" do
      france_old.first.claim_by(bob)
      browser = phone
      browser.get "/account"

      expect(page(browser).at_css("section[aria-labelledby=seats-heading]").text).to include("You have not claimed a seat.")
      expect(page(browser).css("[data-seat]")).to be_empty
    end

    it "reads the seats in a fixed number of queries, whatever their count" do
      count = lambda do |browser|
        queries = 0
        callback = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { browser.get "/account" }
        queries
      end
      france_old.first.claim_by(ann)
      browser = phone
      one = count.call(browser)
      italy_new.first.claim_by(ann)
      two = count.call(browser)

      expect(two).to eq(one)
    end

    it "does not list a seat a reissue took back (AC-4.2)" do
      france_old.first.claim_by(ann)
      older.game.reissue_seat!(france_old.first)
      browser = phone
      browser.get "/account"

      expect(page(browser).css("[data-seat]")).to be_empty
      browser.get "/games/#{older.game.public_id}"
      expect(stranger?(browser)).to be(true)
    end
  end

  describe "the confirmation (AC-7.2)" do
    it "asks Release France?, says what it does, and offers the release and a way back" do
      france_old.first.claim_by(ann)
      browser = phone
      browser.get "/account/seats/#{older.game.public_id}/release"
      body = page(browser)

      expect(browser.response).to have_http_status(:ok)
      expect(body.at_css("h1").text).to eq("Release France?")
      expect(body.text.squish).to include("Your account will stop opening this seat. A phone that already holds it keeps it. You can claim it again from the seat page.")
      expect(body.css("form button").map { |b| b.text.strip }).to eq([ "Release the seat" ])
      expect(body.at_css("form")["action"]).to eq("/account/seats/#{older.game.public_id}")
      expect(body.at_css("input[name=_method]")["value"]).to eq("delete")
      expect(body.at_css("a.button--secondary")["href"]).to eq("/account")
      expect(browser.response.headers["Cache-Control"]).to include("no-store")
    end
  end

  describe "releasing (AC-7.3, AC-7.5)" do
    it "clears the claim only, and says so on the account page" do
      seat, token = france_old
      seat.claim_by(ann)
      digest = seat.reload.token_digest
      browser = phone

      browser.delete "/account/seats/#{older.game.public_id}"
      expect(browser.response).to have_http_status(:see_other)
      expect(browser.response.location).to end_with("/account")
      expect(seat.reload.account_id).to be_nil
      expect(seat.token_digest).to eq(digest)

      browser.follow_redirect!
      expect(page(browser).at_css(".banner--info").text).to include("Released France.")

      cookie_phone = open_session
      cookie_phone.get "/games/#{older.game.public_id}/seat-link", params: { token: token }
      cookie_phone.get "/games/#{older.game.public_id}"
      expect(cookie_phone.response).to have_http_status(:ok)
      expect(page(cookie_phone).at_css("section.callout h2").text).to eq("Keep this seat") # the offer comes back (AC-7.5)
    end
  end

  describe "what is refused (AC-7.4)" do
    it "gives the same 404 for a game where the account holds no seat and for a game that does not exist, and writes nothing" do
      france_old.first.claim_by(bob)
      browser = phone
      before = Seat.order(:id).pluck(:account_id)

      [ older.game.public_id, "zzzzzzzzzzzz" ].each do |id|
        browser.get "/account/seats/#{id}/release"
        expect(stranger?(browser)).to be(true)
        browser.delete "/account/seats/#{id}"
        expect(stranger?(browser)).to be(true)
      end
      expect(Seat.order(:id).pluck(:account_id)).to eq(before)
    end

    it "sends a signed-out browser to sign in" do
      france_old.first.claim_by(ann)
      out = open_session
      out.get "/account/seats/#{older.game.public_id}/release"
      expect(out.response).to have_http_status(:see_other)
      expect(out.response.location).to end_with("/sign-in")

      out.delete "/account/seats/#{older.game.public_id}"
      expect(out.response.location).to end_with("/sign-in")
      expect(france_old.first.reload.account_id).to eq(ann.id)
    end
  end
end
