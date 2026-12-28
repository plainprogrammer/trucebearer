require "rails_helper"
require_relative "../support/rules_helpers"

# Pull request media for Issue #334: a coast fleet in "Check the board", on the order list and on the picker, at phone width.
RSpec.describe "Pull request media: a fleet's coast on the order screens", type: :system, media: true do
  include RulesHelpers

  it "captures the same words on the three screens" do
    started = Game.start!(host: host_account, power: "russia")
    game = started.game
    units = [ [ :russia, :fleet, :stp, :sc ], [ :russia, :fleet, :bot ], [ :russia, :fleet, :bul, :ec ], [ :russia, :army, :mos ] ]
    game.current_phase.update_columns(position: rules_position(units: units, ownership: { mos: :russia, sev: :russia, stp: :russia, war: :russia }))
    support = rules_order(:support_move, :russia, :stp, from: "bot", to: "lvn")
    game.seats.find_by(power: "russia").save_orders!(game.current_phase, { "stp" => json_of(support) })
    visit "/games/#{game.public_id}/seat-link?token=#{started.seat_token}"

    with_viewport(360, 780) do
      visit "/games/#{game.public_id}"
      unfold_board_check
      expect(page).to have_css(".board-check .unit-row__unit", text: "south coast")
      execute_script("document.querySelector('.board-check').scrollIntoView()")
      media.screenshot("check-the-board")

      visit "/games/#{game.public_id}/phases/1/orders"
      expect(page).to have_css(".unit-row__unit", text: "south coast")
      media.screenshot("order-list")

      click_on "Fleet in St Petersburg"
      expect(page).to have_css(".picker__unit", text: "south coast")
      media.screenshot("picker")
    end
  end
end
