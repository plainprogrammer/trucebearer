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

  # A picker choice without its note's markup, and the trail, as a player reads them.
  def choice_lines(path) = get_page(path).css(".picker__choice").map { |choice| choice.text.squish }

  def trail_line(path) = get_page(path).at_css(".picker__trail").text.squish

  def support_step(province, target = nil)
    "/games/#{id}/phases/1/orders/#{province}?#{{ draft: { kind: "support", target: target }.compact }.to_query}"
  end

  { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
    it "names a supported fleet's #{word} on its picker choice and on the trail" do
      place([ [ :france, :army, :mar ], [ :france, :fleet, :spa, coast ] ])

      expect(choice_lines(support_step("mar"))).to include("Fleet in Spain (SPA), #{word}")
      expect(trail_line(support_step("mar", "spa"))).to eq("Support → Fleet in Spain (SPA), #{word}")
    end
  end

  it "names a supported army in a split-coast province without a coast" do
    place([ [ :france, :army, :mar ], [ :france, :army, :spa ] ])

    expect(choice_lines(support_step("mar"))).to include("Army in Spain (SPA)")
    expect(trail_line(support_step("mar", "spa"))).to eq("Support → Army in Spain (SPA)")
  end

  def order_lines(base: "/games/#{id}/phases/1/orders") = get_page(base).css(".unit-row__order").map { |line| line.text.squish }

  def save_support(power, at, type, **rest)
    seat = game.seats.find_by(power: power)
    seat.save_orders!(game.current_phase.reload, { at => json_of(rules_order(type, power.to_sym, at, **rest)) })
  end

  { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
    it "words the order list's support hold of another power's fleet on the #{word}" do
      place([ [ :france, :army, :mar ], [ :italy, :fleet, :spa, coast ] ])
      save_support("france", "mar", :support_hold, target: "spa")

      expect(order_lines).to eq([ "Support hold in Spain (SPA), #{word}" ])
    end
  end

  { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
    it "words the order list's support of a move by another power's fleet on the #{word}" do
      place([ [ :france, :fleet, :wes ], [ :italy, :fleet, :spa, coast ] ])
      save_support("france", "wes", :support_move, from: "spa", to: "mao")

      expect(order_lines).to eq([ "Support Spain (SPA), #{word}, to Mid-Atlantic Ocean (MAO)" ])
    end
  end

  it "words a stepped-in screen's support hold with the coast" do
    place([ [ :russia, :army, :mos ], [ :france, :fleet, :stp, :nc ] ])
    base = "/games/#{id}/host/seats/russia/phases/1/orders"
    phone.post "/games/#{id}/host/seats/russia/phases/1/step-in", params: { unheld: "1" }
    save_support("russia", "mos", :support_hold, target: "stp")

    expect(order_lines(base: base)).to eq([ "Support hold in St Petersburg (STP), north coast" ])
  end

  def page_lines(path) = get_page(path).css("main p").map { |line| line.text.squish }

  # A dislodged fleet on Spain's south coast has nowhere to go when both its ways out are held and the third is where it was attacked from.
  def strand_france(extra_dislodged: [])
    place([ [ :england, :army, :spa ], [ :germany, :army, :por ], [ :germany, :army, :mar ], [ :germany, :fleet, :gol ], [ :germany, :fleet, :wes ] ],
          phase: "retreat", dislodged: [ [ :france, :fleet, :spa, :mao, :sc ], *extra_dislodged ])
  end

  let(:stuck_line) { "Your fleet in Spain (SPA), south coast, has nowhere to retreat, so it will be disbanded." }

  it "names a stuck fleet's coast on the seat page and the order screen" do
    strand_france

    expect(page_lines("/games/#{id}")).to include(stuck_line)
    expect(page_lines("/games/#{id}/phases/1/orders")).to include(stuck_line)
  end

  it "names a stuck fleet's coast under the list of a seat that also has a retreat to give" do
    strand_france(extra_dislodged: [ [ :france, :army, :bur, :mun ] ])

    expect(page_lines("/games/#{id}/phases/1/orders")).to include(stuck_line)
  end

  it "names a stuck fleet's coast on a stepped-in screen" do
    place([ [ :germany, :army, :fin ], [ :germany, :army, :lvn ] ], phase: "retreat", dislodged: [ [ :russia, :fleet, :stp, :bot, :sc ] ])
    base = "/games/#{id}/host/seats/russia/phases/1/orders"
    phone.post "/games/#{id}/host/seats/russia/phases/1/step-in", params: { unheld: "1" }

    expect(page_lines(base).join(" ")).to include("Your fleet in St Petersburg (STP), south coast,")
  end
end
