require "rails_helper"
require_relative "../support/results_fixtures"

# A fleet on a split coast is named with its coast in the results (docs/behavior/results-and-history.md, "Results").
RSpec.describe "a fleet's coast in the results", type: :view do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }

  def order(type, power, at, **rest) = { "format" => 1, "type" => type, "power" => power, "at" => at }.merge(rest.transform_keys(&:to_s))

  def draw(results, kind: :seat, banners: false)
    html = render(partial: "results/section", locals: { results: results, kind: kind, game: game, earlier: [], banners: banners, skip: false })
    Nokogiri::HTML5.fragment(html)
  end

  def lines(fragment, part)
    fragment.css(".result-row").to_h { |row| [ row["data-province"], row.at_css(".result-row__#{part}").text.squish ] }
  end

  { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
    it "names a fleet on Spain's #{word} and supports of it, and an army on a split coast without one" do
      phase = revealed_phase_with(game, units: [ [ :france, :fleet, :spa, coast ], [ :france, :army, :mar ], [ :italy, :army, :bul ] ],
                                        outcomes: [ [ order("hold", "france", "spa"), :held, true, false ],
                                                    [ order("support_hold", "france", "mar", target: "spa"), :given, true, false ],
                                                    [ order("hold", "italy", "bul"), :held, true, false ] ])
      results = draw(PhaseResults.new(phase))

      expect(lines(results, "unit")).to include("spa" => "Fleet in Spain (SPA), #{word}", "bul" => "Army in Bulgaria (BUL)", "mar" => "Army in Marseilles (MAR)")
      expect(lines(results, "order")["mar"]).to eq("Support hold in Spain (SPA), #{word}")
    end
  end

  it "names the dislodged fleet's coast, not the unit that now holds the province" do
    phase = reveal_position!(game, units: [ %i[germany army spa] ], phase: "retreat", dislodged: [ [ :france, :fleet, :spa, :mar, :sc ] ],
                                   orders: [ [ :retreat, :france, :spa, { destination: { "province" => "gol", "coast" => nil } } ] ])

    expect(lines(draw(PhaseResults.new(phase)), "unit")).to eq("spa" => "Fleet in Spain (SPA), south coast")
  end

  it "leaves a row for a unit that is not the power's own as it was, whoever's fleet stands there" do
    phase = revealed_phase_with(game, units: [ %i[england fleet spa sc] ], outcomes: [ [ order("hold", "france", "spa"), :void, true, false ] ])

    expect(lines(draw(PhaseResults.new(phase)), "unit")).to eq("spa" => "Order for Spain (SPA)")
  end

  it "reads replaced results' coasts from the position they were adjudicated from" do
    phase = revealed_phase_with(game, units: [ %i[france fleet spa sc], %i[france army mar] ],
                                      outcomes: [ [ order("hold", "france", "spa"), :held, true, false ],
                                                  [ order("support_hold", "france", "mar", target: "spa"), :given, true, false ] ])
    record = phase.reopenings.create!(results: phase.adjudication, position: rules_position(units: [ %i[france fleet spa nc], %i[france army mar] ]),
                                      revealed_at: phase.revealed_at,
                                      discarded: { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [], "drift_flags" => [] })

    results = draw(PhaseResults.new(phase, replaced: record))

    expect(lines(results, "unit")).to include("spa" => "Fleet in Spain (SPA), north coast")
    expect(lines(results, "order")["mar"]).to eq("Support hold in Spain (SPA), north coast")
  end

  it "gives each dislodged banner its unit's coast, from the position after the phase" do
    phase = revealed_phase_with(game, dislodged: [ %w[france fleet spa sc], %w[italy army bul] ], outcomes: [])

    expect(PhaseResults.new(phase).banners.map { |banner| [ banner.province, banner.coast ] }).to contain_exactly([ "spa", "sc" ], [ "bul", nil ])
  end
end
