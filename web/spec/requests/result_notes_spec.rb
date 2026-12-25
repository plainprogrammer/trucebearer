require "rails_helper"
require_relative "../support/results_fixtures"

# The notes under result rows, over HTTP, on every page that draws results (docs/behavior/results-and-history.md, "Results").
RSpec.describe "The notes under result rows", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phone) { created.session }

  # An Austrian army in VIE with Germany on every province it could leave for, except the ones named in `open`.
  def boxed_in(open: [])
    around = %i[bud gal tri tyr] - open
    { units: ([ :vie ] + around).map { |province| [ :germany, :army, province ] }, phase: "retreat", dislodged: [ [ :austria, :army, :vie, :boh ] ] }
  end

  def notes_at(path, power)
    phone.get path
    expect(phone.response).to have_http_status(:ok), path
    Nokogiri::HTML5(phone.response.body).css(".result-group[data-power=#{power}] .result-row__note").map(&:text)
  end

  it "says an absent power's boxed-in unit had nowhere to retreat, on the seat page, the host page and both results pages" do
    reveal_position!(game, orders: [], **boxed_in)

    [ "/games/#{id}", "/games/#{id}/host", "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ].each do |path|
      expect(notes_at(path, "austria")).to eq([ "Removed (nowhere to retreat)" ]), path
    end
  end

  it "leaves result rows saying a convoyed move needs a convoy, on the results pages and on replaced results" do
    units = [ [ :england, :army, :lon ], [ :england, :fleet, :nth ] ]
    orders = [ [ :move, :england, :lon, { destination: { "province" => "nwy", "coast" => nil } } ],
               [ :convoy, :england, :nth, { from: "lon", to: "nwy" } ] ]
    reveal_position!(game, units: units, orders: orders)
    words = lambda do |path|
      phone.get path
      Nokogiri::HTML5(phone.response.body).css(".result-row[data-province=lon] .result-row__order").map(&:text)
    end

    [ "/games/#{id}", "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ].each do |path|
      expect(words.call(path)).to eq([ "Move to Norway (NWY), needs a convoy" ]), path
    end
    phone.post "/games/#{id}/host/phases/1/reopen"
    game.phases.find_by(number: 1).reveal! # a replaced set is readable once the phase is revealed again
    expect(words.call("/games/#{id}/phases/1/replaced/1")).to eq([ "Move to Norway (NWY), needs a convoy" ])
  end

  it "decides it for replaced results from the position they were adjudicated from, not the position now" do
    phase = reveal_position!(game, orders: [], **boxed_in(open: %i[tyr]))
    phone.post "/games/#{id}/host/phases/1/reopen"
    edited = boxed_in # the host fills the last way out
    phase.reload.update_columns(position: rules_position(**edited.slice(:units, :phase, :dislodged)))
    phase.reload.reveal!

    expect(notes_at("/games/#{id}/phases/1/replaced/1", "austria")).to eq([ "Removed (no order given)" ])
    expect(notes_at("/games/#{id}/phases/1/results", "austria")).to eq([ "Removed (nowhere to retreat)" ])
  end
end
