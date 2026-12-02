require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 049 Story 5 over HTTP: the pages after a reveal and after a reopening.
RSpec.describe "Board flags and the reveal and the reopening", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france_and_token.last } } }

  def page(session) = Nokogiri::HTML5(session.response.body)
  def flag(number = 1, note = "x") = france.post("/games/#{id}/phases/#{number}/board-flag", params: { flag: { note: note } })
  def reveal! = game.phases.find_by(number: 1).reveal!

  it "shows the next phase no flag state and no banner after a reveal (AC-5.1)" do
    flag
    reveal!

    france.get "/games/#{id}"
    expect(page(france).text).not_to include("You told the host")
    expect(page(france).at_css("section.board-check form")).not_to be_nil
    host.get "/games/#{id}/host"
    expect(page(host).css(".drift-flag")).to be_empty
  end

  it "shows an open flag's banner and open state again after a reopening, and keeps an ended one ended (AC-5.2)" do
    flag
    reveal!
    host.post "/games/#{id}/host/phases/1/reopen"

    host.get "/games/#{id}/host"
    expect(page(host).css(".drift-flag").size).to eq(1)
    france.get "/games/#{id}"
    expect(page(france).text).to include("You told the host at")

    BoardFlag.sole.end!("dismissed", Time.current)
    reveal!
    host.post "/games/#{id}/host/phases/1/reopen"
    host.get "/games/#{id}/host"
    expect(page(host).css(".drift-flag")).to be_empty
    expect(BoardFlag.sole.cleared_by).to eq("dismissed")
  end

  it "keeps the reopening's confirmation sentence exactly as the reopening gives it, with no word about flags" do
    reveal!
    flag(2, "later")

    host.get "/games/#{id}/host/phases/1/reopen"

    text = page(host).text.squish
    expect(text).to include("Nothing has been saved in it, so nothing is lost.")
    expect(text.downcase).not_to include("flag")
  end

  it "is the stranger response for a phone that posts for the number a reopening removed (AC-5.5)" do
    reveal!
    host.post "/games/#{id}/host/phases/1/reopen"

    flag(2)

    expect(france.response).to have_http_status(:not_found)
    expect(BoardFlag.count).to eq(0)
  end

  it "draws the history page's row of a reopening written before this feature, with no drift_flags key (AC-5.3a)" do
    reveal!
    first = game.phases.find_by(number: 1)
    Reopening.new(phase: first, results: first.adjudication, position: first.position, revealed_at: first.revealed_at,
                  discarded: { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [] }).save!(validate: false)

    host.get "/games/#{id}/history"

    expect(host.response).to have_http_status(:ok)
    expect(page(host).css("[data-history] [data-event-log] li").map { |row| row.text.squish }.join(" ")).to include("reopened")
  end

  it "keeps the word flag off the history page of a reopening, and lists the removed phase's drift flag as a line (AC-5.6)" do
    reveal!
    flag(2)
    host.post "/games/#{id}/host/phases/1/reopen"

    host.get "/games/#{id}/history"

    expect(page(host).text.downcase).not_to include("flag")
    expect(page(host).css("[data-open-block] [data-event-log] > li").map { |row| row.text.squish }.join(" ")).to include("reopened")
    expect(page(host).css("[data-open-block] ul[data-removed] li").map { |row| reading_text(row) }).to match([ /\AFrance said the board doesn't match the table / ])
  end
end
