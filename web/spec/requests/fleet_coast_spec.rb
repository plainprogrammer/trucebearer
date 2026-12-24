require "rails_helper"
require_relative "../support/rules_helpers"

# A fleet on a split-coast province is named with its coast where its order is given (docs/behavior/orders.md, "Order pickers").
RSpec.describe "A fleet's coast on the order screens", type: :request do
  include RulesHelpers

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "france") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:phone) { created.session }

  def get_page(path)
    phone.get path
    Nokogiri::HTML5(phone.response.body)
  end

  def place(units, **position) = game.current_phase.update_columns(position: rules_position(units: units, **position))

  def rows = get_page("/games/#{id}/phases/1/orders").css(".unit-row__unit").map { |unit| unit.text.squish }

  def board = get_page("/games/#{id}").css("section.board-check .unit-row__unit").map { |unit| unit.text.squish }

  # The picker's unit line without its icon, whose power initial is text.
  def unit_line(path) = get_page(path).at_css(".picker__unit").tap { |line| line.css("svg").remove }.text.squish

  def picker(province, kind = nil, base: "/games/#{id}/phases/1/orders")
    "#{base}/#{province}#{"?#{{ draft: { kind: kind } }.to_query}" if kind}"
  end

  { "north and east" => [ %w[spa nc north], %w[bul ec east], %w[stp nc north] ],
    "south" => [ %w[spa sc south], %w[bul sc south], %w[stp sc south] ] }.each do |name, fleets|
    it "names each coast fleet's row in the words of Check the board (#{name} coasts)" do
      place(fleets.map { |province, coast, _| [ :france, :fleet, province, coast ] })

      expect(rows).to eq(board)
      expect(rows.map { |row| row[/, \w+ coast\z/] }).to match_array(fleets.map { |_, _, word| ", #{word} coast" })
    end
  end

  it "leaves an army in a split-coast province without a coast" do
    place([ [ :france, :army, :bul ], [ :france, :army, :spa ], [ :france, :army, :stp ] ])

    expect(rows).to eq([ "Army in Bulgaria (BUL)", "Army in Spain (SPA)", "Army in St Petersburg (STP)" ])
    expect(%w[bul spa stp].map { |province| unit_line(picker(province)) }).to eq(rows)
  end

  it "names the coast on every picker step of a coast fleet" do
    place([ [ :france, :fleet, :spa, :sc ], [ :france, :army, :mar ] ])

    [ nil, "move", "support" ].each do |kind|
      expect(unit_line(picker("spa", kind))).to eq("Fleet in Spain (SPA), south coast"), kind.to_s
    end
  end

  it "names a dislodged fleet's coast without the dislodged mark" do
    place([ [ :england, :army, :spa ] ], phase: "retreat", dislodged: [ [ :france, :fleet, :spa, :mar, :sc ] ])

    expect(rows).to eq([ "Fleet in Spain (SPA), south coast" ])
    expect(unit_line(picker("spa"))).to eq("Fleet in Spain (SPA), south coast")
    expect(unit_line(picker("spa", "retreat"))).to eq("Fleet in Spain (SPA), south coast")
  end

  it "names the coast on a disband row and its picker step" do
    place([ [ :france, :fleet, :stp, :sc ] ], phase: "adjustment", season: "fall")

    expect(rows).to eq([ "Fleet in St Petersburg (STP), south coast" ])
    expect(unit_line(picker("stp"))).to eq("Fleet in St Petersburg (STP), south coast")
  end

  it "names the coast on a stepped-in screen and picker" do
    place([ [ :russia, :fleet, :stp, :nc ] ])
    base = "/games/#{id}/host/seats/russia/phases/1/orders"
    phone.post "/games/#{id}/host/seats/russia/phases/1/step-in", params: { unheld: "1" }

    expect(get_page(base).css(".unit-row__unit").map { |unit| unit.text.squish }).to eq([ "Fleet in St Petersburg (STP), north coast" ])
    expect(unit_line(picker("stp", base: base))).to eq("Fleet in St Petersburg (STP), north coast")
  end
end
