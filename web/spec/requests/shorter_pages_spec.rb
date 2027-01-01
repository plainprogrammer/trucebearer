require "rails_helper"
require_relative "../support/results_fixtures"

# What a seat and the host read first after a reveal, and what is folded (docs/behavior/results-and-history.md, "Results";
# docs/design-system.md, "Closed section").
RSpec.describe "Shorter pages after a reveal", type: :request do
  include ResultsFixtures

  let!(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }
  let(:france_phone) do
    open_session.tap { |session| session.get "/games/#{id}/seat-link", params: { token: france.last } }
  end
  let(:host) { created.session }
  let(:hold) { ->(power, at) { { "format" => 1, "type" => "hold", "power" => power, "at" => at } } }
  let(:gem_order) { RulesEngine.powers.map { |power| power.id.to_s } }

  def reveal(number = 1) = host.post("/games/#{id}/host/phases/#{number}/reveal")

  # Every seat held and every unit holding: seven powers, 22 rows, no notes.
  def reveal_holds(number = 1)
    submit_every_seat!(game, game.reload.current_phase)
    reveal(number)
  end

  def page_of(session, path)
    session.get path
    Nokogiri::HTML5(session.response.body)
  end

  def seat_page = page_of(france_phone, "/games/#{id}")

  def results_of(page) = page.at_css("section[data-results]")

  def powers_in(node) = node.css(".result-group").map { |group| group["data-power"] }

  def folded?(node) = node.ancestors("details").any?

  describe "the seat page" do
    it "draws the seat's own group first and outside every closed section" do
      reveal_holds
      own = results_of(seat_page).at_css(".result-group")

      expect(own["data-power"]).to eq("france")
      expect(folded?(own)).to be(false)
    end

    it "puts every other group in one closed section, in the gem's order" do
      reveal_holds
      others = results_of(seat_page).at_css("details#other-powers")

      expect(others.key?("open")).to be(false)
      expect(others.at_css("summary h3").text).to eq("The other powers")
      expect(powers_in(others)).to eq(gem_order - [ "france" ])
      expect(others.at_css("summary span").text).to eq("6 powers, 19 orders")
    end

    it "keeps every row" do
      reveal_holds

      expect(results_of(seat_page).css(".result-row").size).to eq(22)
      expect(page_of(france_phone, "/games/#{id}/phases/1/results").css(".result-row").size).to eq(22)
    end

    it "shows a seat's own dislodged unit without opening anything" do
      revealed_phase_with(game, outcomes: [ [ hold.("france", "par"), :held, true, true ], [ hold.("england", "lon"), :held, true, false ] ],
                                dislodged: [ [ "france", "army", "par" ] ])
      tag = results_of(seat_page).at_css(".outcome-tag--dislodged")

      expect(tag).not_to be_nil
      expect(folded?(tag)).to be(false)
    end

    it "says a power with no group had no orders, before the other powers" do
      revealed_phase_with(game, outcomes: [ [ hold.("england", "lon"), :held, true, false ] ])
      results = results_of(seat_page)
      line = results.css("p").find { |p| p.text == "France had no orders in this phase." }

      expect(line).not_to be_nil
      expect(folded?(line)).to be(false)
      expect(results.css("p, details#other-powers").to_a.index(line)).to be < results.css("p, details#other-powers").to_a.index(results.at_css("details#other-powers"))
      expect(results.at_css("details#other-powers summary span").text).to eq("1 power, 1 order")
    end

    it "says it alone, with no closed section, when no power has a group" do
      revealed_phase_with(game, outcomes: [])
      results = results_of(seat_page)

      expect(results.text).to include("France had no orders in this phase.")
      expect(results.css("details")).to be_empty
    end

    it "counts the earlier phases in their closed section" do
      reveal_holds
      expect(results_of(seat_page).css("details#earlier-results")).to be_empty

      reveal_holds(2)
      earlier = results_of(seat_page).at_css("details#earlier-results")

      expect(earlier.key?("open")).to be(false)
      expect(earlier.at_css("summary h3").text).to eq("Earlier results")
      expect(earlier.at_css("summary span").text).to eq("1 phase")
      expect(earlier.css("a").map { |link| link["href"] }).to eq([ "/games/#{id}/phases/1/results" ])
    end

    it "folds the results of a game that is over the same way" do
      reveal_holds
      reveal_holds(2)
      game.reload.declare_draw!(2)
      results = results_of(seat_page)

      expect(game.reload).to be_over
      expect(results.at_css(".result-group")["data-power"]).to eq("france")
      expect(results.css("details").map { |section| section["id"] }).to eq(%w[other-powers earlier-results])
    end
  end

  describe "the results pages" do
    it "puts the seat's own group first on its results page, all open" do
      reveal_holds
      results = results_of(page_of(france_phone, "/games/#{id}/phases/1/results"))

      expect(powers_in(results)).to eq([ "france", *(gem_order - [ "france" ]) ])
      expect(results.css("details")).to be_empty
    end

    it "draws no closed section on the host's results page or on replaced results" do
      reveal_holds
      expect(results_of(page_of(host, "/games/#{id}/host/phases/1/results")).css("details")).to be_empty

      host.post "/games/#{id}/host/phases/1/reopen"
      reveal
      replaced = results_of(page_of(france_phone, "/games/#{id}/phases/1/replaced/1"))

      expect(replaced.css("details")).to be_empty
      expect(powers_in(replaced)).to eq(gem_order)
    end
  end
end
