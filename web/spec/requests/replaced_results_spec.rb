require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# The page behind a reopening row's "Results it replaced" link.
RSpec.describe "The results a reopening replaced", type: :request do
  include RulesHelpers
  include ResultsFixtures
  include ActiveSupport::Testing::TimeHelpers

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:england) { game.seats.find_by(power: "england") }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:phase1) { game.phases.find_by(number: 1) }
  let(:replaced_path) { "/games/#{id}/phases/1/replaced/1" }

  def page(session) = Nokogiri::HTML5(session.response.body)

  def phone = open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } }

  def stranger_body?(response) = response.status == 404 && response.body.include?("We can't find that page.")

  def rows_of(doc) = doc.css(".result-row").map(&:to_html)

  def submit!(england_order)
    france_and_token.first.save_orders!(phase1.reload, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    england.save_orders!(phase1, { "lon" => json_of(england_order) }, submit: true)
  end

  # England moves, the host reveals at 8:41, reopens at 8:47, England holds instead, and it is revealed again at 8:52.
  def reveal_reopen_reveal!
    submit!(move(:england, :lon, :nth))
    travel_to(Time.utc(2026, 12, 1, 20, 41)) { phase1.reveal! }
    travel_to(Time.utc(2026, 12, 1, 20, 47)) { host.post "/games/#{id}/host/phases/1/reopen" }
    england.save_orders!(phase1.reload, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
    travel_to(Time.utc(2026, 12, 1, 20, 52)) { phase1.reload.reveal! }
  end

  def reopen_and_reveal_again!(opened, revealed)
    travel_to(opened) { host.post "/games/#{id}/host/phases/1/reopen" }
    travel_to(revealed) { phase1.reload.reveal! }
  end

  def history_links(session)
    session.get "/games/#{id}/history"
    page(session).css("[data-event-log] a").select { |link| link.text == "Results it replaced" }.map { |link| link["href"] }
  end

  describe "absent-power notes on the replaced results" do
    it "draws no civil-disorder note on the replaced page, which would describe the current results, and still draws them on the results page" do
      reveal_reopen_reveal!
      france = phone
      france.get "/games/#{id}/phases/1/results"
      expect(page(france).text).to include("Civil disorder") # the positive control: powers nobody holds are noted on the ordinary page

      france.get replaced_path
      expect(france.response).to have_http_status(:ok)
      expect(page(france).text).not_to include("Civil disorder")
      expect(page(france).css(".absence-note")).to be_empty
    end
  end

  describe "the results the reopening kept" do
    it "shows a seat the results phase 1 had when it was reopened, with the two times and no changed marker" do
      submit!(move(:england, :lon, :nth))
      travel_to(Time.utc(2026, 12, 1, 20, 41)) { phase1.reveal! }
      france = phone
      france.get "/games/#{id}/phases/1/results"
      before = rows_of(page(france))
      stored = phase1.reload.adjudication.to_h
      travel_to(Time.utc(2026, 12, 1, 20, 47)) { host.post "/games/#{id}/host/phases/1/reopen" }
      england.save_orders!(phase1.reload, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
      travel_to(Time.utc(2026, 12, 1, 20, 52)) { phase1.reload.reveal! }

      expect(history_links(france)).to eq([ replaced_path ])
      france.get replaced_path
      doc = page(france)

      expect(france.response).to have_http_status(:ok)
      expect(france.response.headers["Cache-Control"]).to include("no-store")
      expect(phase1.reopenings.first.results.to_h).to eq(stored)
      # The same rows. The results page puts the seat's own power first; these keep the order of the rules engine's powers.
      expect(rows_of(doc)).to match_array(before)
      expect(doc.css(".result-group").map { |group| group["data-power"] }).to eq(RulesEngine.powers.map { |power| power.id.to_s })
      expect(doc.at_css("main").text).to include("Move to North Sea (NTH)")
      expect(doc.at_css("p[data-replaced-times]").text.squish).to eq("These are the results revealed at 8:41 PM UTC and replaced when the host reopened the phase at 8:47 PM UTC.")
      expect(doc.css(".changed-marker")).to be_empty
      expect(doc.css(".result-group--reading")).to be_empty
      expect(doc.at_css("[data-results] h2").text).to eq("Results: Spring 1901 · Movement")
    end

    it "shows the host the same results in the reading view, without the dislodged-unit banners the page had when they were fresh" do
      revealed_phase_with(game, outcomes: [ [ { "format" => 1, "type" => "hold", "power" => "england", "at" => "lon" }, :held, true, false ],
                                            [ { "format" => 1, "type" => "hold", "power" => "france", "at" => "par" }, :held, true, true ] ],
                                dislodged: [ %w[france army par] ])
      host.get "/games/#{id}/host/phases/1/results"
      fresh = page(host)
      expect(fresh.css("[data-dislodged]").size).to eq(1) # the original page warned
      before = rows_of(fresh)
      game.reopen_latest!(1)
      submit!(move(:england, :lon, :nth))
      phase1.reload.reveal!

      expect(history_links(host)).to eq([ replaced_path ])
      host.get replaced_path
      doc = page(host)

      expect(host.response).to have_http_status(:ok)
      expect(rows_of(doc)).to eq(before)
      expect(doc.css(".result-group--reading").size).to eq(2)
      expect(doc.css("[data-dislodged]")).to be_empty
      expect(doc.css(".outcome-tag--dislodged").size).to eq(1) # the tag on the row is part of the results, the banner is not
      expect(doc.css(".changed-marker")).to be_empty
    end

    it "gives the host the reading view even when the browser also holds a seat cookie, drawing only phase 1" do
      reveal_reopen_reveal!
      host.get replaced_path

      expect(page(host).css(".result-group--reading")).not_to be_empty
      expect(page(host).at_css("[data-results]").text).not_to include("Fall 1901") # the removed phase is no part of the results
    end
  end

  describe "two reopenings" do
    it "gives each reopening's link its own results and its own times" do
      reveal_reopen_reveal!
      reopen_and_reveal_again!(Time.utc(2026, 12, 1, 20, 58), Time.utc(2026, 12, 1, 21, 3))
      france = phone

      expect(history_links(france)).to eq([ "/games/#{id}/phases/1/replaced/1", "/games/#{id}/phases/1/replaced/2" ])
      france.get "/games/#{id}/phases/1/replaced/1"
      first = page(france)
      france.get "/games/#{id}/phases/1/replaced/2"
      second = page(france)

      expect(first.at_css("main").text).to include("Move to North Sea (NTH)")
      expect(second.at_css("main").text).not_to include("Move to North Sea (NTH)")
      expect(first.at_css("p[data-replaced-times]").text.squish).to eq("These are the results revealed at 8:41 PM UTC and replaced when the host reopened the phase at 8:47 PM UTC.")
      expect(second.at_css("p[data-replaced-times]").text.squish).to eq("These are the results revealed at 8:52 PM UTC and replaced when the host reopened the phase at 8:58 PM UTC.")
    end
  end

  describe "anything else is the stranger response" do
    before { reveal_reopen_reveal! }

    def written = [ Reopening.count, Draw.count, Phase.count, StepIn.count, SavedOrder.count ]

    it "answers a number that is not plain, a missing reopening and an unknown phase for the host and a seat, and writes nothing" do
      france = phone
      paths = %w[01 1.5 abc 0 -1 99999999999999999999 2].map { |reopening| "/games/#{id}/phases/1/replaced/#{reopening}" } +
              %w[9 01 1.5 abc 99999999999999999999].map { |number| "/games/#{id}/phases/#{number}/replaced/1" }

      expect do
        [ host, france ].each do |session|
          paths.each do |path|
            session.get path
            expect(stranger_body?(session.response)).to be(true), "#{path} for #{session == host ? 'the host' : 'a seat'}: #{session.response.status}"
          end
        end
      end.not_to change { written }
    end

    it "answers a stranger and another game's host" do
      elsewhere = create_game(power: "england")
      junk = open_session.tap { |session| session.cookies["host_#{id}"] = "junk" }

      expect do
        [ open_session, junk, elsewhere.session ].each do |session|
          session.get replaced_path
          expect(stranger_body?(session.response)).to be(true)
        end
      end.not_to change { written }
    end

    it "answers a request for another game's reopening with the stranger response" do
      elsewhere = create_game(power: "england")
      elsewhere.session.get "/games/#{elsewhere.game.public_id}/phases/1/replaced/1"

      expect(stranger_body?(elsewhere.session.response)).to be(true)
    end
  end

  describe "a phase that is open again" do
    before do
      reveal_reopen_reveal!
      host.post "/games/#{id}/host/phases/1/reopen"
    end

    it "is the stranger response for the host, a seat and anyone else" do
      [ host, phone, open_session ].each do |session|
        session.get replaced_path
        expect(stranger_body?(session.response)).to be(true)
      end
    end

    it "has no link to it in the host's open block, or anywhere on the history page" do
      host.get "/games/#{id}/history"
      doc = page(host)

      expect(doc.at_css("[data-open-block]").text).to include("reopened")
      expect(doc.css("a[href*='/replaced/']")).to be_empty
      expect(host.response.body).not_to include("Results it replaced")
    end
  end

  describe "the history's row" do
    before { reveal_reopen_reveal! }

    it "links the page back to the history, for the host and a seat" do
      [ host, phone ].each do |session|
        session.get replaced_path
        expect(page(session).css("a[href='/games/#{id}/history']").map { |link| link.text.squish }).to include("Game history")
      end
    end

    it "draws the link in the reopening row of a revealed phase, with the host's and a seat's own row, and in no other row" do
      doc_links = [ host, phone ].map { |session| history_links(session) }

      expect(doc_links).to eq([ [ replaced_path ], [ replaced_path ] ])
      host.get "/games/#{id}/history"
      expect(page(host).css("[data-event-log] a").size).to eq(1)
    end
  end
end
