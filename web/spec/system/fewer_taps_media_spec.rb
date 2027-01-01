require "rails_helper"
require_relative "../support/rules_helpers"

# Pictures of a unit's first screen for the pull request (MEDIA=1 only; bin/pr-media).
RSpec.describe "Pull request media: ordering in fewer taps", type: :system, media: true do
  include RulesHelpers

  def seat_england(units: nil, **position)
    started = Game.start!(host: host_account, power: "england")
    started.game.current_phase.update_columns(position: rules_position(units: units, **position)) if units
    visit "/games/#{started.game.public_id}/seat-link?token=#{started.seat_token}"
    "/games/#{started.game.public_id}/phases/1/orders"
  end

  def on_first_screen = expect(page).to(have_css("h1", exact_text: "What should it do?"))

  # The wait on a fresh step (docs/behavior/orders.md, "Order pickers") is long over by the time a player reads it.
  def shoot(name)
    sleep 0.5
    media.screenshot(name)
  end

  it "films the first screens" do
    with_viewport(390, 844) do
      orders = seat_england(units: [ [ :england, :army, :lon ], [ :england, :fleet, :nth ], [ :england, :fleet, :mao ], [ :france, :fleet, :eng ] ])
      visit "#{orders}/lon"
      on_first_screen
      shoot("first-screen-army-by-convoy")

      visit "#{orders}/mao"
      on_first_screen
      shoot("first-screen-two-coasts")

      click_on "Spain (SPA), north coast"
      expect(page).to have_css(".unit-row__order", text: "Move to Spain (SPA), north coast")
      visit "#{orders}/mao"
      expect(page).to have_button("No order (holds)")
      shoot("first-screen-saved-order")

      orders = seat_england(phase: "retreat", units: [ [ :france, :army, :yor ] ], dislodged: [ [ :england, :army, :yor, :nwy ] ])
      visit "#{orders}/yor"
      on_first_screen
      shoot("first-screen-retreat")
    end
  end

  it "films two moves of two taps each" do
    with_viewport(390, 844) do
      orders = seat_england
      visit orders
      expect(page).to have_css(".unit-row", count: 3)
      media.frame("two-taps")

      { "Fleet in London" => "English Channel (ENG)", "Fleet in Edinburgh" => "Norwegian Sea (NWG)" }.each do |unit, place|
        find(".unit-row__unit", text: unit).click
        on_first_screen
        media.frame("two-taps")
        click_on place
        expect(page).to have_css(".unit-row__order", text: "Move to #{place}")
        media.frame("two-taps")
      end
      media.finish("two-taps")
    end
  end
end
