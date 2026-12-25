require "rails_helper"
require_relative "../support/results_fixtures"

# The two sentences of the results that name a coast fleet: a support of a move by it, and the host's dislodged banner.
RSpec.describe "a coast fleet's sentences in the results", type: :view do
  include ResultsFixtures

  let(:game) { Game.start!(host: host_account, power: "england").game }

  def order(type, power, at, **rest) = { "format" => 1, "type" => type, "power" => power, "at" => at }.merge(rest.transform_keys(&:to_s))

  def draw(phase, banners: false)
    html = render(partial: "results/section", locals: { results: PhaseResults.new(phase), kind: :host, game: game, earlier: [], banners: banners, skip: false })
    Nokogiri::HTML5.fragment(html)
  end

  { "nc" => "north coast", "sc" => "south coast" }.each do |coast, word|
    it "words a support of a move by a fleet on Spain's #{word}, and its banner when dislodged" do
      phase = revealed_phase_with(game, units: [ [ :france, :fleet, :spa, coast ], [ :france, :fleet, :wes ] ], dislodged: [ [ "france", "fleet", "spa", coast ] ],
                                        outcomes: [ [ order("support_move", "france", "wes", from: "spa", to: "mao"), :cut, true, false ] ])
      results = draw(phase, banners: true)

      expect(results.at_css(".result-row__order").text).to eq("Support Spain (SPA), #{word}, to Mid-Atlantic Ocean (MAO)")
      expect(results.at_css("[data-dislodged]").text)
        .to eq("Warning: France's fleet in Spain (SPA), #{word}, was dislodged. It retreats or disbands in the next phase.")
    end
  end

  it "keeps an army's banner on a split-coast province as it was" do
    phase = revealed_phase_with(game, dislodged: [ %w[france army spa] ], outcomes: [])

    expect(draw(phase, banners: true).at_css("[data-dislodged]").text).to eq("Warning: France's army in SPA was dislodged. It retreats or disbands in the next phase.")
  end
end
