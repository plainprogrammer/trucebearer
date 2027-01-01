require "rails_helper"
require_relative "../support/results_fixtures"

# A coast makes a line longer. St Petersburg's are the longest there are, and each must still show in full on a narrow phone.
RSpec.describe "A fleet's coast at phone width", type: :system do
  include ResultsFixtures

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

  def russian_fleet = "Fleet in St Petersburg (STP), south coast"

  it "fits the support of a coast fleet: the order line, the picker's choice and its trail" do
    started = Game.start!(host: host_account, power: "england")
    game = started.game
    game.current_phase.update_columns(position: rules_position(units: [ [ :england, :fleet, :bal ], [ :russia, :fleet, :stp, :sc ] ]))
    support = rules_order(:support_move, :england, :bal, from: "stp", to: "bot")
    game.seats.find_by(power: "england").save_orders!(game.current_phase, { "bal" => json_of(support) })
    visit "/games/#{game.public_id}/seat-link?token=#{started.seat_token}"

    with_viewport(360) do
      visit "/games/#{game.public_id}/phases/1/orders"
      expect(page).to have_css(".unit-row__order", exact_text: "Support St Petersburg (STP), south coast, to Gulf of Bothnia (BOT)")
      expect_nothing_cut_off("the order list", [ ".unit-row", ".unit-row__unit", ".unit-row__order" ])

      click_on "Fleet in Baltic Sea"
      expect(page).to have_css("h1", text: "What should it do?") # the order row behind it says "Support" too
      click_on "Support", exact: true
      expect(page).to have_css(".picker__choice", exact_text: russian_fleet)
      expect_nothing_cut_off("the supported units", [ ".list__row", ".picker__choice" ])

      click_on russian_fleet
      expect(page).to have_css(".picker__trail", exact_text: "Support → #{russian_fleet}")
      expect_nothing_cut_off("the trail", [ ".picker__trail" ])
    end
  end

  # Russia's fleet moves from the Gulf of Bothnia to St Petersburg with support, and England's fleet there has nowhere to go:
  # Finland and Livonia are held and the Gulf is where the attack came from.
  it "fits the host's banner and the nowhere-to-retreat line" do
    started = Game.start!(host: host_account, power: "england")
    game = started.game
    reveal_position!(game, units: [ %i[russia fleet bot], %i[russia army lvn], %i[russia army fin], %i[england fleet stp sc] ],
                           orders: [ [ :move, :russia, :bot, { destination: { "province" => "stp", "coast" => "sc" } } ],
                                     [ :support_move, :russia, :lvn, { from: "bot", to: "stp" } ] ])
    visit "/games/#{game.public_id}/seat-link?token=#{started.seat_token}"
    sign_in_browser(host_account)

    with_viewport(360) do
      visit "/games/#{game.public_id}/host"
      expect(page).to have_css("[data-dislodged]",
                               exact_text: "Warning: England's fleet in St Petersburg (STP), south coast, was dislodged. It retreats or disbands in the next phase.")
      expect_nothing_cut_off("the host page", [ "[data-dislodged]", ".result-row", ".result-row__unit" ])

      visit "/games/#{game.public_id}"
      expect(page).to have_css("main p", exact_text: "Your fleet in St Petersburg (STP), south coast, has nowhere to retreat, so it will be disbanded.")
      expect_nothing_cut_off("the seat page", [ "main p", ".result-row", ".result-row__unit" ])
    end
  end

  it "fits a result row with every tag in the host's reading view" do
    started = Game.start!(host: host_account, power: "england")
    game = started.game
    support = { "format" => 1, "type" => "support_hold", "power" => "england", "at" => "stp", "target" => "bot" }
    longest = { "format" => 1, "type" => "support_move", "power" => "england", "at" => "bal", "from" => "stp", "to" => "bot" }
    phase = revealed_phase_with(game, units: [ %i[england fleet stp sc], %i[england fleet bot], %i[england fleet bal] ], dislodged: [ %w[england fleet stp sc] ],
                                      outcomes: [ [ support, :cut, true, true ], [ longest, :given, true, false ] ])
    before = phase.adjudication.to_h.deep_dup.tap { |hash| hash["outcomes"].first["result"] = "given" }
    phase.reopenings.create!(results: RulesEngine.load_adjudication(before), position: phase.position, revealed_at: phase.revealed_at,
                             discarded: { "phase" => nil, "step_ins" => [], "seat_reissues" => [], "board_changes" => [], "drift_flags" => [] })
    sign_in_browser(host_account)

    with_viewport(360) do
      visit "/games/#{game.public_id}/host/phases/1/results"
      expect(page).to have_css(".result-group--reading .result-row__unit", exact_text: russian_fleet)
      expect(page).to have_css(".result-group--reading .result-row__order", exact_text: "Support St Petersburg (STP), south coast, to Gulf of Bothnia (BOT)")
      expect(page.all(".outcome-tag, .changed-marker").map(&:text)).to include("Dislodged", "Support cut", "Changed")
      expect_nothing_cut_off("the reading row", [ ".result-row", ".result-row__unit", ".result-row__order", ".result-row__tags" ])
    end
  end
end
