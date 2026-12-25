require "rails_helper"
require_relative "../support/results_fixtures"

# Pull request media: result rows of moves across the sea, at phone width. Nothing in an interaction changes, so there is no clip.
# Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media).
RSpec.describe "Pull request media: convoyed moves in results", type: :system, media: true do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let!(:england) { game.take_seat!("england") }

  it "captures a carried move and one whose convoy was disrupted" do
    to_norway = [ :move, :england, :lon, { destination: { "province" => "nwy", "coast" => nil } } ]
    convoy = [ :convoy, :france, :nth, { from: "lon", to: "nwy" } ]

    with_viewport(360, 740) do
      visit "/games/#{game.public_id}/seat-link?token=#{england.last}"

      reveal_position!(game, units: [ %i[england army lon], %i[france fleet nth] ], orders: [ to_norway, convoy ])
      visit "/games/#{game.public_id}/phases/1/results"
      expect(page).to have_css(".result-row__order", text: "Move to Norway (NWY) by convoy")
      media.screenshot("results-convoy-carried")

      attack = [ [ :move, :germany, :hel, { destination: { "province" => "nth", "coast" => nil } } ],
                 [ :support_move, :germany, :ska, { from: "hel", to: "nth" } ] ]
      reveal_position!(game, units: [ %i[england army lon], %i[france fleet nth], %i[germany fleet hel], %i[germany fleet ska] ],
                             orders: [ to_norway, convoy, *attack ])
      visit "/games/#{game.public_id}/phases/2/results"
      expect(page).to have_css(".outcome-tag", text: "Convoy disrupted")
      expect(page).to have_css(".result-row__order", text: "Move to Norway (NWY) by convoy")
      media.screenshot("results-convoy-failed")
    end
  end
end
