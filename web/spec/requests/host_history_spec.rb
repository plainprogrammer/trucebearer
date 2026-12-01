require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 026 D11 and Story 11 (#112), moved by spec 050 AC-1.7: the game has one history, in time order, that holds the reveals, the step-ins, the
# reissues and the board changes, and no other list of them. It is the history page's now; the host page only links to it.
RSpec.describe "The one history, read by the host", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:england_and_token) { game.take_seat!("england") }
  let!(:france_and_token) { game.take_seat!("france") }

  def page = Nokogiri::HTML5(host.response.body)

  def history = page.at_css("[data-history]")

  def timeline_rows = page.css("[data-timeline] > li > a").map { |row| row.text.squish }

  def log_rows = page.css("[data-event-log] > li").map { |row| reading_text(row) }

  def open_history_page = host.get("/games/#{id}/history")

  def open_host_page = host.get("/games/#{id}/host")

  def reissue_at(time, power) = travel_to(time) { host.post("/games/#{id}/host/seats/#{power}/reissue") }

  def reveal_at(time, number = 1) = travel_to(time) { host.post("/games/#{id}/host/phases/#{number}/reveal") }

  it "holds a reissue and a step-in under the reveal of their phase, in time order (AC-11.1)" do
    reissue_at(Time.utc(2026, 11, 26, 20, 40), "france")
    travel_to(Time.utc(2026, 11, 26, 20, 41)) { host.post "/games/#{id}/host/seats/england/phases/1/step-in" }
    reveal_at(Time.utc(2026, 11, 26, 20, 42))
    open_history_page

    expect(timeline_rows).to eq([ "Spring 1901 · Movement revealed 8:42 PM UTC" ])
    expect(log_rows).to eq([ "The host reissued France's seat at 8:40 PM UTC.", "The host stepped in for England at 8:41 PM UTC." ])
    expect(page.css("[data-timeline] [data-event-log]").size).to eq(1)
    expect(page.css("h2, h3").map { |heading| heading.text.strip }).not_to include("Earlier results", "Revealed phases", "Seat history", "History")
    expect(host.response.body).not_to include("Seat history")
    expect(host.response.body).not_to include("Revealed phases")

    open_host_page
    expect(page.at_css("[data-seat-history]")).to be_nil
    expect(page.at_css("[data-history]")).to be_nil
    expect(page.css("a[href='/games/#{id}/history']").size).to eq(1)
  end

  it "draws a reveal as a link to that phase's host results page, with its time and no outcome or order (AC-11.3)" do
    france_and_token.first.save_orders!(game.current_phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    reveal_at(Time.utc(2026, 11, 26, 20, 42))
    open_history_page

    row = page.css("[data-timeline] > li").first
    link = row.at_css("a[href='/games/#{id}/host/phases/1/results']")
    expect(link).not_to be_nil
    expect(link.text.squish).to eq("Spring 1901 · Movement revealed 8:42 PM UTC")
    expect(row.at_css("time")["datetime"]).to eq("2026-11-26T20:42:00Z")
    expect(row.css(".outcome-tag, .result-row, .power-badge")).to be_empty
    expect(row.text).not_to match(/\bHold\b|\bPAR\b|Succeeded|\bMove\b/)

    host.get link["href"]
    expect(host.response).to have_http_status(:ok)
  end

  describe "the sentence and the list (AC-11.5)" do
    it "is only the sentence when nothing has happened" do
      open_history_page

      expect(history.css("p").map { |p| p.text.squish }).to eq([ "No phase has been revealed yet." ])
      expect(history.css("ul, ol, li")).to be_empty
    end

    it "has the reissue row, under the open phase's title, and no sentence when nothing has been revealed (spec 050 D1: the sentence is for a game with no event)" do
      reissue_at(Time.utc(2026, 11, 26, 20, 40), "france")
      open_history_page

      expect(history.css("p")).to be_empty
      expect(page.at_css("[data-open-block] h2").text).to eq("Spring 1901 · Movement") # the open phase's events carry its title in the block heading
      expect(log_rows).to eq([ "The host reissued France's seat at 8:40 PM UTC." ])
    end

    it "has the reveal row and no sentence once a phase is revealed" do
      reveal_at(Time.utc(2026, 11, 26, 20, 42))
      open_history_page

      expect(timeline_rows).to eq([ "Spring 1901 · Movement revealed 8:42 PM UTC" ])
      expect(history.css("p")).to be_empty
    end
  end
end
