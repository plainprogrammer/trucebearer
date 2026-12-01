require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 029 AC-4.1, AC-4.2: the dislodged banners and the paradox warning on real gem output, from two positions of the DATC
# (sections 6.D.9 and 6.F.14), written as data and revealed through the seats.
RSpec.describe "Real results (spec 029 D4)", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  def page(session) = Nokogiri::HTML5(session.response.body)

  def tags(page, power, province) = page.css(".result-group[data-power=#{power}] .result-row[data-province=#{province}] .outcome-tag").map(&:text)

  describe "DATC 6.D.9: a dislodged holder and an unmatched support (AC-4.1)" do
    let(:created) { create_game(power: "italy") }
    let(:game) { created.game }
    let(:id) { game.public_id }
    before do
      reveal_position!(game, units: [ %i[italy army ven], %i[italy army tyr], %i[austria army alb], %i[austria army tri] ],
                             orders: [ [ :move, :italy, :ven, { destination: { "province" => "tri", "coast" => nil } } ],
                                       [ :support_move, :italy, :tyr, { from: "ven", to: "tri" } ],
                                       [ :support_move, :austria, :alb, { from: "tri", to: "ser" } ],
                                       [ :hold, :austria, :tri ] ])
    end

    it "gives the host one banner for the dislodged army, equal to the Dislodged tags, with no Held tag on its row" do
      created.session.get "/games/#{id}/host"
      host = page(created.session)

      expect(host.css("[data-dislodged]").map(&:text)).to eq([ "Warning: Austria's army in TRI was dislodged. It retreats or disbands in the next phase." ])
      expect(host.css("[data-dislodged]").size).to eq(host.css(".outcome-tag--dislodged").size)
      expect(host.css("[data-dislodged]").size).to eq(game.history.first.adjudication.position.dislodged_units.size)
      expect(tags(host, "austria", "tri")).to eq([ "Dislodged" ])
      expect(tags(host, "austria", "alb")).to eq([ "Not used" ])
    end

    it "shows a seat the same tags and no banner" do
      created.session.get "/games/#{id}"
      seat = page(created.session)

      expect(tags(seat, "austria", "tri")).to eq([ "Dislodged" ])
      expect(tags(seat, "austria", "alb")).to eq([ "Not used" ])
      expect(seat.css("[data-dislodged]")).to be_empty
    end
  end

  describe "DATC 6.F.14: the simplest convoy paradox (AC-4.2)" do
    let(:created) { create_game(power: "england") }
    let(:game) { created.game }
    let(:id) { game.public_id }
    before do
      reveal_position!(game, units: [ %i[england fleet lon], %i[england fleet wal], %i[france army bre], %i[france fleet eng] ],
                             orders: [ [ :support_move, :england, :lon, { from: "wal", to: "eng" } ],
                                       [ :move, :england, :wal, { destination: { "province" => "eng", "coast" => nil } } ],
                                       [ :move, :france, :bre, { destination: { "province" => "lon", "coast" => nil } } ],
                                       [ :convoy, :france, :eng, { from: "bre", to: "lon" } ] ])
    end

    it "completes the reveal, opens the next phase, and shows one paradox warning on the host page and the seat page" do
      expect(game.history.first.adjudication.to_h["paradox"]).to be(true)
      expect(game.current_phase.number).to eq(2)
      [ "/games/#{id}/host", "/games/#{id}" ].each do |path|
        created.session.get path
        expect(page(created.session).css("section[data-results] [data-paradox]").size).to eq(1), path
      end
    end

    # Since gem 0.3.0 the outcomes of a flagged board are specified (spec 045 AC-3.2).
    it "settles the paradox: the convoying fleet is set aside and dislodged, and the host's banner and tags say so" do
      outcomes = game.history.first.adjudication.to_h["outcomes"]
      convoy = outcomes.find { |o| o["order"]["type"] == "convoy" }
      expect([ convoy["result"], convoy["dislodged"] ]).to eq([ "disrupted", true ])
      expect(outcomes.to_h { |o| [ [ o["order"]["type"], o["order"]["at"] ], o["result"] ] }).to eq(
        [ "move", "wal" ] => "succeeded", [ "support_move", "lon" ] => "given", [ "move", "bre" ] => "no_route", [ "convoy", "eng" ] => "disrupted")

      created.session.get "/games/#{id}/host"
      host = page(created.session)
      expect(host.css("[data-dislodged]").map(&:text)).to eq([ "Warning: France's fleet in ENG was dislodged. It retreats or disbands in the next phase." ])
      expect(tags(host, "france", "eng")).to eq([ "Dislodged", "Convoy disrupted" ])
    end
  end

  # DATC 6.F.16: both attacks on the convoying fleet bounce, so the paradox rule sets it aside without dislodging it (spec 045 AC-3.1, #134).
  describe "DATC 6.F.16: a convoy set aside by the paradox rule and not dislodged (spec 045 AC-3.1)" do
    let(:created) { create_game(power: "england") }
    let(:game) { created.game }
    let(:id) { game.public_id }
    before do
      to = ->(province) { { "province" => province, "coast" => nil } }
      reveal_position!(game, units: [ %i[england fleet lon], %i[england fleet wal], %i[france army bre], %i[france fleet eng],
                                      %i[germany fleet nth], %i[germany fleet bel] ],
                             orders: [ [ :support_move, :england, :lon, { from: "wal", to: "eng" } ],
                                       [ :move, :england, :wal, { destination: to.("eng") } ],
                                       [ :move, :france, :bre, { destination: to.("lon") } ],
                                       [ :convoy, :france, :eng, { from: "bre", to: "lon" } ],
                                       [ :support_move, :germany, :nth, { from: "bel", to: "eng" } ],
                                       [ :move, :germany, :bel, { destination: to.("eng") } ] ])
    end

    it "stores the convoy as disrupted and not dislodged, and shows the Convoy disrupted tag alone, with no dislodged banner" do
      convoy = game.history.first.adjudication.to_h["outcomes"].find { |o| o["order"]["type"] == "convoy" }
      expect([ convoy["result"], convoy["dislodged"] ]).to eq([ "disrupted", false ])
      expect(game.history.first.adjudication.position.dislodged_units).to be_empty

      [ "/games/#{id}/host", "/games/#{id}" ].each do |path|
        created.session.get path
        shown = page(created.session)
        expect(tags(shown, "france", "eng")).to eq([ "Convoy disrupted" ]), path
        expect(shown.css("[data-dislodged]")).to be_empty, path
        expect(shown.css("section[data-results] [data-paradox]").size).to eq(1), path
      end
    end
  end

  # Spec 046 AC-6.1, AC-6.2, AC-6.7: a retreat phase played through the seats and the real engine, read on the pages.
  describe "a retreat phase (spec 046 AC-6.1, AC-6.2, AC-6.7)" do
    let(:created) { create_game(power: "austria") }
    let(:game) { created.game }
    let(:id) { game.public_id }
    before do
      to = ->(province) { { "province" => province, "coast" => nil } }
      reveal_position!(game, units: [ %i[germany army vie], %i[germany army war] ], phase: "retreat",
                             dislodged: [ %i[austria army vie boh], %i[russia army war pru] ],
                             orders: [ [ :retreat, :austria, :vie, { destination: to.("gal") } ], [ :retreat, :russia, :war, { destination: to.("gal") } ] ])
    end

    it "shows the dislodged units, the order lines and the tags on the host page, the seat page and the phase's results page" do
      [ "/games/#{id}/host", "/games/#{id}", "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ].each do |path|
        created.session.get path
        expect(created.session.response).to have_http_status(:ok), path
        shown = page(created.session)
        expect(tags(shown, "austria", "vie")).to eq([ "Bounced" ]), path
        expect(shown.css(".result-group[data-power=austria] .result-row__unit").map { |e| e.text.squish }).to eq([ "Army in Vienna (VIE)" ]), path
        expect(shown.css(".result-group[data-power=austria] .result-row__order").map(&:text)).to eq([ "Retreat to Galicia (GAL)" ]), path
        expect(shown.css(".result-row__note").map(&:text)).to eq([ "Bounced, so it was disbanded" ] * 2), path
      end
    end
  end

  # Spec 046 AC-6.1, AC-6.3, AC-6.4: an adjustment phase played through the seats and the real engine, read on the pages. Russia builds an
  # army in MOS and a fleet on the south coast of STP; France disbands its army in BUR; England sends nothing and loses a unit to civil disorder.
  describe "an adjustment phase (spec 046 AC-6.1, AC-6.3, AC-6.4)" do
    let(:created) { create_game(power: "russia") }
    let(:game) { created.game }
    let(:id) { game.public_id }
    let(:paths) { [ "/games/#{id}/host", "/games/#{id}", "/games/#{id}/phases/1/results", "/games/#{id}/host/phases/1/results" ] }

    before do
      reveal_position!(game, units: [ %i[france army par], %i[france army bur], %i[england army yor], %i[england army wal] ], phase: "adjustment",
                             season: "fall", ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia, par: :france, lon: :england },
                             orders: [ [ :build, :russia, :mos, { unit_type: "army", coast: nil } ],
                                       [ :build, :russia, :stp, { unit_type: "fleet", coast: "sc" } ],
                                       [ :disband, :france, :bur ] ])
    end

    def row(shown, power, province) = shown.at_css(".result-group[data-power=#{power}] .result-row[data-province=#{province}]")

    def each_page
      paths.each do |path|
        created.session.get path
        expect(created.session.response).to have_http_status(:ok), path
        yield page(created.session), path
      end
    end

    it "draws a build as 'Build in ...' with its order line, the ordered type's icon and its tag, and a disband and an implied disband as units" do
      each_page do |shown, path|
        mos = row(shown, "russia", "mos")
        expect(mos.at_css(".result-row__unit").text.squish).to eq("Build in Moscow (MOS)"), path
        expect(mos.at_css(".result-row__order").text).to eq("Build an army"), path
        expect(mos.at_css("svg.unit-icon")["class"]).to include("unit-icon--russia"), path
        expect(mos.at_css(".result-row__note")).to be_nil, path
        expect(tags(shown, "russia", "mos")).to eq([ "Succeeded" ]), path

        stp = row(shown, "russia", "stp")
        expect(stp.at_css(".result-row__unit").text.squish).to eq("Build in St Petersburg (STP)"), path
        expect(stp.at_css(".result-row__order").text).to eq("Build a fleet, south coast"), path
        expect(stp.at_css("svg.unit-icon")).to be_present, path

        bur = row(shown, "france", "bur")
        expect(bur.at_css(".result-row__unit").text.squish).to eq("Army in Burgundy (BUR)"), path
        expect(bur.at_css(".result-row__order").text).to eq("Disband"), path
        expect(tags(shown, "france", "bur")).to eq([ "Disbanded" ]), path

        implied = shown.css(".result-group[data-power=england] .result-row")
        expect(implied.size).to eq(1), path
        expect(implied.first.at_css(".result-row__unit").text.squish).to match(/\AArmy in .* \(\w{3}\)\z/), path
        expect(implied.first.at_css(".result-row__order").text).to eq("Disband"), path
        expect(implied.first.at_css(".result-row__note").text).to eq("Removed (no order given)"), path
        expect(implied.first.css(".outcome-tag").map(&:text)).to eq([ "Disbanded" ]), path
      end
    end

    it "draws a build the engine did not carry out, written straight to the stored result, with its words and the tag 'Not carried out'" do
      phase = game.history.first
      hash = phase.adjudication.to_h
      outcome = hash["outcomes"].find { |entry| entry["order"]["at"] == "mos" }
      outcome["result"] = "ignored"
      phase.update_columns(adjudication: RulesEngine.load_adjudication(hash))

      each_page do |shown, path|
        mos = row(shown, "russia", "mos")
        expect(mos.at_css(".result-row__unit").text.squish).to eq("Build in Moscow (MOS)"), path
        expect(mos.at_css(".result-row__order").text).to eq("Build an army"), path
        expect(tags(shown, "russia", "mos")).to eq([ "Not carried out" ]), path
      end
    end
  end
end
