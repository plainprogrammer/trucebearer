require "rails_helper"
require_relative "../support/rules_helpers"

# Issue #200: the pull request's media. The owners form and the board page in an adjustment phase, with the wording that says
# saving an owner edit clears the saved orders. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal run and
# CI skip it.
RSpec.describe "Pull request media: the position editor's wording in an adjustment phase", type: :system, media: true do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }

  before do
    game.current_phase.update_columns(position: rules_position(units: [ [ :england, :army, :yor ], [ :england, :fleet, :nth ] ],
                                                                ownership: { lon: :england, edi: :england, lvp: :england, nwy: :england },
                                                                phase: "adjustment", season: "fall"))
  end

  it "captures the owners form and the board page" do
    with_viewport(360, 720) do
      sign_in_as_host(started)
      visit "/games/#{game.public_id}/host/phases/1/position/owners"
      expect(page).to have_css(".field__hint", text: "Saving this clears every seat's saved orders for this phase.")
      media.screenshot("owners-form-adjustment")

      visit "/games/#{game.public_id}/host/phases/1/position"
      expect(page).to have_text("or a supply center's owner clears every seat's saved orders")
      media.screenshot("board-intro-adjustment")
    end
  end
end
