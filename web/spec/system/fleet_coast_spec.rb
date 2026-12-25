require "rails_helper"
require_relative "../support/rules_helpers"

# A coast makes the unit line longer. St Petersburg's is the longest there is, and it must still show in full on a narrow phone.
RSpec.describe "A fleet's coast at phone width", type: :system do
  include RulesHelpers

  def unit_words = "Fleet in St Petersburg (STP), south coast"

  # The page's sideways overflow, and for each box how far its content or its right edge passes it, and whether it would cut
  # the content off. A list hides its overflow, so the page's own scroll width can't tell that a row is too wide.
  def expect_nothing_cut_off(label, selectors)
    result = evaluate_script(<<~JS)
      (() => ({
        page: document.documentElement.scrollWidth - document.documentElement.clientWidth,
        boxes: #{selectors.to_json}.flatMap((selector) => {
          const found = Array.from(document.querySelectorAll(selector));
          if (!found.length) return [ { selector, missing: true } ];
          return found.map((el) => ({
            selector, over: el.scrollWidth - el.clientWidth,
            past: el.getBoundingClientRect().right - document.documentElement.clientWidth,
            overflow: getComputedStyle(el).overflowX, ellipsis: getComputedStyle(el).textOverflow
          }));
        })
      }))()
    JS
    expect(result["page"]).to be <= 0, "#{label} scrolls sideways"
    expect(result["boxes"]).to all(satisfy { |box|
      !box["missing"] && box["over"] <= 0 && box["past"] <= 0.5 && box["overflow"] == "visible" && box["ellipsis"] == "clip"
    }), "#{label}: #{result['boxes']}"
  end

  it "fits the longest unit line at 360 pixels" do
    started = Game.start!(host: host_account, power: "russia")
    game = started.game
    game.current_phase.update_columns(position: rules_position(units: [ [ :russia, :fleet, :stp, :sc ], [ :russia, :fleet, :bot ] ]))
    support = rules_order(:support_move, :russia, :stp, from: "bot", to: "lvn")
    game.seats.find_by(power: "russia").save_orders!(game.current_phase, { "stp" => json_of(support) })
    visit "/games/#{game.public_id}/seat-link?token=#{started.seat_token}"

    with_viewport(360) do
      visit "/games/#{game.public_id}/phases/1/orders"
      expect(page).to have_css(".unit-row__unit", exact_text: unit_words)
      expect(page).to have_css(".unit-row__order", exact_text: "Support Gulf of Bothnia (BOT) to Livonia (LVN)")
      expect_nothing_cut_off("the order list", [ ".unit-row", ".unit-row__unit" ])

      click_on unit_words
      expect(page).to have_css("h1", text: "What should it do?")
      expect(page).to have_css(".picker__unit", text: unit_words)
      expect_nothing_cut_off("the picker", [ ".picker__unit" ])
    end
  end
end
