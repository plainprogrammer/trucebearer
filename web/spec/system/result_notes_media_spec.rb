require "rails_helper"
require_relative "../support/results_fixtures"

# Pull request media: the reworded notes, at phone width. Nothing in an interaction changes, so there is no clip.
# Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media).
RSpec.describe "Pull request media: order and result notes", type: :system, media: true do
  include ResultsFixtures

  around { |example| with_passphrase { example.run } }

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }

  def results_of(number) = "/games/#{id}/phases/#{number}/results"

  it "captures the order list, the disband screen and the notes under result rows" do
    with_viewport(360, 740) do
      visit "/games/#{id}/seat-link?token=#{england.last}"

      phase = game.open_phase
      phase.update_columns(position: rules_position(units: [ %i[england army lon], %i[england fleet nth], %i[england army lvp],
                                                             %i[england fleet nao], %i[england fleet nwg] ]))
      england.first.save_orders!(phase.reload, { "lon" => json_of(move(:england, :lon, :nwy)), "lvp" => json_of(move(:england, :lvp, :nwy)),
                                                 "nth" => json_of(rules_order(:convoy, :england, :nth, from: "lon", to: "nwy")) })
      visit "/games/#{id}/phases/1/orders"
      expect(page).to have_css(".unit-row__order", text: "convoy ordered")
      media.screenshot("order-list-convoy")

      # England's army is given no order, and its other army an order the rules refuse.
      position = rules_position(units: [ %i[england army lon], %i[england army yor] ])
      revealed_phase_with_result(game, RulesEngine.adjudicate(position, [ rules_order(:support_hold, :england, :yor, target: "mos") ]), position: position)
      visit results_of(1)
      expect(page).to have_css(".result-row__note", text: "Not a legal order, so it held")
      media.screenshot("results-holds")

      reveal_position!(game, units: [ %i[germany army vie], %i[germany army bud], %i[germany army gal], %i[germany army tri],
                                      %i[germany army tyr], %i[germany army war] ],
                             phase: "retreat", dislodged: [ %i[austria army vie boh], %i[russia army war pru] ], orders: [])
      visit results_of(2)
      expect(page).to have_css(".result-row__note", text: "Removed (nowhere to retreat)")
      media.screenshot("results-retreat")

      Capybara.using_session(:host) do
        with_viewport(360, 740) do
          sign_in_as_host(started)
          visit "/games/#{id}/host/phases/2/results"
          expect(page).to have_css(".result-group--reading .result-row__note", text: "Removed (nowhere to retreat)")
          media.screenshot("host-reading-retreat")
        end
      end

      game.open_phase.update_columns(position: rules_position(units: [ %i[england army lon], %i[england army edi] ],
                                                             ownership: { lon: :england }, season: "fall", phase: "adjustment"))
      visit "/games/#{id}/phases/3/orders"
      expect(page).to have_text("If you don't choose")
      media.screenshot("disband-note")
    end
  end
end
