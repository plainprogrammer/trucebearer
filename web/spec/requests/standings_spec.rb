require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 050 Story 3: how a game that has ended says so, and its final standings on the seat page, the host page and the history page.
RSpec.describe "The final standings", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:created) { create_game(power: "germany") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let!(:england_and_token) { game.take_seat!("england") }
  let(:england_phone) { open_session.tap { |phone| phone.get "/games/#{id}/seat-link", params: { token: england_and_token.last } } }
  let(:centers) { RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym) }
  let(:power_order) { RulesEngine.powers.map { |power| power.id.to_s.capitalize } }
  let(:sentence) { "Game over: Germany won with 18 supply centers." }

  def win!(owned: centers, units: []) = reveal_position!(game, units: units, orders: [], season: "fall", phase: "retreat", ownership: owned.to_h { |c| [ c, :germany ] })

  def page(session = host) = Nokogiri::HTML5(session.response.body)

  def rows(session = host) = page(session).css(".sc-table tbody tr").map { |row| row.css("th, td").map { |cell| cell.text.squish } }

  def viewers = [ [ england_phone, "/games/#{id}" ], [ host, "/games/#{id}/host" ], [ england_phone, "/games/#{id}/history" ], [ host, "/games/#{id}/history" ] ]

  describe "a solo victory (AC-3.1, AC-3.2)" do
    before { win! }

    it "keeps the sentence on every page and shows the standings on the seat, host and history pages" do
      viewers.each do |session, path|
        session.get path
        expect(session.response).to have_http_status(:ok), path
        expect(page(session).text.squish).to include(sentence), path
        expect(page(session).css(".sc-table").size).to eq(1), path
      end
      host.get "/games/#{id}/phases/1/results"
      expect(page.text.squish).to include(sentence)
      expect(page.css(".sc-table")).to be_empty
    end

    it "has seven rows, the winner first and the rest in the gem's order, a power with neither center nor unit reading Out" do
      host.get "/games/#{id}/host"

      expect(page.at_css(".sc-table caption").text.squish).to eq("Final standings")
      expect(page.css(".sc-table thead th").map { |cell| cell.text.squish }).to eq([ "Power", "Supply centers", "Units" ])
      expect(rows.size).to eq(7)
      expect(rows.first).to eq([ "Germany", "18", "0" ])
      expect(rows.drop(1)).to eq((power_order - [ "Germany" ]).map { |name| [ name, "Out" ] })
      expect(page.css(".sc-table tbody tr").first.at_css(".power-badge--germany")).not_to be_nil
    end

    it "is the only writer of the class on the pages" do
      host.get "/games/#{id}"
      expect(page.css("[class~=sc-table]").map(&:name)).to eq([ "table" ])
    end
  end

  describe "a center captured in the last fall (AC-3.2)" do
    it "is counted, as the winner's count is: the standings read the step's position, not the stored result's" do
      owned = centers.first(17)
      spare = (RulesEngine.supply_centers.map(&:to_sym) - owned).first
      win!(owned: owned, units: [ [ :germany, :army, spare ] ])
      host.get "/games/#{id}/history"

      expect(rows.first).to eq([ "Germany", "18", "1" ])
    end
  end

  describe "centers, units and the order of rows (AC-3.2)" do
    it "reads a draw's stored position: units are counted apart from centers, dislodged units are not counted, and rows are ordered by centers then the gem's order" do
      # A spring retreat phase, so nothing is captured (a fall retreat phase's draw counts the capture, spec 050 D7, in spec/models/game_standings_spec.rb)
      other = Game.start!(host: host_account, power: "germany").game
      position = rules_position(
        units: [ [ :austria, :army, :bud ], [ :russia, :fleet, :sev ] ], season: "spring", phase: "retreat",
        ownership: { vie: :austria, par: :france, bre: :france, lon: :england, ber: :germany },
        dislodged: [ [ :austria, :army, :tri, :ven ], [ :turkey, :army, :con, :bul ] ]
      )
      other.open_phase.reveal!
      other.open_phase.update_columns(position: position)
      other.declare_draw!(1)

      rows = other.standings.map { |row| [ row.power, row.centers, row.units ] }
      expect(other.standings.size).to eq(7)
      expect(rows.first).to eq([ "france", 2, 0 ])
      by_power = rows.to_h { |power, centers, units| [ power, [ centers, units ] ] }
      expect(by_power["austria"]).to eq([ 1, 1 ])
      expect(by_power["russia"]).to eq([ 0, 1 ])
      expect(by_power["turkey"]).to eq([ 0, 0 ])
      expect(rows.map(&:second)).to eq(rows.map(&:second).sort.reverse)
      expect(rows.select { |power, centers, _| centers == 1 }.map(&:first)).to eq(RulesEngine.powers.map { |power| power.id.to_s } & %w[austria england germany])
    end
  end

  describe "a game that has not ended, or was reopened out of its ending (AC-3.3, AC-3.4)" do
    it "has no standings on any page of an open game" do
      [ "/games/#{id}", "/games/#{id}/host", "/games/#{id}/history" ].each do |path|
        host.get path
        expect(page.css(".sc-table")).to be_empty, path
      end
      expect(game.standings).to be_nil
    end

    it "has none after the host reopens the phase that ended the game, and the history keeps the reopening" do
      win!
      host.post "/games/#{id}/host/phases/1/reopen"

      expect(game.reload).not_to be_over
      [ "/games/#{id}", "/games/#{id}/host", "/games/#{id}/history" ].each do |path|
        host.get path
        expect(page.css(".sc-table")).to be_empty, path
        expect(page.text).not_to include("Game over"), path
      end
      expect(page.at_css("[data-open-block]").text.squish).to include("reopened")
      expect(game.standings).to be_nil
    end
  end

  describe "a game that ended with no winner, by an older build (AC-3.5)" do
    before do
      win!
      game.phases.last.update_columns(adjudication: RulesEngine.adjudicate(rules_position(units: [], season: "fall", phase: "movement", ownership: { ber: :germany, par: :france, lon: :england }), []))
    end

    it "reads 'The game is over.' with standings on the seat, host and history pages" do
      viewers.each do |session, path|
        session.get path
        text = page(session).text.squish
        expect(text).to include("The game is over."), path
        expect(text).not_to include("Game over: "), path
        expect(page(session).css(".sc-table").size).to eq(1), path
      end
      host.get "/games/#{id}/host"
      expect(rows.first(3).map(&:first)).to eq(power_order & %w[England France Germany])
      expect(rows.first(3).map { |row| row.drop(1) }).to all(eq([ "1", "0" ]))
    end
  end
end
