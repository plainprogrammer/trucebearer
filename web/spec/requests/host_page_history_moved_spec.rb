require "rails_helper"
require "tmpdir"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Spec 050 AC-1.7: the host page has no History section of its own, and every kind of row the old section showed is on the history page for the host,
# including those of a phase that is not revealed yet.
RSpec.describe "The host page's History moved to the history page", type: :request do
  include RulesHelpers
  include ResultsFixtures
  include ActiveSupport::Testing::TimeHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:france_and_token) { game.take_seat!("france") }
  let(:france) { france_and_token.first }
  let(:instant) { Time.utc(2026, 12, 1, 12, 0, 0) }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }

  def page = Nokogiri::HTML5(host.response.body)

  def phase(number) = game.phases.find_by(number: number)

  def host_page
    host.get "/games/#{id}/host"
    expect(host.response).to have_http_status(:ok)
    page
  end

  def history_page
    host.get "/games/#{id}/history"
    expect(host.response).to have_http_status(:ok)
    page
  end

  def log_texts(node) = node.css("[data-event-log] > li").map { |row| reading_text(row) }

  def make_events!(number, time: instant, to: "germany")
    travel_to(time) do
      StepIn.record!(phase: phase(number), seat: france)
      game.reissue_seat!(france)
      game.edit_position!(number, { "action" => "owner_set", "center" => "bel", "to" => to })
    end
  end

  def expect_no_history_section(doc)
    expect(doc.css("[data-seat-history]")).to be_empty
    expect(doc.css("h2").map { |heading| heading.text.strip }).not_to include("History")
    expect(doc.css("a[href='/games/#{id}/history']")).not_to be_empty
  end

  it "has no History section on the host page of a game with no revealed phase, and the open phase's rows are in the open block (AC-1.7)" do
    make_events!(1)
    expect_no_history_section(host_page)

    doc = history_page
    block = doc.at_css("[data-open-block]")
    expect(block.at_css("h2").text).to eq("Spring 1901 · Movement")
    expect(log_texts(block)).to eq([ "The host reissued France's seat at 12:00 PM UTC.", "The host stepped in for France at 12:00 PM UTC.", "The host changed the board: BEL given to Germany at 12:00 PM UTC." ])
    expect(block.css("time").map { |time| time["datetime"] }).to eq(%w[2026-12-01T12:00:00Z] * 3)
    expect(doc.text).not_to include("No phase has been revealed yet.")
  end

  it "has no History section on the host page of an open game, and the reveal is a timeline row with its rows under it (AC-1.7)" do
    make_events!(1)
    travel_to(instant + 1.minute) { phase(1).reveal! }
    make_events!(2, time: instant + 2.minutes, to: "france")
    expect_no_history_section(host_page)

    doc = history_page
    row = doc.at_css("[data-timeline] > li")
    expect(row.at_css("a.list__row").text.squish).to eq("Spring 1901 · Movement revealed 12:01 PM UTC")
    expect(row.at_css("a.list__row")["href"]).to eq("/games/#{id}/host/phases/1/results")
    expect(row.at_css("time")["datetime"]).to eq("2026-12-01T12:01:00Z")
    expect(log_texts(row)).to eq([ "The host reissued France's seat at 12:00 PM UTC.", "The host stepped in for France at 12:00 PM UTC.", "The host changed the board: BEL given to Germany at 12:00 PM UTC." ])
    expect(log_texts(doc.at_css("[data-open-block]"))).to eq([ "The host reissued France's seat at 12:02 PM UTC.", "The host stepped in for France at 12:02 PM UTC.", "The host changed the board: BEL given to France at 12:02 PM UTC." ])
  end

  it "has no History section on the host page of a reopened game, and the reopening's row holds what its removed phase held (AC-1.7)" do
    travel_to(instant) { phase(1).reveal! }
    make_events!(2, time: instant + 1.minute)
    travel_to(instant + 2.minutes) { game.reopen_latest!(1) }
    expect_no_history_section(host_page)

    block = history_page.at_css("[data-open-block]")
    expect(log_texts(block).first).to start_with("The host reopened Spring 1901 · Movement at 12:02 PM UTC (revealed at 12:00 PM UTC); Fall 1901 · Movement was removed.")
    expect(block.css("[data-removed] li").map { |line| reading_text(line) }).to eq(
      [ "The host stepped in for France at 12:01 PM UTC.", "The host reissued France's seat at 12:01 PM UTC.", "The host changed the board: BEL given to Germany at 12:01 PM UTC." ]
    )
  end

  it "has no History section on the host page of an over game, and its reveal is on the history page (AC-1.7)" do
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
    expect(game.reload).to be_over
    expect_no_history_section(host_page)

    doc = history_page
    expect(doc.css("[data-timeline] > li > a.list__row").size).to eq(1)
    expect(doc.at_css("[data-timeline] > li > a.list__row").text).to include("revealed")
  end
end
