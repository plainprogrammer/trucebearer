require "rails_helper"
require_relative "../support/results_fixtures"

# Spec 048 Story 3 (AC-3.1 to AC-3.5, AC-3.10, AC-3.11) and the results halves of AC-4.7 and AC-4.8: the exact sentences on the seat's and the
# host's results pages and on the seat page's and host page's latest results, from results the real engine made.
RSpec.describe "Results of a phase with absent powers", type: :request do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let!(:created) { create_game(power: "england") }
  let(:game) { created.game }
  let(:id) { game.public_id }
  let(:host) { created.session }
  let(:rule) { "Civil disorder: its units held." }

  def page = Nokogiri::HTML5(host.response.body)

  def group(power) = page.at_css("section[data-results] .result-group[data-power=#{power}]")

  def lines(power) = group(power).css(".absence-note p").map { |node| node.text.squish }

  # Every place the phase's results are drawn: the seat's and the host's results page, and the latest results on the seat page and host page.
  def each_surface
    { "seat results" => "/games/#{id}/phases/1/results", "host results" => "/games/#{id}/host/phases/1/results",
      "seat page" => "/games/#{id}", "host page" => "/games/#{id}/host" }.each do |name, path|
      host.get path
      expect(host.response).to have_http_status(:ok), name
      yield name
    end
  end

  def reveal_movement(orders: [])
    reveal_position!(game, units: [ %i[turkey fleet ank], %i[france army par] ], orders: orders)
  end

  it "says nobody held an unheld power and what the defaults did, on every surface (AC-3.1)" do
    reveal_movement

    each_surface do |name|
      expect(lines("turkey")).to eq([ "Nobody held Turkey.", rule ]), name
      expect(group("turkey").at_css(".absence-note")["class"]).to include("text-muted"), name
    end
  end

  it "says a held seat that sent nothing sent no orders (AC-3.2)" do
    game.take_seat!("france")
    reveal_movement

    each_surface { |name| expect(lines("france")).to eq([ "France sent no orders.", rule ]), name }
  end

  it "opens the note before the group's rows (AC-3.1)" do
    reveal_movement
    host.get "/games/#{id}/phases/1/results"

    expect(group("turkey").element_children.map(&:name)).to eq(%w[h3 div ul])
  end

  it "says the dislodged units were disbanded in a retreat phase and keeps the row's own note (AC-3.3)" do
    reveal_position!(game, units: [ %i[germany army vie] ], orders: [], phase: "retreat", dislodged: [ %i[austria army vie boh] ])

    each_surface do |name|
      expect(lines("austria")).to eq([ "Nobody held Austria.", "Civil disorder: its dislodged units were disbanded." ]), name
      expect(group("austria").text).to include("Removed (no order given)"), name
    end
  end

  it "draws a group with no rows for a power owed builds, with the count it was entitled to (AC-3.4)" do
    reveal_position!(game, units: [ %i[germany army pru], %i[russia army mos] ], orders: [], season: "fall", phase: "adjustment",
                           ownership: { kie: :germany, mun: :germany, war: :russia, mos: :russia })

    each_surface do |name|
      expect(lines("germany")).to eq([ "Nobody held Germany.", "Civil disorder: it was owed 1 build, and none were made." ]), name
      expect(group("germany").css(".result-row")).to be_empty, name
    end
  end

  it "says two builds in the plural (AC-3.4)" do
    reveal_position!(game, units: [ %i[germany army pru] ], orders: [], season: "fall", phase: "adjustment", ownership: { kie: :germany, mun: :germany, war: :germany })

    host.get "/games/#{id}/phases/1/results"
    expect(lines("germany")).to eq([ "Nobody held Germany.", "Civil disorder: it was owed 2 builds, and none were made." ])
  end

  it "says the engine chose the units to remove, and keeps the rows' own notes (AC-3.5)" do
    reveal_position!(game, units: [ %i[france army par], %i[france army mar], %i[france army bre] ], orders: [], season: "fall", phase: "adjustment",
                           ownership: { par: :france })

    each_surface do |name|
      expect(lines("france")).to eq([ "Nobody held France.", "Civil disorder: it owed 2 disbands, and the engine chose which units to remove." ]), name
      expect(group("france").css(".result-row").size).to eq(2), name
    end
  end

  it "says Entered by the host., and no absent note, for a power the host ordered, also after a reissue (AC-4.7, AC-3.11)" do
    france = game.step_in!(game.open_phase, "france", unheld: true).row.seat
    reveal_movement(orders: [ [ :hold, :france, :par ] ])
    game.reissue_seat!(france)

    each_surface do |name|
      expect(lines("france")).to eq([ "Entered by the host." ]), name
      expect(lines("turkey")).to eq([ "Nobody held Turkey.", rule ]), name
    end
  end

  it "draws an empty group, Entered by the host., when the host submitted no build (AC-4.8)" do
    germany = game.step_in!(game.open_phase, "germany", unheld: true).row.seat
    game.open_phase.update_columns(position: rules_position(units: [ %i[germany army pru] ], season: "fall", phase: "adjustment",
                                                            ownership: { kie: :germany, mun: :germany, war: :germany }))
    germany.save_orders!(game.open_phase, {}, submit: true)
    game.open_phase.reveal!

    each_surface do |name|
      expect(lines("germany")).to eq([ "Entered by the host." ]), name
      expect(group("germany").css(".result-row")).to be_empty, name
    end
  end

  it "draws an empty group, Entered by the host., for a movement power with no units that the host submitted for (AC-4.8)" do
    france = game.step_in!(game.open_phase, "france", unheld: true).row.seat
    game.open_phase.update_columns(position: rules_position(units: [ %i[turkey fleet ank] ]))
    france.save_orders!(game.open_phase, {}, submit: true)
    game.open_phase.reveal!

    each_surface do |name|
      expect(lines("france")).to eq([ "Entered by the host." ]), name
      expect(group("france").css(".result-row")).to be_empty, name
    end
  end

  it "draws the notes of the final phase of a won game on its results pages and the host page (AC-3.3)" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [ %i[germany army vie] ], orders: [], season: "fall", phase: "retreat",
                           dislodged: [ %i[austria army vie boh] ], ownership: centers.to_h { |center| [ center, :england ] })
    expect(game).to be_over

    each_surface do |name|
      expect(lines("austria")).to eq([ "Nobody held Austria.", "Civil disorder: its dislodged units were disbanded." ]), name
    end
  end

  it "says Nobody held France. when the host stepped in and entered nothing (AC-4.8)" do
    game.step_in!(game.open_phase, "france", unheld: true)
    reveal_movement

    host.get "/games/#{id}/phases/1/results"
    expect(lines("france")).to eq([ "Nobody held France.", rule ])
  end

  describe "a phase with no absent power (AC-3.10)" do
    before do
      %w[france turkey].each { |power| game.take_seat!(power) }
      game.open_phase.update_columns(position: rules_position(units: [ %i[turkey fleet ank], %i[france army par], %i[england army lon] ]))
      game.seats.each { |seat| seat.save_orders!(game.open_phase, {}, submit: true) }
      game.open_phase.reveal!
    end

    let(:results) { PhaseResults.new(game.phases.find_by!(number: 1)) }

    def drawn(path)
      host.get path
      host.response.body.then { |body| Nokogiri::HTML5(body) }.css("section[data-results] .result-group")
        .map { |node| [ node["data-power"], node.css(".result-group__rows > li").size ] }
    end

    it "draws the results' own groups in their own order, and no note" do
      expected = results.groups.map { |group| [ group.power, group.rows.size ] }
      expect(expected).not_to be_empty
      expect(drawn("/games/#{id}/phases/1/results")).to eq(expected)
      expect(host.response.body).not_to include("absence-note")
    end

    it "draws the host's reading order, and no note" do
      expected = results.reading_groups.map { |group| [ group.power, group.rows.size ] }
      expect(drawn("/games/#{id}/host/phases/1/results")).to eq(expected)
      expect(host.response.body).not_to include("absence-note")
      expect(host.response.body).not_to include("Civil disorder")
    end

    it "draws no note on the seat page or the host page either" do
      [ "/games/#{id}", "/games/#{id}/host" ].each do |path|
        host.get path
        expect(host.response.body).not_to include("absence-note"), path
        expect(host.response.body).not_to include("Civil disorder"), path
      end
    end
  end
end
