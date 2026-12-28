require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# A changed board is never served from an older cache. Each example draws and keeps the board first, in a real cache store,
# then changes it, then reads the page's image address and the image again (docs/architecture.md, "Reference map").
RSpec.describe "The board map after the board changes", type: :request do
  include RulesHelpers
  include ResultsFixtures

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:path) { "/games/#{id}/board" }

  before do
    expect(Rails.cache).to be_a(ActiveSupport::Cache::MemoryStore) # a null store would keep nothing and prove nothing
  end

  # The address the page names, and the image there.
  def look
    host.get path
    address = Nokogiri::HTML5(host.response.body).at_css("img.board-map")["src"]
    host.get address
    expect(host.response).to have_http_status(:ok)
    [ address, host.response.body ]
  end

  def drawn = BoardMap.new(Game.find(game.id).map_board.position).svg

  def expect_a_new_board(before)
    address, body = look
    expect(address).not_to eq(before.first)
    expect(body).not_to eq(before.last)
    expect(body).to eq(drawn)
    [ address, body ]
  end

  def reveal_with_a_move!
    germany = game.seats.find_by(power: "germany")
    germany.save_orders!(game.open_phase, { "mun" => json_of(move(:germany, :mun, :bur)) }, submit: true)
    game.open_phase.reveal!
  end

  it "draws the adjudicated board after a reveal" do
    before = look
    reveal_with_a_move!

    expect_a_new_board(before)
  end

  it "shows a center's new owner in the adjustment phase after the fall in which it changed hands" do
    game.open_phase.update_columns(position: rules_position(season: "fall", units: [ %i[germany army ruh] ],
                                                           ownership: { mun: :germany, ber: :germany, bel: :france }))
    germany = game.seats.find_by(power: "germany")
    germany.save_orders!(game.open_phase, { "ruh" => json_of(move(:germany, :ruh, :bel)) }, submit: true)
    before = look
    game.open_phase.reveal!
    expect(Game.find(game.id).current_phase.position.to_h.fetch("phase")).to eq("adjustment")

    after = expect_a_new_board(before)

    bel = ->(body) { Nokogiri::XML(body).remove_namespaces!.at_css("g.map-center[data-center='bel']")["data-power"] }
    expect([ bel.call(before.last), bel.call(after.last) ]).to eq(%w[france germany])
  end

  it "draws the reopened phase's board after a reopening" do
    reveal_with_a_move!
    after_reveal = look
    game.reopen_latest!(1)

    expect_a_new_board(after_reveal)
  end

  it "draws each of a host's edits: a unit moved, added or removed, and a supply center's owner" do
    before = look
    game.edit_position!(1, { "action" => "unit_moved", "from" => "mun", "to" => "boh", "to_coast" => nil })
    moved = expect_a_new_board(before)
    game.edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "germany" })
    owned = expect_a_new_board(moved)
    game.edit_position!(1, { "action" => "unit_added", "power" => "italy", "type" => "army", "province" => "ruh", "coast" => nil })
    added = expect_a_new_board(owned)
    game.edit_position!(1, { "action" => "unit_removed", "province" => "ruh" })

    expect_a_new_board(added)
  end

  it "keeps the address and the bytes after a host steps into a seat and saves its orders, which moves no piece" do
    game.take_seat!("france")
    before = look
    host.post "/games/#{id}/host/seats/france/phases/1/step-in"
    host.put "/games/#{id}/host/seats/france/phases/1/orders", params: { orders: { "par" => json_of(rules_order(:hold, :france, :par)) } }
    expect(SavedOrder.count).to eq(1)

    expect(look).to eq(before)
  end

  it "draws again when the drawing version changes, as with a new release" do
    before = look
    allow(BoardMap).to receive(:version).and_return("the next release")

    expect(look.first).not_to eq(before.first)
    expect(look.last).to eq(before.last)
  end

  it "gives a draw declared in a retreat phase a new address, without the dislodged units" do
    game.open_phase.reveal!
    game.open_phase.update_columns(position: rules_position(phase: "retreat", units: [ %i[germany army par] ],
                                                           dislodged: [ %i[france army par bur] ]))
    before = look
    expect(before.last).to include("map-dislodged")
    game.declare_draw!(1)

    after = expect_a_new_board(before)
    expect(after.last).not_to include("map-dislodged")
  end

  it "answers a page left open on the old address with the current board" do
    before = look
    reveal_with_a_move!

    host.get before.first

    expect(host.response).to have_http_status(:see_other)
    host.follow_redirect!
    expect(host.response.body).to eq(drawn)
  end

  it "keeps under a fingerprint the board that fingerprint was made from, whatever changes while it is answered" do
    address = look.first
    Rails.cache.clear
    allow_any_instance_of(Game).to receive(:map_board).and_wrap_original do |original|
      original.call.tap { Game.find(game.id).edit_position!(1, { "action" => "owner_set", "center" => "bel", "to" => "germany" }) }
    end

    host.get address

    print = address[%r{/(\h{64})\.svg}, 1]
    expect(Rails.cache.read("board-map/#{print}")).to eq(host.response.body)
    expect(host.response.body).not_to include('data-center="bel" data-power="germany"')
  end
end
