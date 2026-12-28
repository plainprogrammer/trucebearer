require "rails_helper"
require_relative "../support/rules_helpers"

# Every request for something a retired game no longer takes (docs/behavior/phase-lifecycle.md, "Retiring a game").
RSpec.describe "Writing to a retired game over HTTP", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:france_phone) { open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } } }
  let(:retired_sentence) { "This game was retired. Your orders were not saved." }

  def url(path) = "http://www.example.com#{path}"

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def banners(session = host) = page(session).css(".banner").map { |banner| banner.text.squish }

  def stranger_page?(response) = response.status == 404 && response.body.include?("We can't find that page.")

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  # Everything a write could change, the game's row aside: the retirement itself writes that.
  def written
    [ Phase, Seat, SavedOrder, Submission, StepIn, Reissue, PositionEdit, BoardFlag, Reopening, Draw ].map { |model| model.order(:id).map(&:attributes) }
  end

  # Phase 1 revealed, phase 2 open with France's saved order and flag.
  before do
    france.save_orders!(game.open_phase, { "par" => hold(:france, :par) })
    game.open_phase.reveal!
    france.save_orders!(game.open_phase, { "par" => hold(:france, :par) })
    game.flag_board!(france, 2, "Belgium")
  end

  describe "a seat" do
    it "gets the retired 409 for a save left open, whatever it sends and for any phase" do
      france_phone
      game.retire!
      before = written
      bodies = [ { orders: { par: "" } }, { orders: { par: hold(:france, :par) }, submit: "1" }, { submit: "1" }, { orders: "x" } ]

      [ 1, 2 ].product(bodies).each do |number, params|
        france_phone.put "/games/#{id}/phases/#{number}/orders", params: params

        expect(france_phone.response).to have_http_status(:conflict), "#{number} #{params}"
        body = page(france_phone)
        expect(body.at_css("title").text).to start_with("Game retired")
        expect(banners(france_phone)).to eq([ "Error: #{retired_sentence}" ])
        expect(body.css("main a.button").map { |a| [ a.text.strip, a["href"] ] }).to eq([ [ "Go to your seat", "/games/#{id}" ] ])
        expect(france_phone.response.body).not_to include("&quot;hold&quot;")
      end
      expect(written).to eq(before)
    end

    it "is sent from its order screen and picker to its seat page, and from a revealed phase's to its results" do
      game.retire!

      [ "/games/#{id}/phases/2/orders", "/games/#{id}/phases/2/orders/par" ].each do |path|
        france_phone.get path
        expect(france_phone.response).to have_http_status(:see_other), path
        expect(france_phone.response.location).to eq(url("/games/#{id}")), path
      end
      [ "/games/#{id}/phases/1/orders", "/games/#{id}/phases/1/orders/par" ].each do |path|
        france_phone.get path
        expect(france_phone.response.location).to eq(url("/games/#{id}/phases/1/results")), path
      end
    end

    it "is told the game was retired when it flags the board, however long the note" do
      england = game.seats.find_by(power: "england")
      game.retire!
      before = written

      [ "Holland", "x" * (BoardFlag::NOTE_LIMIT + 1) ].each do |note|
        host.post "/games/#{id}/phases/2/board-flag", params: { flag: { note: note } }

        expect(host.response).to have_http_status(:see_other)
        expect(host.response.location).to eq(url("/games/#{id}"))
        expect(host.flash[:banner]).to include("text" => "This game was retired. Nothing was sent to the host.")
      end
      expect(written).to eq(before)
      expect(england).to be_present
    end
  end

  describe "the host" do
    it "loses a step-in: its addresses are the stranger response, no page draws the bar and leaving still works" do
      host.post "/games/#{id}/host/seats/france/phases/2/step-in"
      stepped = "/games/#{id}/host/seats/france/phases/2/orders"
      host.get stepped
      expect(host.response).to have_http_status(:ok)
      game.retire!

      [ [ :get, stepped ], [ :get, "#{stepped}/par" ], [ :put, stepped ] ].each do |verb, path|
        host.public_send(verb, path)
        expect(stranger_page?(host.response)).to be(true), "#{verb} #{path}"
      end
      [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
        host.get path
        expect(host.response.body).not_to include("Still stepped into"), path
      end
      host.delete "/games/#{id}/host/seats/france/step-in"
      expect(host.response).to have_http_status(:see_other)
    end

    it "is sent to the host page, with no banner, from everything that plays" do
      flag = BoardFlag.sole
      game.retire!
      before = written
      position = "/games/#{id}/host/phases/2/position"
      requests = [
        [ :get, "/games/#{id}/host/phases/2/reveal" ], [ :post, "/games/#{id}/host/phases/2/reveal" ],
        [ :get, "/games/#{id}/host/phases/1/reopen" ], [ :post, "/games/#{id}/host/phases/1/reopen" ],
        [ :get, "/games/#{id}/host/phases/1/draw" ], [ :post, "/games/#{id}/host/phases/1/draw" ],
        [ :get, "/games/#{id}/host/seats/france/phases/2/step-in" ], [ :post, "/games/#{id}/host/seats/france/phases/2/step-in" ],
        [ :get, "/games/#{id}/host/seats/france/reissue" ], [ :post, "/games/#{id}/host/seats/france/reissue" ],
        [ :get, position ], [ :get, "#{position}/units/new" ], [ :post, "#{position}/units" ], [ :get, "#{position}/units/lon" ],
        [ :patch, "#{position}/units/lon" ], [ :delete, "#{position}/units/lon" ], [ :get, "#{position}/owners" ], [ :put, "#{position}/owners" ],
        [ :get, "#{position}/date" ], [ :put, "#{position}/date" ],
        [ :post, "/games/#{id}/host/phases/2/board-flags/#{flag.id}/dismiss" ],
        [ :get, "/games/#{id}/host/close" ], [ :post, "/games/#{id}/host/close" ]
      ]

      requests.each do |verb, path|
        host.public_send(verb, path)

        expect(host.response).to have_http_status(:see_other), "#{verb} #{path}: #{host.response.status}"
        expect(host.response.location).to eq(url("/games/#{id}/host")), "#{verb} #{path}"
        expect(host.flash[:banner]).to be_nil, "#{verb} #{path}"
      end
      expect(written).to eq(before)
    end

    it "still shows the one-time code of a seat it reissued just before" do
      host.post "/games/#{id}/host/seats/france/reissue"
      game.retire!

      host.follow_redirect!

      expect(host.response).to have_http_status(:ok)
      expect(page.at_css("svg")).to be_present
    end
  end

  describe "a page left open for a phase that a reopening removed before the retirement" do
    before do
      france_phone
      host
      game.reopen_latest!(1) # phase 2 goes
      game.retire!
    end

    it "gives a seat's save the retired 409 and its board flag the retired sentence" do
      before = written

      france_phone.put "/games/#{id}/phases/2/orders", params: { orders: { par: "" } }

      expect(france_phone.response).to have_http_status(:conflict)
      expect(banners(france_phone)).to eq([ "Error: #{retired_sentence}" ])

      france_phone.post "/games/#{id}/phases/2/board-flag", params: { flag: { note: "Holland" } }

      expect(france_phone.response).to have_http_status(:see_other)
      expect(france_phone.flash[:banner]).to include("text" => "This game was retired. Nothing was sent to the host.")
      expect(written).to eq(before)
    end

    it "sends the host to the host page, with no banner" do
      before = written
      position = "/games/#{id}/host/phases/2/position"
      requests = [
        [ :get, "/games/#{id}/host/phases/2/reveal" ], [ :post, "/games/#{id}/host/phases/2/reveal" ],
        [ :get, "/games/#{id}/host/phases/2/reopen" ], [ :post, "/games/#{id}/host/phases/2/reopen" ],
        [ :get, "/games/#{id}/host/phases/2/draw" ], [ :post, "/games/#{id}/host/phases/2/draw" ],
        [ :get, "/games/#{id}/host/seats/france/phases/2/step-in" ], [ :post, "/games/#{id}/host/seats/france/phases/2/step-in" ],
        [ :get, position ], [ :post, "#{position}/units" ], [ :put, "#{position}/owners" ], [ :put, "#{position}/date" ],
        [ :post, "/games/#{id}/host/phases/2/board-flags/1/dismiss" ]
      ]

      requests.each do |verb, path|
        host.public_send(verb, path)

        expect(host.response).to have_http_status(:see_other), "#{verb} #{path}: #{host.response.status}"
        expect(host.response.location).to eq(url("/games/#{id}/host")), "#{verb} #{path}"
        expect(host.flash[:banner]).to be_nil, "#{verb} #{path}"
      end
      expect(written).to eq(before)
    end
  end

  it "sends a reload of a reissue's one-time page, its code already shown, to the host page with no advice to reissue" do
    host.post "/games/#{id}/host/seats/france/reissue"
    host.follow_redirect!
    game.retire!

    host.get "/games/#{id}/host/seats/france/qr"

    expect(host.response.location).to eq(url("/games/#{id}/host"))
    expect(host.flash[:notice]).to be_nil
  end

  it "answers its old join code as unknown on every join route, and takes no seat" do
    code = game.join_code
    game.retire!
    guest = open_session

    guest.get "/join/#{code}"
    expect(guest.response).to have_http_status(:not_found)
    guest.post "/join", params: { code: code }
    expect(guest.response).to have_http_status(:unprocessable_content)
    expect { guest.post "/join/#{code}/seat", params: { power: "italy" } }.not_to change(Seat, :count)
    expect(guest.response).to have_http_status(:unprocessable_content)
  end

  # The retirement lands after the request's own checks and before its write: the model method being called retires the game first.
  describe "a write that loses the race with the retirement" do
    def retire_first(model, method)
      allow_any_instance_of(model).to receive(method).and_wrap_original do |original, *args, **options|
        Game.find(game.id).retire!
        original.call(*args, **options)
      end
    end

    it "gives a save the retired 409 and stores nothing" do
      france_phone
      before = written
      retire_first(Seat, :save_orders!)

      france_phone.put "/games/#{id}/phases/2/orders", params: { orders: { par: "" } }

      expect(france_phone.response).to have_http_status(:conflict)
      expect(banners(france_phone)).to eq([ "Error: #{retired_sentence}" ])
      expect(written).to eq(before)
    end

    it "gives a board flag the retired sentence" do
      before = written
      retire_first(Game, :flag_board!)

      host.post "/games/#{id}/phases/2/board-flag", params: { flag: { note: "Holland" } }

      expect(host.response).to have_http_status(:see_other)
      expect(host.flash[:banner]).to include("text" => "This game was retired. Nothing was sent to the host.")
      expect(written).to eq(before)
    end

    {
      "a reveal" => [ Phase, :reveal!, :post, "host/phases/2/reveal", {} ],
      "a draw" => [ Game, :declare_draw!, :post, "host/phases/1/draw", {} ],
      "a reopening" => [ Game, :reopen_latest!, :post, "host/phases/1/reopen", {} ],
      "a step-in" => [ Game, :step_in!, :post, "host/seats/france/phases/2/step-in", {} ],
      "a reissue" => [ Game, :reissue_seat!, :post, "host/seats/france/reissue", {} ],
      "a board edit" => [ Game, :edit_position!, :put, "host/phases/2/position/owners", { owner: { center: "bel", power: "germany" } } ],
      "closing joining" => [ Game, :close_joining!, :post, "host/close", {} ]
    }.each do |name, (model, method, verb, path, params)|
      it "sends #{name} to the host page with no banner and writes nothing" do
        host
        before = written
        retire_first(model, method)

        host.public_send(verb, "/games/#{id}/#{path}", params: params)

        expect(host.response.status).to be_between(302, 303), "#{name}: #{host.response.status}"
        expect(host.response.location).to eq(url("/games/#{id}/host"))
        expect(host.flash[:banner]).to be_nil
        expect(written).to eq(before)
        expect(game.reload).to be_retired
      end
    end

    it "sends a dismissal to the host page with no banner and leaves the flag open" do
      flag = BoardFlag.sole
      host
      before = written
      retire_first(Game, :dismiss_board_flag!)

      host.post "/games/#{id}/host/phases/2/board-flags/#{flag.id}/dismiss"

      expect(host.response.location).to eq(url("/games/#{id}/host"))
      expect(host.flash[:banner]).to be_nil
      expect(written).to eq(before)
    end

    it "gives a join the closed-game answer and makes no seat" do
      code = game.join_code
      retire_first(Game, :take_seat!)
      joiner = open_session

      expect { joiner.post "/join/#{code}/seat", params: { power: "italy" } }.not_to change(Seat, :count)

      expect(joiner.response).to have_http_status(:unprocessable_content)
      expect(joiner.response.body).to include("open for joining")
    end

    it "gives a stepped-in save the retired 409 and stores nothing" do
      host.post "/games/#{id}/host/seats/france/phases/2/step-in"
      before = written
      retire_first(Seat, :save_orders!)

      host.put "/games/#{id}/host/seats/france/phases/2/orders", params: { orders: { par: "" } }

      expect(host.response).to have_http_status(:conflict)
      expect(banners).to eq([ "Error: #{retired_sentence}" ])
      expect(written).to eq(before)
    end

    it "says only that the phase was revealed when the retirement lands before the banner" do
      host
      allow_any_instance_of(Phase).to receive(:reveal!).and_wrap_original do |original|
        original.call.tap { Game.find(game.id).retire! }
      end

      host.post "/games/#{id}/host/phases/2/reveal"

      expect(host.flash[:banner]).to include("text" => "#{game.phases.find_by!(number: 2).title} was revealed.")
    end

    it "gives a draw no banner when the retirement lands as the draw is checked" do
      host
      retire_first(Game, :draw_refusal)

      host.post "/games/#{id}/host/phases/1/draw"

      expect(host.response.location).to eq(url("/games/#{id}/host"))
      expect(host.flash[:banner]).to be_nil
    end
  end
end
