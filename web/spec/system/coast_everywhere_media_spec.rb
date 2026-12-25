require "rails_helper"
require_relative "../support/results_fixtures"

# Pull request media: a coast fleet named on the picker, the order list, the results and the line for a stuck fleet, at phone
# width. Nothing in an interaction changes, so there is no clip. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media).
RSpec.describe "Pull request media: a fleet's coast wherever it is named", type: :system, media: true do
  include ResultsFixtures

  let(:started) { Game.start!(host: host_account, power: "england") }
  let(:game) { started.game }
  let(:id) { game.public_id }

  it "captures the support picker and the order list it leads to" do
    game.current_phase.update_columns(position: rules_position(units: [ %i[england fleet bal], [ :russia, :fleet, :stp, :sc ] ]))
    visit "/games/#{id}/seat-link?token=#{started.seat_token}"

    with_viewport(360, 780) do
      visit "/games/#{id}/phases/1/orders"
      click_on "Fleet in Baltic Sea"
      click_on "Support"
      expect(page).to have_css(".picker__choice", text: "south coast")
      media.screenshot("picker-choices")

      click_on "Fleet in St Petersburg"
      expect(page).to have_css(".picker__trail", text: "south coast")
      media.screenshot("picker-trail")

      click_on "Gulf of Bothnia"
      expect(page).to have_css(".unit-row__order", text: "south coast")
      media.screenshot("order-list")
    end
  end

  it "captures the host's results and the stuck fleet's line" do
    reveal_position!(game, units: [ %i[russia fleet bot], %i[russia army lvn], %i[russia army fin], %i[england fleet stp sc] ],
                           orders: [ [ :move, :russia, :bot, { destination: { "province" => "stp", "coast" => "sc" } } ],
                                     [ :support_move, :russia, :lvn, { from: "bot", to: "stp" } ] ])
    visit "/games/#{id}/seat-link?token=#{started.seat_token}"
    sign_in_browser(host_account)

    with_viewport(360, 780) do
      visit "/games/#{id}/host"
      expect(page).to have_css("[data-dislodged]", text: "south coast")
      execute_script("document.querySelector('[data-dislodged]').scrollIntoView()")
      media.screenshot("host-results")

      visit "/games/#{id}"
      expect(page).to have_css("main p", text: "nowhere to retreat")
      execute_script("Array.from(document.querySelectorAll('main p')).find((p) => p.textContent.includes('nowhere to retreat')).scrollIntoView()")
      media.screenshot("nowhere-to-retreat")
    end
  end
end
