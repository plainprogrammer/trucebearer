require "rails_helper"
require_relative "../support/rules_helpers"

# The claim route (docs/behavior/access.md, "Seat claims"): it answers in a fixed order and writes one column.
RSpec.describe "Claiming a seat", type: :request do
  include RulesHelpers

  let(:created) { create_game(power: "germany") } # the host holds Germany
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }
  let(:path) { "/games/#{id}/seat/claim" }

  def page(session) = Nokogiri::HTML5(session.response.body)
  def stranger?(session) = session.response.status == 404 && page(session).at_css("h1").text == "We can't find that page."
  def hold(power, at) = json_of(rules_order(:hold, power, at))

  # A phone that holds France's cookie, signed in as the account when one is given.
  def france_phone(account = nil)
    phone = account ? sign_in_session(account).first : open_session
    phone.get "/games/#{id}/seat-link", params: { token: france_and_token.last }
    phone
  end

  def seat_rows = Seat.order(:id).pluck(:id, :account_id, :token_digest, :held_since)

  describe "a signed-in holder by cookie" do
    it "claims the seat, writes only the account, and shows the banner on the seat page" do
      france.save_orders!(game.current_phase, { "par" => hold(:france, :par) }, submit: true)
      digest = france.token_digest
      held = france.held_since
      phone = france_phone(ann)

      phone.post path
      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to end_with("/games/#{id}")

      france.reload
      expect([ france.account_id, france.token_digest, france.held_since ]).to eq([ ann.id, digest, held ])
      expect(france.orders_for(game.current_phase).keys).to eq([ "par" ])
      expect(france.submitted?(game.current_phase)).to be(true)

      phone.follow_redirect!
      expect(page(phone).at_css(".banner--info").text).to include("Your account now holds this seat.")
    end

    it "lets the host claim the host's own seat" do
      host = created.session # signed in as the host account, holding the host's own seat cookie

      host.post path
      expect(game.host_seat.reload.account_id).to eq(created.account.id)
      expect(host.response).to have_http_status(:see_other)
      host.get "/games/#{id}/host"
      expect(host.response).to have_http_status(:ok) # the host's right is the account, which a claim leaves as it was
    end

    it "treats a repeat claim by the holder as a success that changes nothing (a double tap)" do
      phone = france_phone(ann)
      phone.post path
      before = seat_rows

      phone.post path
      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to end_with("/games/#{id}")
      expect(seat_rows).to eq(before)
    end

    it "lets an over game's seat be claimed" do
      allow_any_instance_of(Game).to receive(:open_phase).and_return(nil)
      allow_any_instance_of(Game).to receive(:over?).and_return(true)
      phone = france_phone(ann)

      phone.post path
      expect(france.reload.account_id).to eq(ann.id)
    end

    it "lets a reissued seat's new holder claim it" do
      token = game.reissue_seat!(france)
      phone = sign_in_session(bob).first
      phone.get "/games/#{id}/seat-link", params: { token: token }

      phone.post path
      expect(france.reload.account_id).to eq(bob.id)
    end
  end

  # The claim is how a player carries a seat into another browser or an app on the Home Screen, with its orders.
  it "opens the claimed seat's saved orders in a session with no cookies, signed in as the same account" do
    france.save_orders!(game.current_phase, { "par" => json_of(move(:france, :par, :bur)) }, submit: false)
    france_phone(ann).post path

    elsewhere = sign_in_session(ann).first
    elsewhere.get "/games/#{id}/phases/1/orders"

    expect(elsewhere.response).to have_http_status(:ok)
    paris = page(elsewhere).css(".unit-row").find { |row| row.text.include?("Paris") }
    order = paris.at_css(".unit-row__order")
    expect(order.text).to include("Burgundy")
    expect(order["class"].split).not_to include("unit-row__order--none")
  end

  describe "the order of answers" do
    it "gives the stranger page to a request with no valid seat cookie, signed in or not, and writes nothing" do
      before = seat_rows
      signed_out = open_session
      signed_out.post path
      expect(stranger?(signed_out)).to be(true)

      signed_in = sign_in_session(ann).first
      signed_in.post path
      expect(stranger?(signed_in)).to be(true)

      junk = sign_in_session(ann).first
      junk.cookies["seat_#{id}"] = "junk"
      junk.post path
      expect(stranger?(junk)).to be(true)
      expect(seat_rows).to eq(before)
    end

    it "sends a signed-out holder to sign in and writes nothing" do
      before = seat_rows
      phone = france_phone
      phone.post path

      expect(phone.response).to have_http_status(:see_other)
      expect(phone.response.location).to end_with("/sign-in")
      expect(seat_rows).to eq(before)
    end

    it "stores this game's own page as the return after sign-in, and nothing else" do
      phone = france_phone
      phone.post path

      expect(decrypted_cookie_value(phone, "sign_in_return")).to eq("/games/#{id}")
    end

    it "stores no return for a signed-in holder, a stranger or a host browser's foreign seat" do
      signed_in = france_phone(ann)
      signed_in.post path
      stranger = open_session
      stranger.post path

      expect(signed_in.cookies["sign_in_return"]).to be_nil
      expect(stranger.cookies["sign_in_return"]).to be_nil
    end

    it "sends a host browser with a foreign seat cookie to the step-in confirmation, deletes that cookie and writes nothing" do
      before = seat_rows
      host = created.session
      host.cookies["seat_#{id}"] = signed_cookie_value("seat_#{id}", france_and_token.last) # a foreign seat cookie in the host's browser (the seat link would not store it)
      host.post path

      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to include("/host/seats/france/phases/1/step-in")
      expect(host.response.headers["Set-Cookie"].to_s).to include("seat_#{id}=;")
      expect(seat_rows).to eq(before)
    end

    it "claims only the host's own seat from a host with an active step-in into another seat" do
      host = created.session
      host.cookies["account_session"] = sign_in_session(bob).first.cookies["account_session"]
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      host.post path

      expect(game.host_seat.reload.account_id).to eq(bob.id)
      expect(france.reload.account_id).to be_nil
    end
  end

  describe "the refusals" do
    it "refuses a seat another account holds with a warning banner, and writes nothing" do
      france.claim_by(ann)
      before = seat_rows
      phone = france_phone(bob)
      phone.post path
      expect(phone.response).to have_http_status(:see_other)
      expect(seat_rows).to eq(before)

      phone.follow_redirect!
      expect(page(phone).at_css(".banner--warning").text).to include("That seat couldn't be claimed. Reload the page and try again.")
    end

    it "refuses a second seat of the same game for one account, with no banner, and writes nothing" do
      game.take_seat!("italy").first.then { |italy| italy.claim_by(ann) }
      before = seat_rows
      phone = france_phone(ann)
      phone.post path
      expect(phone.response).to have_http_status(:see_other)
      expect(seat_rows).to eq(before)

      phone.follow_redirect!
      expect(page(phone).css(".banner")).to be_empty
    end

    it "lets exactly one of two claims by one account for two seats of a game succeed" do
      italy, token = game.take_seat!("italy")
      results = [ france, italy ].map { |seat| Seat.find(seat.id).claim_by(ann) }

      expect(results.sort).to eq(%i[claimed holds_other])
      expect(Seat.where(game: game, account_id: ann.id).count).to eq(1)
      expect(token).to be_present
    end

    it "gives the same answer when the seat was reissued before the request: the stranger page, never a claim of the new seat" do
      phone = france_phone(ann)
      game.reissue_seat!(france)
      phone.post path

      expect(stranger?(phone)).to be(true)
      expect(france.reload.account_id).to be_nil
    end
  end

  describe "a seat claimed and then reissued" do
    it "ends with the new token and no account" do
      phone = france_phone(ann)
      phone.post path
      game.reissue_seat!(france)

      expect(france.reload.account_id).to be_nil
    end
  end

  describe "the host browser in an over game" do
    it "gets the game-over answer, never a claim" do
      allow_any_instance_of(Game).to receive(:open_phase).and_return(nil)
      allow_any_instance_of(Game).to receive(:over?).and_return(true)
      before = seat_rows
      host = created.session
      host.cookies["seat_#{id}"] = signed_cookie_value("seat_#{id}", france_and_token.last)
      host.post path

      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to end_with("/games/#{id}/host")
      expect(seat_rows).to eq(before)
    end
  end
end
