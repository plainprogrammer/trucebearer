require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Spec 048 Story 5 (D9): the host page's Seats list says Open or Nobody holds this seat, with Reissue only for an unheld seat, and the
# stand-in note is under the list in an open phase.
RSpec.describe "The host page for powers nobody holds", type: :request do
  include RulesHelpers
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:note) do
    "A player who can't come can be replaced by a stand-in: reissue their seat to the stand-in, and reissue it again to the player when " \
      "they return. A reissue deletes the seat's saved orders for this phase."
  end

  before { created }

  def page = Nokogiri::HTML5(host.response.body)

  def end_game!
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |c| [ c, :england ] })
  end

  def seat_rows
    host.get "/games/#{id}/host"
    page.css(".host-section ul.list:not([data-step-in-entry]) > li").to_h do |row|
      [ row.at_css(".power-badge").text.strip.downcase, { text: row.css(".power-badge, .list__row > span").map { |part| part.text.strip }.join(" "), href: row.at_css("a")&.[]("href") } ]
    end
  end

  it "shows the stand-in note under the Seats list in an open phase, once (AC-5.1)" do
    host.get "/games/#{id}/host"

    expect(page.text.squish.scan(note).size).to eq(1)
    seats_list = page.at_css(".host-section ul.list:not([data-step-in-entry])")
    expect(seats_list.next_element.text.squish).to eq(note)
  end

  it "does not show the note in an over game (AC-5.1)" do
    end_game!
    host.get "/games/#{id}/host"

    expect(page.text.squish).not_to include("stand-in")
  end

  it "says Open for a power with no seat while joining is open, and links Reissue only for a held seat (AC-5.2)" do
    rows = seat_rows

    expect(rows.fetch("turkey")).to eq(text: "Turkey Open", href: nil)
    expect(rows.fetch("england")[:href]).to eq("/games/#{id}/host/seats/england/reissue")
  end

  it "says Nobody holds this seat with a Reissue link for an unheld seat in an open phase (AC-5.2)" do
    game.seats.create!(power: "turkey")
    rows = seat_rows

    expect(rows.fetch("turkey")).to eq(text: "Turkey Nobody holds this seat", href: "/games/#{id}/host/seats/turkey/reissue")
    expect(rows.fetch("russia")[:text]).to eq("Russia Open")
  end

  it "says Nobody holds this seat as plain text for a power with no seat once joining is closed (AC-5.3)" do
    game.close_joining!
    rows = seat_rows

    expect(rows.fetch("turkey")).to eq(text: "Turkey Nobody holds this seat", href: nil)
    host.get "/games/#{id}/host"
    expect(page.css("[data-step-in-entry] a").map { |a| a["href"] }).to include("/games/#{id}/host/seats/turkey/phases/1/step-in")
  end

  it "says Seated, Nobody holds this seat or Open with no link in an over game (AC-5.2)" do
    game.take_seat!("france")
    game.seats.create!(power: "turkey")
    end_game!
    rows = seat_rows

    expect(rows.fetch("france")).to eq(text: "France Seated", href: nil)
    expect(rows.fetch("turkey")).to eq(text: "Turkey Nobody holds this seat", href: nil)
    expect(rows.fetch("russia")).to eq(text: "Russia Open", href: nil)
  end
end
