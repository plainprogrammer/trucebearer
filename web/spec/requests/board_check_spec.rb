require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# The seat page lists the power's pieces as the app holds them, and nothing a seat has ordered.
RSpec.describe "Check the board", type: :request do
  include RulesHelpers
  include ResultsFixtures

  let(:created) { create_game(power: "france") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:france) { created.session }
  let(:phase) { game.current_phase }

  def page = Nokogiri::HTML5(france.response.body)
  def section = page.at_css("section.board-check")
  def units = section.css(".unit-row__unit").map { |unit| unit.text.squish }

  it "lists the seat's own units and supply centers, and no other power's" do
    france.get "/games/#{id}"

    expect(section.at_css("h2").text).to eq("Check the board")
    expect(units).to contain_exactly("Army in Marseilles (MAR)", "Army in Paris (PAR)", "Fleet in Brest (BRE)")
    text = section.text.squish
    expect(text).to include("3 units and 3 supply centers.")
    expect(text).to include("Supply centers: Brest (BRE), Marseilles (MAR), Paris (PAR)")
    expect(text).to include("This is where France's pieces stand in the app for Spring 1901 · Movement. Compare it with the table.")
    expect(text).not_to include("Berlin")
    expect(text).not_to include("London")
  end

  it "reads the open phase's position when the page is drawn" do
    france.get "/games/#{id}"
    expect(units.size).to eq(3)

    created.session.post "/games/#{id}/host/phases/1/position/units",
                         params: { unit: { power: "france", type: "army", province: "bur", coast: "" } }
    france.get "/games/#{id}"

    expect(units).to include("Army in Burgundy (BUR)")
    expect(section.text.squish).to include("4 units and 3 supply centers.")
  end

  it "says which coast a fleet is on" do
    phase.update_columns(position: rules_position(units: [ [ :france, :fleet, :spa, :sc ], [ :france, :army, :par ] ], ownership: { par: :france }))

    france.get "/games/#{id}"

    expect(units).to contain_exactly("Fleet in Spain (SPA), south coast", "Army in Paris (PAR)")
    expect(section.text.squish).to include("2 units and 1 supply center.")
  end

  describe "in a retreat phase" do
    before do
      phase.update_columns(position: rules_position(units: [ [ :france, :army, :par ], [ :germany, :army, :bur ] ], ownership: { par: :france },
                                                    phase: "retreat", dislodged: [ [ :france, :army, :mar, :bur ], [ :england, :army, :lon, :yor ] ]))
    end

    it "lists the power's dislodged units, marked, and no other power's" do
      france.get "/games/#{id}"

      expect(units).to eq([ "Army in Paris (PAR)", "Army in Marseilles (MAR), dislodged" ])
      expect(section.text.squish).to include("1 unit and 1 supply center.") # the counts are of units on the board: a dislodged unit is listed apart
      expect(section.text).not_to include("London")
      expect(section.text).not_to include("Burgundy")
    end
  end

  describe "in an adjustment phase" do
    it "lists the units and centers and the counts, and no other power's" do
      phase.update_columns(position: rules_position(units: [ [ :france, :army, :par ], [ :england, :army, :lon ] ], phase: "adjustment", season: "fall",
                                                    ownership: { par: :france, mar: :france, bre: :france, lon: :england }))

      france.get "/games/#{id}"

      expect(units).to eq([ "Army in Paris (PAR)" ])
      expect(section.text.squish).to include("1 unit and 3 supply centers.")
      expect(section.text).not_to include("London")
    end
  end

  it "says so when the power has no units and owns no supply centers, and does not fail" do
    phase.update_columns(position: rules_position(units: [ [ :germany, :army, :ber ] ]))

    france.get "/games/#{id}"

    expect(france.response).to have_http_status(:ok)
    expect(section.css(".unit-row")).to be_empty
    expect(section.text.squish).to include("0 units and 0 supply centers.").and include("You have no units.").and include("You own no supply centers.")
  end

  it "draws no section in a game that is over" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

    france.get "/games/#{id}"

    expect(france.response).to have_http_status(:ok)
    expect(page.at_css("section.board-check")).to be_nil
  end

  it "is the same for a seat that has saved and submitted orders and one that has not" do
    before = (france.get "/games/#{id}"; section.to_html)
    seat = game.seats.find_by(power: "france")
    seat.save_orders!(phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)

    france.get "/games/#{id}"

    expect(section.to_html).to eq(before)
  end

  describe "the fold" do
    def open? = section.at_css("> details").key?("open")

    def flag! = france.post("/games/#{id}/phases/1/board-flag", params: { flag: { note: "Gascony" } })

    def add_unit = created.session.post("/games/#{id}/host/phases/1/position/units", params: { unit: { power: "france", type: "army", province: "bur", coast: "" } })

    it "is folded on a page with nothing to say" do
      france.get "/games/#{id}"

      expect(section.at_css("> details > summary > h2").text).to eq("Check the board")
      expect(open?).to be(false)
    end

    it "is unfolded with an open flag" do
      flag!
      france.get "/games/#{id}"

      expect(open?).to be(true)
    end

    it "is unfolded with a dismissed flag" do
      flag!
      BoardFlag.last.end!("dismissed", Time.current)
      france.get "/games/#{id}"

      expect(open?).to be(true)
    end

    it "is unfolded with a flag ended by an edit" do
      flag!
      add_unit
      france.get "/games/#{id}"

      expect(section.text).to include("after your flag")
      expect(open?).to be(true)
    end

    it "is unfolded after the host changed the board, flag or none" do
      add_unit
      france.get "/games/#{id}"

      expect(page.text).to include("The host changed the board at")
      expect(open?).to be(true)
    end
  end

  it "draws its icons only through unit_icon and supply_center_icon" do
    france.get "/games/#{id}"

    expect(section.css(".unit-row").size).to eq(3)
    expect(section.css(".unit-row svg").size).to eq(3)
    expect(section.css(".unit-row--static").size).to eq(3)
    expect(section.css("ul.list li > .list__row svg").size).to eq(4) # three units and the centers row
    expect(section.css("a")).to be_empty
  end
end
