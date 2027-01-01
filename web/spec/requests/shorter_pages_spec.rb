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
      expect(others.at_css("summary > span").text).to eq("6 powers, 19 orders")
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
      expect(earlier.at_css("summary > span").text).to eq("1 phase")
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

  describe "the host page" do
    def host_page = page_of(host, "/games/#{id}/host")

    def section(page, id) = page.at_css("details##{id}")

    def summary_of(page, id) = section(page, id).at_css("summary > span").text

    # What the page draws, top to bottom, of the parts whose order matters.
    def outline(page)
      page.css("main > .stack > *").filter_map do |node|
        if node.name == "a" && node.text == "Your own seat" then :own_seat
        elsif node.text.include?("The host reopened") then :reopening
        elsif node["class"].to_s.include?("drift-flag") then :flag
        elsif node["aria-labelledby"] == "reveal-heading" then :reveal
        elsif node.key?("data-results") then :results
        elsif node["aria-labelledby"] == "host-heading" then :host
        end
      end
    end

    it "puts Reveal above the results, once" do
      reveal_holds
      reveal_holds(2)
      host.post "/games/#{id}/host/phases/2/reopen"
      france_phone.post "/games/#{id}/phases/2/board-flag", params: { flag: { note: "Mine has moved" } }
      page = host_page

      expect(outline(page)).to eq(%i[own_seat reopening flag reveal results host])
      expect(page.css("#seat-status").size).to eq(1)
      top = page.at_css("section[aria-labelledby=reveal-heading]")
      expect(top.at_css("h2#reveal-heading").text).to eq("Reveal")
      expect(top.at_css("h3#who-has-submitted")).not_to be_nil
      expect(top.at_css("#seat-status")).not_to be_nil
      expect(top.css("a.button").map(&:text)).to eq([ "Reveal orders" ])
      expect(page.at_css("section[aria-labelledby=host-heading]").text).not_to include("Reveal orders", "Who has submitted")
    end

    it "keeps the turn block's Review and reveal above the Reveal block" do
      submit_every_seat!(game, game.current_phase)
      page = host_page
      both = page.css("#turn, section[aria-labelledby=reveal-heading]").map { |node| node["id"] || node["aria-labelledby"] }

      expect(both).to eq(%w[turn reveal-heading])
      expect(page.at_css("#turn a.button").text).to eq("Review and reveal")
    end

    it "has no Reveal block in a game that is over" do
      reveal_holds
      game.reload.declare_draw!(1)

      expect(host_page.css("#reveal-heading")).to be_empty
      expect(host_page.css("details#step-in")).to be_empty
    end

    it "folds each power's results in the reading order, open only where a unit was dislodged" do
      revealed_phase_with(game, outcomes: [ [ hold.("austria", "vie"), :held, true, false ], [ hold.("england", "lon"), :held, true, false ],
                                            [ hold.("france", "par"), :held, true, true ] ],
                                dislodged: [ [ "france", "army", "par" ] ], paradox: true)
      results = results_of(host_page)

      expect(powers_in(results)).to eq(%w[france austria england])
      expect(results.css("details").map { |node| node["id"] }).to eq(%w[results-france results-austria results-england])
      expect(results.css("details[open]").map { |node| node["id"] }).to eq(%w[results-france])
      expect(results.css("details > summary h3 .power-badge").size).to eq(3)
      expect(results.css("details > summary > span").map(&:text)).to include("1 dislodged", "1 held")
      expect(results.css(".result-group h3").size).to eq(3)
      %w[data-paradox data-dislodged].each do |marker|
        expect(results.css("[#{marker}]")).not_to be_empty
        expect(results.css("details [#{marker}]")).to be_empty
      end
    end

    it "says no orders, and the host's entry, in a power's summary" do
      germany = game.step_in!(game.open_phase, "germany", unheld: true).row.seat
      game.open_phase.update_columns(position: rules_position(units: [ %i[germany army pru], %i[russia army mos] ], season: "fall", phase: "adjustment",
                                                             ownership: { kie: :germany, mun: :germany, war: :russia, mos: :russia }))
      germany.save_orders!(game.open_phase, {}, submit: true)
      game.open_phase.reveal!
      page = host_page

      expect(summary_of(page, "results-germany")).to eq("no orders, entered by the host")
      expect(summary_of(page, "results-russia")).to eq("no orders")
      expect(section(page, "results-russia").at_css(".absence-note")).not_to be_nil
    end

    it "counts the changed rows of a phase revealed again" do
      france.first.save_orders!(game.current_phase, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
      reveal
      host.post "/games/#{id}/host/phases/1/reopen"
      france.first.save_orders!(game.reload.open_phase, { "par" => json_of(move(:france, :par, :bur)) }, submit: true)
      reveal

      expect(summary_of(host_page, "results-france")).to end_with(", 1 changed")
    end

    it "links every power's results below the groups, and not when there is no group" do
      reveal_holds
      link = results_of(host_page).at_css("a.button.button--secondary")

      expect([ link.text, link["href"] ]).to eq([ "Read every power's results", "/games/#{id}/host/phases/1/results" ])
      expect(link.ancestors("details")).to be_empty

      other = create_game(power: "england")
      revealed_phase_with(other.game, outcomes: [], seated: true)
      other.session.get "/games/#{other.game.public_id}/host"
      empty = Nokogiri::HTML5(other.session.response.body)

      expect(empty.css("section[data-results]")).not_to be_empty
      expect(empty.text).not_to include("Read every power's results")
    end

    it "keeps every control of the host page" do
      reveal_holds
      page = host_page
      main = page.at_css("section[aria-labelledby=host-heading]")
      history = main.css("a").find { |link| link.text == "Game history" }

      expect(history.ancestors("details")).to be_empty
      expect(section(page, "seats").css("li").size).to eq(7)
      expect(section(page, "seats").text).to include("Reissue seat", "can't come can be replaced by a stand-in")
      expect(section(page, "step-in").css("[data-step-in-entry] li").size).to eq(6)
      expect(section(page, "change-game").css("a").map(&:text)).to eq([ "Edit the board", "Declare a draw after Spring 1901 · Movement",
                                                                        "Reopen Spring 1901 · Movement", "Retire this game" ])
      expect(%w[seats step-in change-game].map { |id| section(page, id).at_css("summary h3").text })
        .to eq([ "Seats", "Step into a seat", "Change or end the game" ])
      expect(summary_of(page, "seats")).to eq("7 held")
      expect(summary_of(page, "step-in")).to eq("order for a player who can't")
      expect(summary_of(page, "change-game")).to eq("edit the board, draw, reopen, retire")
      expect(section(page, "step-in").key?("open")).to be(false)
      expect(section(page, "change-game").key?("open")).to be(false)
    end

    it "keeps Seats open while joining is open, with the code and Close joining outside it" do
      page = host_page

      expect(section(page, "seats").key?("open")).to be(true)
      expect(summary_of(page, "seats")).to eq("2 held, 5 not held")
      [ ".qr-card", "a[href='/games/#{id}/host/close']" ].each do |part|
        expect(page.at_css(part)).not_to be_nil, part
        expect(page.at_css(part).ancestors("details")).to be_empty, part
      end

      game.close_joining!
      expect(section(host_page, "seats").key?("open")).to be(false)
      expect(host_page.text).to include("Joining is closed.")
    end

    it "names only the controls it offers, and draws no section when there is none" do
      game.retire!
      expect(host_page.css("details#change-game")).to be_empty

      other = create_game(power: "england")
      revealed_phase_with(other.game, outcomes: [])
      other.game.reload.declare_draw!(1)
      other.session.get "/games/#{other.game.public_id}/host"

      expect(summary_of(Nokogiri::HTML5(other.session.response.body), "change-game")).to eq("reopen, retire")
    end
  end
end
