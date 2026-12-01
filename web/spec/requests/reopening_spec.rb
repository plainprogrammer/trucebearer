require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 047 Stories 1 to 3 over HTTP: the host's confirmation and reopening, who may reach them, what every phone is told, and where a phone
# that was on a page the reopening takes away is sent.
RSpec.describe "Reopening a revealed phase", type: :request do
  include RulesHelpers
  include ActiveSupport::Testing::TimeHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:england) { game.seats.find_by(power: "england") }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:phase1) { game.phases.find_by(number: 1) }
  let(:phase2) { game.phases.find_by(number: 2) }
  let(:reopen_path) { "/games/#{id}/host/phases/1/reopen" }

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def stranger_page?(response) = response.status == 404 && response.body.include?("We can't find that page.")

  def hold(power, at) = json_of(rules_order(:hold, power, at))

  def phone = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } }

  def banners(session = host) = page(session).css(".banner").map { |banner| banner.text.squish }

  # Phase 1 revealed with England's and France's holds; phase 2 open with three saved orders, a step-in and a board change.
  def reveal_first!
    england.save_orders!(phase1, { "lon" => hold(:england, :lon) }, submit: true)
    france.save_orders!(phase1, { "par" => hold(:france, :par) }, submit: true)
    phase1.reveal!
  end

  def fill_second!
    england.save_orders!(phase2, { "lon" => hold(:england, :lon), "edi" => hold(:england, :edi) }, submit: true)
    france.save_orders!(phase2, { "par" => hold(:france, :par) })
    StepIn.record!(phase: phase2, seat: france)
    game.edit_position!(2, { "action" => "date_set", "to_season" => "fall", "to_year" => 1902 })
  end

  def raw(kind) = ActionCable.server.pubsub.broadcasts("#{kind}:#{id}")

  describe "the confirmation (Story 2)" do
    before do
      reveal_first!
      fill_second!
    end

    it "is the danger confirmation, names the phase, gives the count and writes nothing (AC-2.1, AC-2.7)" do
      host.get reopen_path

      expect(host.response).to have_http_status(:ok)
      expect(page.at_css("h1").text).to eq("Reopen Spring 1901 · Movement")
      expect(page.at_css(".confirm .button--danger").text).to eq("Reopen Spring 1901 · Movement")
      expect(page.text).to include("It holds 3 saved orders, 1 step-in and 1 board change.")
      expect(page.text).to include("The results come off every phone").and include("Fall 1902 · Movement will be removed.")
      expect(page.text).to include("Every phone is told").and include("To fix only the board, use Edit the board on the open phase instead")
      expect(page.css(".confirm a").map(&:text)).to include("Back")
      expect(host.response.headers["Cache-Control"]).to include("no-store")
      expect(host.response.headers["Set-Cookie"].to_s).not_to include("step_in")
      expect([ Reopening.count, game.phases.count, SavedOrder.count ]).to eq([ 0, 2, 5 ])
    end

    it "shows no order, province, seat or submitted state: the count is a total (AC-2.3)" do
      host.get reopen_path

      body = page.at_css(".confirm").text
      expect(body).not_to match(/England|France|Submitted|\blon\b|\bpar\b|\bhold\b/i)
    end

    it "says nothing was saved when nothing was, and counts one in the singular (AC-2.2)" do
      SavedOrder.where(phase_id: phase2.id).destroy_all
      StepIn.where(phase_id: phase2.id).delete_all
      PositionEdit.where(phase_id: phase2.id).delete_all
      host.get reopen_path
      expect(page.text).to include("Nothing has been saved in it, so nothing is lost.")

      england.save_orders!(phase2, { "lon" => hold(:england, :lon) })
      host.get reopen_path
      expect(page.text).to include("It holds 1 saved order.")

      game.reissue_seat!(france)
      host.get reopen_path
      expect(page.text).to include("It holds 1 saved order and 1 reissue.")
    end
  end

  describe "the reopening (Story 1)" do
    before do
      reveal_first!
      fill_second!
    end

    it "takes the reveal back, removes the next phase and tells the host in a banner (AC-1.1)" do
      host.post reopen_path

      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to eq("http://www.example.com/games/#{id}/host")
      expect(game.phases.pluck(:number)).to eq([ 1 ])
      expect(game.open_phase).to eq(phase1)
      expect(SavedOrder.pluck(:phase_id).uniq).to eq([ phase1.id ])
      host.follow_redirect!
      expect(banners).to include("Spring 1901 · Movement is open again. Fall 1902 · Movement was removed.")
      expect(page.at_css(".phase-header__title").text).to eq("Spring 1901 · Movement")
    end

    it "refuses an earlier phase, an open phase and a repeat with a banner, and changes nothing (AC-1.2, AC-1.3, AC-1.3a, AC-1.6)" do
      second_reveal = game.phases.find_by(number: 2)
      second_reveal.reveal!

      host.post reopen_path # phase 1 is no longer the latest revealed phase
      expect(host.response).to have_http_status(:see_other)
      host.follow_redirect!
      expect(banners).to include("Only the latest revealed phase can be reopened.")

      host.post "/games/#{id}/host/phases/3/reopen" # the open phase
      host.follow_redirect!
      expect(banners).to include("That phase isn't revealed, so there is nothing to reopen.")

      host.post "/games/#{id}/host/phases/2/reopen"
      expect(host.response).to have_http_status(:see_other)
      host.post "/games/#{id}/host/phases/2/reopen" # a second tap
      host.follow_redirect!
      expect(banners).to include("That phase isn't revealed, so there is nothing to reopen.")
      host.post reopen_path # the open phase is itself reopened: the chain
      host.follow_redirect!
      expect(banners).to include("Reveal Fall 1902 · Movement again before reopening an earlier phase.")
      expect(Reopening.count).to eq(1)
    end

    it "gives the stranger response for a later, unknown or malformed number (AC-1.3)" do
      [ "9", "0", "01", "1.5", "abc" ].each do |number|
        host.post "/games/#{id}/host/phases/#{number}/reopen"
        expect(stranger_page?(host.response)).to be(true), number
        host.get "/games/#{id}/host/phases/#{number}/reopen"
        expect(stranger_page?(host.response)).to be(true), number
      end
      expect(Reopening.count).to eq(0)
    end
  end

  describe "a game with no revealed phase (AC-1.4)" do
    it "offers no entry, and the routes answer as for an open phase" do
      other = create_game(power: "england")
      other.session.get "/games/#{other.game.public_id}/host"
      expect(Nokogiri::HTML5(other.session.response.body).css("a").map { |a| a["href"].to_s }.grep(/reopen/)).to be_empty

      other.session.get "/games/#{other.game.public_id}/host/phases/1/reopen"
      expect(other.session.response).to have_http_status(:see_other)
      other.session.follow_redirect!
      expect(Nokogiri::HTML5(other.session.response.body).css(".banner").map { |b| b.text.squish }).to include("That phase isn't revealed, so there is nothing to reopen.")
    end
  end

  describe "who may (Story 3)" do
    before { reveal_first! }

    it "gives the stranger response, and writes nothing, to a seat, no cookie, a junk cookie and another game's host (AC-3.1)" do
      other = create_game(power: "france")
      [ phone, open_session, junk_session(id), other.session, seat_only_session(created) ].each do |session|
        session.get reopen_path
        expect(stranger_page?(session.response)).to be(true)
        session.post reopen_path
        expect(stranger_page?(session.response)).to be(true)
      end
      expect(Reopening.count).to eq(0)
      expect(game.open_phase.number).to eq(2)
    end

    it "puts no link to it on a seat page or an order screen (AC-3.1)" do
      [ "/games/#{id}", "/games/#{id}/phases/2/orders" ].each do |path|
        phone.get path
        expect(page(phone).css("a").map { |a| a["href"].to_s }.grep(/reopen/)).to be_empty, path
      end
    end

    it "refuses a POST without a form token (AC-3.2)" do
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      refused = begin
        host.post reopen_path
        host.response.status == 422
      rescue ActionController::InvalidAuthenticityToken
        true
      end

      expect(refused).to be(true)
      expect(Reopening.count).to eq(0)
    ensure
      ActionController::Base.allow_forgery_protection = original
    end

    it "offers the entry on the host page for the latest revealed phase only (D3)" do
      host.get "/games/#{id}/host"
      links = page.css("a").select { |a| a["href"].to_s.end_with?("/reopen") }
      expect(links.map { |a| a["href"] }).to eq([ reopen_path ])
      expect(links.first.text).to eq("Reopen Spring 1901 · Movement")
    end
  end

  describe "everyone is told (D6, AC-3.3, AC-3.5)" do
    before do
      reveal_first!
      fill_second!
    end

    it "shows every seat, and the host page, one warning with the time, and no stranger (AC-3.3)" do
      travel_to(Time.utc(2026, 12, 1, 20, 47)) { host.post reopen_path }
      france_phone = phone
      expected = "Warning: The host reopened Spring 1901 · Movement at 8:47 PM UTC. Your orders for it are still saved, and you can change them until the host reveals it again."

      [ "/games/#{id}", "/games/#{id}/phases/1/orders" ].each do |path|
        france_phone.get path
        expect(banners(france_phone)).to include(expected), path
        expect(page(france_phone).at_css(".banner--warning time")["datetime"]).to eq("2026-12-01T20:47:00Z") if path.end_with?(id)
      end
      host.get "/games/#{id}/host"
      expect(banners).to include("Warning: The host reopened Spring 1901 · Movement at 8:47 PM UTC. Orders are still saved, and you can change them until the host reveals it again.")
      stranger = open_session
      stranger.get "/games/#{id}"
      expect(stranger_page?(stranger.response)).to be(true)
    end

    it "shows the later time after a second reopening, and nothing after the phase is revealed again (AC-3.3)" do
      travel_to(Time.utc(2026, 12, 1, 20, 47)) { host.post reopen_path }
      phase1.reload.reveal!
      travel_to(Time.utc(2026, 12, 1, 21, 10)) { host.post reopen_path }
      france_phone = phone
      france_phone.get "/games/#{id}"
      expect(banners(france_phone).grep(/reopened/).first).to include("9:10 PM UTC")

      phase1.reload.reveal!
      france_phone.get "/games/#{id}"
      expect(banners(france_phone).grep(/reopened/)).to be_empty
    end

    it "sends exactly one content-free refresh and one status message, and nothing for a refusal (AC-3.5)" do
      host.post reopen_path
      expect(raw("results").size).to eq(2) # the reveal's and the reopening's, the same bytes
      expect(raw("results").uniq.size).to eq(1)
      expect(Nokogiri::HTML5.fragment(JSON.parse(raw("results").last)).children.first.attributes.keys).to eq([ "action" ])
      before = [ raw("results").size, raw("seat_status").size ]
      host.post reopen_path # refused: the open phase
      expect([ raw("results").size, raw("seat_status").size ]).to eq(before)
    end

    it "stores the reopening and the usual redirect when the cable fails, and logs a warning with the class only for each message (AC-3.5)" do
      allow(Turbo::StreamsChannel).to receive(:broadcast_stream_to).and_raise(StandardError, "secret detail")
      warnings = []
      allow(Rails.logger).to receive(:warn) { |message| warnings << message }

      host.post reopen_path

      expect(host.response).to have_http_status(:see_other)
      expect(game.open_phase).to eq(phase1)
      expect(warnings).to match_array([ "seat status broadcast failed: StandardError", "results broadcast failed: StandardError" ])
    end
  end

  describe "a phone on a page the reopening takes away (D7, AC-3.6, AC-3.7)" do
    before do
      reveal_first!
      fill_second!
    end

    it "sends a seat on the next phase's order screen or picker to its seat page, and anyone else to the stranger page (AC-3.7)" do
      france_phone = phone
      host.post reopen_path

      [ "/games/#{id}/phases/2/orders", "/games/#{id}/phases/2/orders/par", "/games/#{id}/phases/7/orders" ].each do |path|
        france_phone.get path
        expect(france_phone.response).to have_http_status(:see_other), path
        expect(france_phone.response.location).to eq("http://www.example.com/games/#{id}"), path
        expect(france_phone.response.headers["Cache-Control"]).to include("no-store"), path
      end
      france_phone.get "/games/#{id}/phases/01/orders"
      expect(stranger_page?(france_phone.response)).to be(true) # a malformed number is never a later one
      open_session.tap { |s| s.get "/games/#{id}/phases/2/orders" }.then { |s| expect(stranger_page?(s.response)).to be(true) }
      france_phone.put "/games/#{id}/phases/2/orders", params: { orders: { "par" => hold(:france, :par) } }
      expect(stranger_page?(france_phone.response)).to be(true)
      expect(SavedOrder.where(phase_id: phase1.id).count).to eq(2)
    end

    it "sends a seat and the host from the reopened phase's results page to their own pages, and keeps a stranger out (AC-3.6)" do
      france_phone = phone
      host.post reopen_path

      france_phone.get "/games/#{id}/phases/1/results"
      expect(france_phone.response).to have_http_status(:see_other)
      expect(france_phone.response.location).to eq("http://www.example.com/games/#{id}")
      host.get "/games/#{id}/host/phases/1/results"
      expect(host.response).to have_http_status(:see_other)
      expect(host.response.location).to eq("http://www.example.com/games/#{id}/host")
      stranger = open_session
      stranger.get "/games/#{id}/phases/1/results"
      expect(stranger_page?(stranger.response)).to be(true)
    end

    it "keeps the results page of an open phase that was never reopened the stranger response (AC-3.6)" do
      france_phone = phone
      france_phone.get "/games/#{id}/phases/2/results"
      expect(stranger_page?(france_phone.response)).to be(true)
    end
  end

  describe "the writers that meet the removed phase (AC-3.8)" do
    before do
      reveal_first!
      fill_second!
    end

    it "sends a stale reveal to the host page with the taken-back banner, and a stale step-in to its confirmation" do
      stale = game.open_phase
      host.post reopen_path
      allow_any_instance_of(RevealsController).to receive(:find_open_or_redirect) { |controller| controller.instance_variable_set(:@phase, stale) }

      host.post "/games/#{id}/host/phases/2/reveal"
      host.follow_redirect!
      expect(banners).to include("That phase was taken back.")
      expect(game.phases.count).to eq(1)
    end

    it "gives a seat's stale save the 409 page with the taken-back sentence, and saves nothing" do
      stale = game.open_phase
      host.post reopen_path
      allow_any_instance_of(SeatOrdersController).to receive(:find_phase_or_stranger) { |controller| controller.instance_variable_set(:@phase, stale) }
      france_phone = phone

      france_phone.put "/games/#{id}/phases/2/orders", params: { orders: { "par" => hold(:france, :par) } }

      expect(france_phone.response).to have_http_status(:conflict)
      expect(page(france_phone).text).to include("That phase was taken back. Your orders were not saved.")
      expect(SavedOrder.where(phase_id: phase1.id).count).to eq(2)
    end
  end

  describe "correcting the reopened phase (Story 4)" do
    before do
      reveal_first!
      host.post reopen_path
    end

    it "keeps the saved orders and submissions; a changed order withdraws the submission, an unchanged seat still reads Submitted (AC-4.1, AC-4.5)" do
      france_phone = phone
      france_phone.get "/games/#{id}/phases/1/orders"
      expect(france_phone.response).to have_http_status(:ok)
      expect(page(france_phone).css(".unit-row__order").map { |row| row.text.squish }).to include("Hold")
      statuses = lambda do |session|
        session.get "/games/#{id}"
        page(session).css("#seat-status li").to_h { |row| [ row["data-power"], row.text.squish ] }
      end
      expect(statuses.call(france_phone)).to include("england" => "England Submitted", "france" => "France Submitted")

      england.save_orders!(phase1.reload, { "lon" => json_of(move(:england, :lon, :nth)) })

      expect(statuses.call(france_phone)).to include("england" => "England Not submitted", "france" => "France Submitted")
    end

    it "lets the host step in for a new, recorded step-in and save France's order (AC-4.2)" do
      host.post "/games/#{id}/host/seats/france/phases/1/step-in"
      host.put "/games/#{id}/host/seats/france/phases/1/orders", params: { orders: { "par" => json_of(move(:france, :par, :bur)) }, submit: "1" }
      expect(host.response).to have_http_status(:see_other)
      expect(france.orders_for(phase1.reload)["par"].to_h["type"]).to eq("move")
      expect(StepIn.where(phase_id: phase1.id).count).to eq(1)
    end

    it "lets the host edit the board of the reopened phase, which clears orders when units move (AC-4.3)" do
      host.get "/games/#{id}/host/phases/1/position"
      expect(host.response).to have_http_status(:ok)

      game.edit_position!(1, { "action" => "unit_removed", "province" => "par" })

      expect(SavedOrder.where(phase_id: phase1.id).count).to eq(0)
      expect(PositionEdit.where(phase_id: phase1.id).count).to eq(1)
    end

    it "shows the results of the phase on no page until it is revealed again (AC-4.4)" do
      host.get "/games/#{id}/host"
      expect(page.css("[data-results]")).to be_empty
      france_phone = phone
      france_phone.get "/games/#{id}"
      expect(page(france_phone).css("[data-results]")).to be_empty
    end
  end

  it "sends a stale step-in confirmation for the removed phase to the open phase's confirmation, with the taken-back banner (AC-3.8)" do
    reveal_first!
    fill_second!
    stale = game.open_phase
    host.post reopen_path
    allow_any_instance_of(StepInsController).to receive(:find_phase_or_redirect) { |controller| controller.instance_variable_set(:@phase, stale) }

    host.post "/games/#{id}/host/seats/france/phases/2/step-in"

    expect(host.response).to have_http_status(:see_other)
    host.follow_redirect!
    expect(banners).to include(a_string_matching(/That phase was taken back/))
    expect(StepIn.where(phase_id: phase1.id).count).to eq(0)
  end

  it "keeps the old token of a reissued seat dead after the reopening: a reissue is recorded, not undone (AC-2.5)" do
    reveal_first!
    new_token = game.reissue_seat!(france)
    host.post reopen_path

    old = open_session
    old.get "/games/#{id}/seat-link", params: { token: france_and_token.last }
    expect(stranger_page?(old.response)).to be(true)
    fresh = open_session
    fresh.get "/games/#{id}/seat-link", params: { token: new_token }
    expect(fresh.response).to have_http_status(:found).or have_http_status(:see_other)
  end

  it "sends exactly one status message and one refresh, with no count, number or title in either (AC-3.5)" do
    reveal_first!
    fill_second!
    before = [ raw("results").size, raw("seat_status").size ]
    host.post reopen_path

    expect([ raw("results").size, raw("seat_status").size ]).to eq([ before.first + 1, before.last + 1 ])
    expect(JSON.parse(raw("results").last)).to eq(%(<turbo-stream action="refresh"></turbo-stream>)) # nothing in it at all
    expect(raw("seat_status").last).not_to match(/Fall|Spring|saved order|removed|Movement/) # the seven states, as always
  end

  it "shows the host page no reopen entry while the open phase is itself reopened (AC-1.3a)" do
    reveal_first!
    game.phases.find_by(number: 2).reveal!
    host.post "/games/#{id}/host/phases/2/reopen"
    host.get "/games/#{id}/host"

    expect(page.css("a").map { |a| a["href"].to_s }.grep(/reopen/)).to be_empty
  end

  it "ends a stale board edit of the removed phase with the taken-back banner (AC-3.8)" do
    reveal_first!
    stale = game.open_phase
    host.post reopen_path
    allow_any_instance_of(PositionDatesController).to receive(:find_open_phase) { |controller| controller.instance_variable_set(:@phase, stale) }

    host.put "/games/#{id}/host/phases/2/position/date", params: { date: { season: "fall", year: "1903" } }

    expect(host.response).to have_http_status(:see_other)
    host.follow_redirect!
    expect(banners).to include("That phase was taken back.")
  end

  it "shows a stepped-in host no bar after the reopening until it confirms again (AC-4.2a)" do
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    phase1.reveal!
    host.post reopen_path
    host.get "/games/#{id}/host"

    expect(banners.grep(/Still stepped into/)).to be_empty
  end

  it "ignores a step-in cookie that names a row removed with the phase (AC-2.6)" do
    reveal_first!
    host.post "/games/#{id}/host/seats/france/phases/2/step-in"
    host.get "/games/#{id}/host/seats/france/phases/2/orders"
    expect(host.response).to have_http_status(:ok)

    host.post reopen_path
    host.get "/games/#{id}/host/seats/france/phases/1/orders"

    expect(stranger_page?(host.response)).to be(true)
  end

  it "ends a step-in made before the reveal when the phase is reopened, and needs a new confirmation (AC-4.2a)" do
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    host.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(host.response).to have_http_status(:ok)
    phase1.reveal!
    host.post reopen_path

    host.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(stranger_page?(host.response)).to be(true)
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    host.get "/games/#{id}/host/seats/france/phases/1/orders"
    expect(host.response).to have_http_status(:ok)
    france_phone = phone
    france_phone.get "/games/#{id}"
    expect(banners(france_phone).grep(/The host entered your orders/).size).to eq(1)
    expect(banners(france_phone).grep(/reopened/).size).to eq(1)
  end

  it "shows the history page's row of the reopening with the removed phase and what it held, and no order or count (AC-5.3, spec 050 AC-1.7)" do
    reveal_first!
    fill_second!
    host.post reopen_path
    host.get "/games/#{id}/host"
    expect(page.at_css("[data-seat-history]")).to be_nil
    host.get "/games/#{id}/history"

    history = page.at_css("[data-open-block]")
    expect(history.at_css("h2").text).to eq("Spring 1901 · Movement")
    expect(history.text.squish).to include("The host reopened").and include("(revealed at")
    expect(history.text).to include("Fall 1902 · Movement").and include("removed")
    expect(history.text).to include("stepped in").and include("The host changed the board")
    expect(history.text).not_to match(/Hold|\blon\b|saved order/i)
    expect(page.text).not_to include("No phase has been revealed yet.")
  end
end
