require "rails_helper"
require_relative "../support/rules_helpers"

# The position editor's board page and unit page name a unit as "Check the board" does, a fleet on a split coast with its
# coast (docs/behavior/orders.md, "Order pickers").
RSpec.describe "a unit's words in the position editor", type: :view do
  include RulesHelpers

  let(:game) { Game.start!(host: host_account, power: "england").game }
  let(:phase) { game.current_phase }

  def stand(type, province, coast)
    position = rules_position(units: [ [ :france, type, province, coast ] ])
    assign(:game, game)
    assign(:phase, phase)
    assign(:position, position)
    assign(:province, province.to_s)
    assign(:unit, position.units.first)
  end

  # The unit's row on the board page.
  def board_line
    render template: "positions/show"
    Nokogiri::HTML5.fragment(rendered).at_css("a.list__row > span")
  end

  # The line under the header of the unit's page, without the icon, which draws the power's initial as text.
  def unit_line
    without_partial_double_verification { allow(view).to receive_messages(field: nil, editor_path: "/board") }
    render template: "position_units/show"
    line = Nokogiri::HTML5.fragment(rendered).at_css("div.stack > p")
    line.css("svg").remove
    line
  end

  [
    [ :fleet, :bul, :ec, "Fleet in Bulgaria (BUL), east coast" ],
    [ :fleet, :bul, :sc, "Fleet in Bulgaria (BUL), south coast" ],
    [ :fleet, :spa, :nc, "Fleet in Spain (SPA), north coast" ],
    [ :fleet, :spa, :sc, "Fleet in Spain (SPA), south coast" ],
    [ :fleet, :stp, :nc, "Fleet in St Petersburg (STP), north coast" ],
    [ :fleet, :stp, :sc, "Fleet in St Petersburg (STP), south coast" ],
    [ :army, :bul, nil, "Army in Bulgaria (BUL)" ],
    [ :army, :spa, nil, "Army in Spain (SPA)" ],
    [ :army, :stp, nil, "Army in St Petersburg (STP)" ]
  ].each do |type, province, coast, words|
    it "reads #{words.inspect} on the board page and on the unit's page" do
      stand(type, province, coast)

      [ board_line, unit_line ].each do |line|
        expect(line.text.squish).to eq(words)
        expect(line.at_css(".mono").text).to eq(province.to_s.upcase)
      end
    end
  end

  describe "the shared words" do
    before do
      stand(:fleet, :spa, :sc)
      allow(view).to receive(:board_unit_words).and_return("shared words")
    end

    it "are what the board page names a unit with" do
      expect(board_line.text.squish).to eq("shared words")
    end

    it "are what the unit's page names it with" do
      expect(unit_line.text.squish).to eq("shared words")
    end
  end
end
