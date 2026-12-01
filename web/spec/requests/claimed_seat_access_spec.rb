require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 044 Stories 2, 3, 8 and 9: a claimed seat opens by its account on a browser with no cookie, the cookie keeps working, and no
# other reader gets in.
RSpec.describe "Opening a claimed seat by its account", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") } # the host holds Germany
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:ann) { make_account(email: "ann@example.org") }
  let(:bob) { make_account(email: "bob@example.org") }

  def page(session) = Nokogiri::HTML5(session.response.body)
  def stranger?(session) = session.response.status == 404 && page(session).at_css("h1").text == "We can't find that page."
  def hold(power, at) = json_of(rules_order(:hold, power, at))
  def signed_in(account) = sign_in_session(account).first

  # A browser with no cookie of the game, signed in as the account.
  def other_phone(account = ann) = signed_in(account)

  def cookie_phone
    open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: france_and_token.last } }
  end

  before { france.claim_by(ann) }

  describe "the pages of the seat (AC-2.1, AC-2.2, AC-2.8)" do
    before { france.save_orders!(game.current_phase, { "par" => hold(:france, :par) }) }

    it "answers the game page for the account, with the cookie's content and no cookie set" do
      phone = other_phone
      phone.get "/games/#{id}"

      expect(phone.response).to have_http_status(:ok)
      expect(page(phone).at_css("h1").text).to eq("You hold France")
      expect(phone.response.headers["Set-Cookie"].to_s).not_to include("seat_#{id}")
      expect(phone.cookies.to_hash.keys).not_to include("seat_#{id}")
    end

    it "answers the order screen, a picker and the save as that seat's own" do
      phone = other_phone
      phone.get "/games/#{id}/phases/1/orders"
      expect(phone.response).to have_http_status(:ok)
      expect(page(phone).text).to include("PAR")

      phone.get "/games/#{id}/phases/1/orders/par"
      expect(phone.response).to have_http_status(:ok)

      phone.put "/games/#{id}/phases/1/orders", params: { orders: { "par" => hold(:france, :par) }, submit: "1" }
      expect(stranger?(phone)).to be(false)
      expect(france.reload.submitted?(game.current_phase)).to be(true)
    end

    it "answers the history and the results of a revealed phase" do
      game.open_phase.reveal!
      phone = other_phone

      phone.get "/games/#{id}/history"
      expect(phone.response).to have_http_status(:ok)
      phone.get "/games/#{id}/phases/1/results"
      expect(phone.response).to have_http_status(:ok)
    end

    it "answers the board flag form's post for the seat" do
      phone = other_phone
      phone.post "/games/#{id}/phases/1/board-flag", params: { flag: { note: "A fleet is missing" } }

      expect(phone.response).to have_http_status(:redirect)
      expect(BoardFlag.where(seat: france).count).to eq(1)
    end
  end

  describe "who does not get in (AC-2.3, AC-2.4)" do
    it "gives a signed-out browser and another account the stranger page" do
      stranger = open_session
      stranger.get "/games/#{id}"
      expect(stranger?(stranger)).to be(true)

      other = other_phone(bob)
      other.get "/games/#{id}"
      expect(stranger?(other)).to be(true)
    end

    it "ends when the account signs out of other devices" do
      phone = other_phone
      here = signed_in(ann)
      here.delete "/session/others"

      phone.get "/games/#{id}"
      expect(stranger?(phone)).to be(true)
    end

    it "ends when the browser signs out" do
      phone = other_phone
      phone.delete "/session"
      phone.get "/games/#{id}"

      expect(stranger?(phone)).to be(true)
    end

    it "ends when the session has expired" do
      phone, row, = sign_in_session(ann)
      row.update_columns(last_seen_at: 31.days.ago)
      phone.get "/games/#{id}"

      expect(stranger?(phone)).to be(true)
    end
  end

  describe "the cookie and the account together (AC-2.5, AC-2.6, AC-3.1, AC-3.2)" do
    it "answers the cookie's seat when the cookie is valid and the account holds another seat" do
      italy, = game.take_seat!("italy")
      italy.claim_by(bob)
      cookie = cookie_phone # holds France
      cookie.cookies["account_session"] = sign_in_session(bob).first.cookies["account_session"]
      cookie.get "/games/#{id}"

      expect(page(cookie).at_css("h1").text).to eq("You hold France")
    end

    it "answers for the account when the cookie fails verification, and gives the stranger page and deletes it with no claim" do
      stale = open_session
      stale.cookies["seat_#{id}"] = "junk"
      stale.get "/games/#{id}"
      expect(stranger?(stale)).to be(true)
      expect(stale.response.headers["Set-Cookie"].to_s).to include("seat_#{id}=;")

      held = signed_in(ann)
      held.cookies["seat_#{id}"] = "junk"
      held.get "/games/#{id}"
      expect(page(held).at_css("h1").text).to eq("You hold France")
    end

    it "keeps the cookie's phone in the seat, signed out, after the account signed out everywhere (AC-3.1, AC-3.2)" do
      cookie = cookie_phone
      signed_in(ann).delete "/session/others"
      cookie.get "/games/#{id}"

      expect(page(cookie).at_css("h1").text).to eq("You hold France")
      expect(france.reload.account_id).to eq(ann.id)
    end
  end

  describe "joining (AC-2.7)" do
    it "sends the account that holds a seat from the join page and the join post to the game, and takes no seat" do
      phone = other_phone
      phone.get "/join/#{game.join_code}"
      expect(phone.response).to have_http_status(:redirect)
      expect(phone.response.location).to end_with("/games/#{id}")

      expect { phone.post "/join/#{game.join_code}/seat", params: { power: "italy" } }.not_to(change { game.seats.count })
      expect(phone.response.location).to end_with("/games/#{id}")
    end
  end

  describe "the home page (AC-8.1 as spec 181 D1 reverses it, AC-8.2)" do
    it "lists a claimed game on a browser with no cookie of it, as the account's seat, and only when signed in" do
      phone = other_phone
      phone.get "/"

      expect(page(phone).css(".game-card").size).to eq(1)
      expect(page(phone).at_css(".game-card").text).to include("France")
      expect(page(phone).at_css(".game-card")["href"]).to eq("/games/#{id}")

      signed_out = open_session
      signed_out.get "/"
      expect(page(signed_out).css(".game-card")).to be_empty
    end

    it "lists a game a stale seat cookie names as the account's seat, and only when signed in" do
      held = signed_in(ann)
      held.cookies["seat_#{id}"] = "junk"
      held.get "/"
      expect(page(held).css(".game-card").size).to eq(1)
      expect(page(held).at_css(".game-card").text).to include("France")

      out = open_session
      out.cookies["seat_#{id}"] = "junk"
      out.get "/"
      expect(page(out).css(".game-card")).to be_empty
    end

    it "shows the host's own power on a card named by the host cookie alone when the account holds the host's seat" do
      host_seat = game.host_seat
      host_seat.claim_by(bob)
      host_only = signed_in(bob)
      host_only.cookies["host_#{id}"] = created.session.cookies["host_#{id}"]
      host_only.get "/"

      expect(page(host_only).css(".game-card").size).to eq(1)
      expect(page(host_only).at_css(".game-card").text).to include("Germany")
      expect(page(host_only).at_css(".game-card")["href"]).to eq("/games/#{id}") # own_seat_target: the seat page, since the account holds the host's own seat
    end
  end

  describe "the host browser (AC-9.3, AC-1.8)" do
    it "sends a host browser whose account holds another seat to that seat's step-in confirmation, and shows no order" do
      italy = game.take_seat!("italy").first
      italy.save_orders!(game.current_phase, { "ven" => hold(:italy, :ven) })
      italy.claim_by(created.account) # the host account holds Italy, a seat that is not the host's own
      host = created.session
      host.cookies.delete("seat_#{id}")

      host.get "/games/#{id}"
      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to include("/host/seats/italy/phases/1/step-in")

      host.get "/games/#{id}/phases/1/orders"
      expect(host.response).to have_http_status(:see_other)
      expect(host.response.body).not_to include("ven")
    end

    it "gives such a host browser the game-over answer when the game is over" do
      game.take_seat!("italy").first.claim_by(created.account)
      game.update_columns(joining_closed_at: Time.current)
      allow_any_instance_of(Game).to receive(:open_phase).and_return(nil)
      host = created.session
      host.cookies.delete("seat_#{id}")

      host.get "/games/#{id}"
      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to end_with("/games/#{id}/host")
    end

    it "leads the host to the seat page, not the host page, when the account holds the host's own seat" do
      game.host_seat.claim_by(bob)
      host = created.session
      host.cookies.delete("seat_#{id}")
      host.cookies["account_session"] = sign_in_session(bob).first.cookies["account_session"]

      host.get "/games/#{id}"
      expect(host.response).to have_http_status(:ok)
      expect(page(host).at_css("h1").text).to eq("You hold Germany")
    end
  end

  describe "a browser that never signs in (AC-6.4)" do
    it "plays as before: joins, holds the seat by cookie, no account anywhere" do
      phone = open_session
      phone.get "/join/#{game.join_code}"
      phone.post "/join/#{game.join_code}/seat", params: { power: "italy" }
      phone.follow_redirect!

      expect(page(phone).at_css("h1").text).to eq("You hold Italy")
      expect(Seat.find_by(game: game, power: "italy").account_id).to be_nil
    end
  end
end
