require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Spec 048 Story 4 (D7, D8): the host steps into a power nobody holds, with the unheld words and marker; a power with a seat is spec 026.
RSpec.describe "Stepping into a power nobody holds", type: :request do
  include RulesHelpers
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:confirmation) { "/games/#{id}/host/seats/turkey/phases/1/step-in" }
  let(:screen) { "/games/#{id}/host/seats/turkey/phases/1/orders" }
  let(:unheld_text) do
    "Nobody holds Turkey. You will be able to see and change its orders for Spring 1901 · Movement. This is recorded in the game, " \
      "and the table is told after the reveal that you entered them."
  end
  let(:leave_text) { "It ends when you tap Leave, when you reveal the phase, or after 30 minutes." }
  let(:joining_text) { "Nobody can take this seat by the join link once you step in. You can hand it to a player later with Reissue." }

  before { created }

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  def confirm(power = "turkey", unheld: true, session: host)
    session.post "/games/#{id}/host/seats/#{power}/phases/1/step-in", params: unheld ? { unheld: "1" } : {}
  end

  def location_path(session = host) = URI(session.response.location).path

  describe "the host page's list (AC-4.1)" do
    [ true, false ].each do |open|
      it "has an unheld row with 'nobody holds it' and not the host's own power, joining #{open ? 'open' : 'closed'}" do
        game.take_seat!("france")
        game.close_joining! unless open
        host.get "/games/#{id}/host"

        entry = page.at_css("[data-step-in-entry]")
        hrefs = entry.css("li a").map { |a| a["href"] }
        expect(hrefs.size).to eq(6)
        expect(hrefs).not_to include("/games/#{id}/host/seats/england/phases/1/step-in")
        expect(hrefs).to include(confirmation, "/games/#{id}/host/seats/france/phases/1/step-in")
        turkey = entry.at_css("li a[href='#{confirmation}']")
        expect(turkey.css("span").map(&:text)).to eq([ "Turkey", "Step in", "nobody holds it" ])
        expect(turkey.at_css("span.text-muted").text).to eq("nobody holds it")
        france = entry.at_css("li a[href$='/france/phases/1/step-in']")
        expect(france.css("span").map(&:text)).to eq([ "France", "Step in" ])
        expect(page.at_css(".host-section").text.squish).to include(
          "Enter orders for a player who can't, or for a power nobody holds. It is recorded. A player is told; the table is told after the reveal when nobody holds the power."
        )
      end
    end

    it "keeps the spec 026 intro when every row is a held seat" do
      %w[france germany italy russia turkey austria].each { |power| game.take_seat!(power) }
      host.get "/games/#{id}/host"

      expect(page.at_css(".host-section").text.squish).to include("Enter orders for a player who can't. It is recorded, and that player is told.")
      expect(page.at_css("[data-step-in-entry]").text).not_to include("nobody holds it")
    end
  end

  describe "the confirmation page (AC-4.2)" do
    it "writes nothing, shows the unheld text, the joining sentence while joining is open, and the same buttons" do
      expect { host.get confirmation }.not_to change { [ Seat.count, StepIn.count ] }

      expect(host.response).to have_http_status(:ok)
      text = page.at_css(".confirm").text.squish
      expect(text).to include(unheld_text)
      expect(text).to include(leave_text)
      expect(text).to include(joining_text)
      expect(page.at_css(".confirm input[type=hidden][name=unheld][value='1']")).to be_present
      expect(page.at_css(".confirm button.button--danger").text).to eq("Step into Turkey")
      expect(page.at_css(".confirm a.button--secondary").text).to eq("Back")
      expect(page.at_css(".confirm a.button--secondary")["href"]).to eq("/games/#{id}/host")
    end

    it "leaves the joining sentence out once joining is closed" do
      game.close_joining!
      host.get confirmation

      text = page.at_css(".confirm").text.squish
      expect(text).to include(unheld_text)
      expect(text).not_to include("join link")
    end

    it "leaves the joining sentence out when an unheld seat already exists" do
      game.seats.create!(power: "turkey")
      host.get confirmation

      text = page.at_css(".confirm").text.squish
      expect(text).to include(unheld_text)
      expect(text).not_to include("join link")
    end

    it "has no marker and the held words for a held seat (AC-4.10)" do
      game.take_seat!("france")
      host.get "/games/#{id}/host/seats/france/phases/1/step-in"

      expect(page.at_css(".confirm input[name=unheld]")).to be_nil
      expect(page.at_css(".confirm").text).to include("France will see that the host entered their orders")
      expect(page.at_css(".confirm").text).not_to include("Nobody holds")
    end
  end

  describe "confirming (AC-4.3, AC-4.4)" do
    it "makes one unheld seat and one step-in, and lands on the orders page with the bar" do
      expect { confirm }.to change(Seat, :count).by(1).and change(StepIn, :count).by(1)

      seat = game.seats.find_by!(power: "turkey")
      expect(seat.token_digest).to be_nil
      expect(seat.held_since).to be_nil
      expect(host.response).to have_http_status(:see_other)
      expect(location_path).to eq(screen)
      host.get screen
      expect(host.response).to have_http_status(:ok)
      expect(page.at_css(".banner--warning").text.squish).to end_with("Acting as Turkey, which nobody holds. What you save here is entered by the host.")
      expect(page.at_css("form[action='/games/#{id}/host/seats/turkey/step-in'] button").text).to eq("Leave Turkey's seat")
    end

    it "lets a second power of the same game have an unheld seat too" do
      confirm
      expect { confirm("russia") }.to change(Seat, :count).by(1)
      expect(game.seats.where(token_digest: nil).count).to eq(2)
    end

    it "uses the existing seat on a second confirmation" do
      confirm
      expect { confirm }.to change(StepIn, :count).by(1).and change(Seat, :count).by(0)
    end

    it "words the bar on other pages as still stepped in" do
      confirm
      host.get "/games/#{id}/host"
      expect(page.at_css(".banner--warning").text).to include("Still stepped into Turkey's seat.")
    end
  end

  describe "a joiner who took the seat first, and a form without the marker (AC-4.5)" do
    it "writes no step-in and sends the host to the confirmation with the banner" do
      game.take_seat!("turkey")
      expect { confirm }.not_to change(StepIn, :count)

      expect(host.response).to have_http_status(:see_other)
      expect(location_path).to eq(confirmation)
      host.follow_redirect!
      expect(page.at_css(".banner--info").text).to include("Someone took that seat. Confirm again.")
      expect(page.at_css(".confirm").text).to include("Turkey will see that the host entered their orders")
      expect(cookie_lines(host.response).grep(/step_in_/)).to be_empty
    end

    it "writes nothing without the marker for no seat or an unheld seat, and redirects to the unheld confirmation" do
      expect { confirm(unheld: false) }.not_to change { [ Seat.count, StepIn.count ] }
      expect(host.response).to have_http_status(:see_other)
      expect(location_path).to eq(confirmation)

      game.seats.create!(power: "turkey")
      expect { confirm(unheld: false) }.not_to change { [ Seat.count, StepIn.count ] }
      expect(location_path).to eq(confirmation)
      host.follow_redirect!
      expect(page.at_css(".confirm input[name=unheld]")).to be_present
    end
  end

  describe "joining (AC-4.6)" do
    it "does not offer the power and refuses a join as taken" do
      confirm
      phone = open_session
      phone.get "/join/#{game.join_code}"
      tile_text = Nokogiri::HTML5(phone.response.body).css(".power-tile--taken").map { |tile| tile.text.squish }
      expect(tile_text.join(" ")).to include("Turkey")

      expect { phone.post "/join/#{game.join_code}/seat", params: { power: "turkey" } }.not_to change(Seat, :count)
      expect(phone.response).to have_http_status(:unprocessable_content)
      expect(Nokogiri::HTML5(phone.response.body).at_css("[role=alert]").text).to eq("Turkey has been taken. Pick another.")
    end
  end

  describe "ordering for the power (AC-4.7)" do
    it "reads Submitted on the status list and has a stepped in row in the history" do
      confirm
      host.put screen, params: { orders: { "ank" => hold(:turkey, :ank) }, submit: "1" }
      host.get "/games/#{id}/host"

      row = page.css("#seat-status .seat-status__row").find { |r| r["data-power"] == "turkey" }
      expect(row.at_css(".seat-status__state").text).to eq("Submitted")
      host.get "/games/#{id}/history" # the host page's own History moved to the history page (spec 050 D3)
      history = page.at_css("[data-open-block]").text.squish
      expect(history).to include("The host stepped in for Turkey")
    end
  end

  describe "the stranger and other answers (AC-4.12)" do
    it "gives the host's own power, a nonexistent power and a malformed number the stranger response, and writes nothing" do
      expect do
        %w[england narnia].each do |power|
          confirm(power)
          expect(host.response).to have_http_status(:not_found), power
          host.get "/games/#{id}/host/seats/#{power}/phases/1/step-in"
          expect(host.response).to have_http_status(:not_found), power
        end
        %w[9 01 1x].each do |number|
          host.get "/games/#{id}/host/seats/turkey/phases/#{number}/step-in"
          expect(host.response).to have_http_status(:not_found), number
        end
      end.not_to change { [ Seat.count, StepIn.count ] }
    end

    it "gives a seat's phone, a stranger and another game's host the stranger response, and writes nothing" do
      other_host = create_game(power: "france").session
      france_token = game.take_seat!("france").last
      france_phone = open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: france_token } }

      expect do
        [ france_phone, open_session, other_host ].each do |session|
          confirm("turkey", session: session)
          expect(session.response).to have_http_status(:not_found)
          session.get confirmation
          expect(session.response).to have_http_status(:not_found)
        end
      end.not_to change { [ Seat.count, StepIn.count ] }
    end

    it "redirects a revealed phase for a power with no seat to the open phase's confirmation, and writes nothing" do
      game.current_phase.reveal!

      expect { confirm }.not_to change { [ Seat.count, StepIn.count ] }
      expect(host.response).to have_http_status(:see_other)
      expect(location_path).to eq("/games/#{id}/host/seats/turkey/phases/2/step-in")
      host.get confirmation
      expect(host.response).to have_http_status(:see_other)
      host.follow_redirect!
      expect(page.at_css(".banner--info").text).to include("already revealed")
      expect(page.at_css(".confirm input[name=unheld]")).to be_present
    end

    describe "a phase revealed between the page's check and the write" do
      def reveal_before_write
        allow_any_instance_of(Game).to receive(:step_in!).and_wrap_original do |original, *args, **options|
          yield
          original.call(*args, **options)
        end
      end

      it "writes nothing and sends the host to the open phase's confirmation with the revealed banner" do
        reveal_before_write { Phase.find_by!(game_id: game.id, number: 1).reveal! }

        expect { confirm }.not_to change { [ Seat.count, StepIn.count ] }
        expect(host.response).to have_http_status(:see_other)
        expect(location_path).to eq("/games/#{id}/host/seats/turkey/phases/2/step-in")
        host.follow_redirect!
        expect(page.at_css(".banner--info").text).to include("That phase was already revealed. Check the new phase and confirm again.")
      end

      it "gives the game-over answer when that reveal ended the game" do
        centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
        reveal_before_write do
          reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |c| [ c, :england ] })
        end

        expect { confirm }.not_to change { [ Seat.count, StepIn.count ] }
        expect(host.response).to have_http_status(:see_other)
        expect(location_path).to eq("/games/#{id}/host")
      end
    end

    it "gives an over game the game-over answer and writes nothing" do
      centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
      reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |c| [ c, :england ] })
      expect(game.over?).to be(true)

      expect { confirm }.not_to change { [ Seat.count, StepIn.count ] }
      expect(host.response).to have_http_status(:see_other)
      expect(location_path).to eq("/games/#{id}/host")
    end
  end

  describe "signing in to an unheld seat (AC-4.11)" do
    before { confirm }

    it "never makes the seat the visitor's own" do
      forged = open_session
      forged.cookies["seat_#{id}"] = "junk"
      others = [ [ open_session, { token: "" } ], [ open_session, {} ], [ forged, { token: "" } ],
                 [ open_session, { token: game.take_seat!("france").last } ] ]
      others.each do |session, params|
        session.get "/games/#{id}/seat-link", params: params
        expect(session.response.status).to be_in([ 302, 303, 404 ])
        session.get "/games/#{id}"
        expect(Nokogiri::HTML5(session.response.body).at_css("h1").text).not_to eq("You hold Turkey")
      end
      expect(game.seat_for("")).to be_nil
      expect(game.seat_for(nil)).to be_nil
    end

    it "does not let a step-in cookie from a browser not signed in as the host reach the seat" do
      row = StepIn.last
      browser = open_session
      browser.cookies["step_in_#{id}"] = row.id.to_s
      browser.get screen
      expect(browser.response).to have_http_status(:not_found)
      browser.get "/games/#{id}"
      expect(browser.response).to have_http_status(:not_found)
    end
  end

  describe "reissuing an unheld seat (AC-4.9)" do
    before do
      confirm
      host.put screen, params: { orders: { "ank" => hold(:turkey, :ank) }, submit: "1" }
    end

    it "has the unheld copy on the confirmation page, and the held copy for a held seat" do
      host.get "/games/#{id}/host/seats/turkey/reissue"

      expect(host.response).to have_http_status(:ok)
      text = page.at_css(".confirm").text.squish
      expect(text).to include("Nobody holds this seat. The orders you entered for this phase are deleted with the reissue. Show the new QR code to the player who takes it.")
      expect(text).not_to include("The phone that holds this seat loses it")

      game.take_seat!("france")
      host.get "/games/#{id}/host/seats/france/reissue"
      expect(page.at_css(".confirm").text).to include("The phone that holds this seat loses it at once.")
    end

    it "gives the seat a token and held_since, deletes its orders and submission, records it and shows the QR" do
      turkey = game.seats.find_by!(power: "turkey")
      expect(turkey.submitted?(game.current_phase)).to be(true)

      expect { host.post "/games/#{id}/host/seats/turkey/reissue" }.to change(game.reissue_history, :count).by(1)
      expect(host.response).to have_http_status(:found)
      host.follow_redirect!
      expect(page.at_css(".qr-card__link").text).to include("seat-link?token=")

      turkey.reload
      expect(turkey).to be_held
      expect(turkey.token_digest).to be_present
      expect(turkey.orders_for(game.current_phase)).to be_empty
      expect(turkey.submitted?(game.current_phase)).to be(false)
      host.get "/games/#{id}/host"
      row = page.css("#seat-status .seat-status__row").find { |r| r["data-power"] == "turkey" }
      expect(row.at_css(".seat-status__state").text).to eq("Not submitted")
    end
  end

  describe "a step-in into an unheld seat ends when the seat becomes held (AC-4.15)" do
    it "draws no bar, makes the orders page the stranger response, and tells the player nothing about it" do
      confirm
      host.put screen, params: { orders: { "ank" => hold(:turkey, :ank) } }
      host.get "/games/#{id}/host"
      expect(page.text).to include("Still stepped into Turkey's seat.")

      host.post "/games/#{id}/host/seats/turkey/reissue"
      host.follow_redirect!
      token = page.at_css(".qr-card__link").text[/token=([^\s&]+)/, 1]
      expect(token).to be_present

      host.get "/games/#{id}/host"
      expect(host.response).to have_http_status(:ok)
      expect(page.text).not_to include("Still stepped into")
      expect(page.text).not_to include("Leave Turkey's seat")

      host.get screen
      expect(host.response).to have_http_status(:not_found)

      phone = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
      phone.get "/games/#{id}"
      expect(phone.response).to have_http_status(:ok)
      expect(Nokogiri::HTML5(phone.response.body).text).not_to include("The host entered your orders")
    end

    it "still tells the player of a step-in made after the seat became held" do
      confirm
      token = game.reissue_seat!(game.seats.find_by!(power: "turkey"))
      expect { confirm("turkey", unheld: false) }.to change(StepIn, :count).by(1)

      phone = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
      phone.get "/games/#{id}"
      expect(Nokogiri::HTML5(phone.response.body).text).to include("The host entered your orders at")
      host.get screen
      expect(host.response).to have_http_status(:ok)
    end
  end

  describe "a held seat (AC-4.10)" do
    it "is spec 026: a row, the owner's notice and the bar words" do
      france, token = game.take_seat!("france")
      expect { confirm("france", unheld: false) }.to change(StepIn, :count).by(1)
      expect(location_path).to eq("/games/#{id}/host/seats/france/phases/1/orders")
      host.get "/games/#{id}/host/seats/france/phases/1/orders"
      expect(page.at_css(".banner--warning").text).to include("Acting as France. What you save here is France's, and France is told.")

      phone = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: token } }
      phone.get "/games/#{id}"
      expect(Nokogiri::HTML5(phone.response.body).text).to include("The host entered your orders at")
      expect(france.reload.step_in_times(game.current_phase).size).to eq(1)
    end
  end
end
