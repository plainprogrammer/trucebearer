require "rails_helper"
require_relative "../support/rules_helpers"

# Every screen of a phase, at phone width and at 768 pixels, has no sideways scroll
# and no tappable control under 44 by 44 CSS pixels, and one round is driven through a real browser. Geometry is read in the
# page, as in screens_layout_spec.rb.
RSpec.describe "Screens of the phase lifecycle", type: :system do
  include RulesHelpers

  def tappable = "a:not(p a), button, input:not([type=hidden]), select"

  def tolerance = 0.5

  def measure_screen(label, width)
    expect(evaluate_script("window.innerWidth")).to eq(width)
    expect(page).to have_css("h1")

    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at #{width}"

    controls = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(#{tappable})")).map((el) => {
        const r = el.getBoundingClientRect();
        return { name: el.className || el.tagName, width: r.width, height: r.height };
      })
    JS
    too_small = controls.select { |c| c["width"] < 44 - tolerance || c["height"] < 44 - tolerance }
    expect(too_small).to be_empty, "#{label} under 44 by 44 at #{width}: #{too_small.map { |c| "#{c['name']} #{c['width'].round(1)}x#{c['height'].round(1)}" }.join(', ')}"
  end

  [ 360, 768 ].each do |width|
    it "has no sideways scroll and no small tap target on any screen at #{width} pixels wide, through a whole round" do
      started = Game.start!(host: host_account, power: "england")
      game = started.game
      id = game.public_id
      france, = game.take_seat!("france")
      france.save_orders!(game.current_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })

      with_viewport(width) do
        sign_in_as_host(started)
        visit "/games/#{id}/seat-link?token=#{started.seat_token}"

        visit "/games/#{id}"
        expect(page).to have_css(".phase-header__title", text: /spring 1901 · movement/i) # the stylesheet draws capitals
        expect(page).to have_css("#turn p", text: "0 of 3 ordered.")
        measure_screen("the seat page", width)

        click_link "Enter orders"
        expect(page).to have_css("h1", text: "Your orders") # the seat page now has unit rows of its own, so wait for the orders page first
        expect(page).to have_css(".unit-row", count: 3)
        measure_screen("the orders page", width)

        # The submit bar lives in the sticky action area, inside the viewport.
        sticky = evaluate_script(<<~JS)
          (() => {
            const area = document.querySelector(".app-actions");
            return { position: getComputedStyle(area).position, bottom: area.getBoundingClientRect().bottom, height: window.innerHeight,
                     buttons: Array.from(area.querySelectorAll("button")).map((b) => b.textContent.replace(/\\s+/g, " ").trim()) };
          })()
        JS
        expect(sticky["position"]).to eq("sticky")
        expect(sticky["bottom"]).to be <= sticky["height"] + tolerance
        expect(sticky["buttons"]).to eq([ "Submit orders 0 of 3 ordered" ])

        click_link "Fleet in London"
        click_link "Move"
        click_button "North Sea"
        expect(page).to have_css(".unit-row__order", text: "Move to North Sea (NTH)")
        click_button "Submit orders"
        expect(page).to have_css("#turn a.button", text: "Change orders")
        measure_screen("the seat page after submitting", width)

        click_link "Change orders"
        expect(page).to have_css(".save-status__rest", text: "Submitted · 1 of 3 ordered. If you change an order, submit again.")
        measure_screen("the orders page after submitting", width)

        visit "/games/#{id}/host"
        expect(page).to have_css(".phase-header__title", text: /spring 1901 · movement/i) # the stylesheet draws capitals
        expect(page).to have_link("Reveal orders")
        measure_screen("the host page", width)

        click_link "Reveal orders"
        expect(page).to have_css(".confirm")
        expect(page).to have_text(/their unordered units will hold/i)
        measure_screen("the reveal confirmation page", width)

        click_button "Reveal orders"
        expect(page).to have_css(".banner--info", text: "was revealed. It is now Fall 1901 · Movement.")
        measure_screen("the host page after the reveal", width)

        visit "/games/#{id}/phases/1/orders" # a read of a revealed phase's orders lands on its results
        expect(page).to have_current_path("/games/#{id}/phases/1/results")
        expect(page).to have_css("h1", text: "Results")
        expect(page).to have_css("section[data-results] .result-row")
        measure_screen("the results page", width)

        # A reveal the gem refuses leaves the phase open and says so.
        allow(RulesEngine).to receive(:adjudicate).and_raise(RulesEngine::InvalidInput, "refused")
        visit "/games/#{id}/host/phases/2/reveal"
        click_button "Reveal orders"
        expect(page).to have_css(".banner--danger", text: "Nothing was changed. The phase is still open.")
        measure_screen("the reveal-failed page", width)
        expect(game.reload.current_phase.number).to eq(2)
      end
    end
  end
end

# The retreat and adjustment screens at the widths of the smallest phones. Each fixture is a game whose open phase is a
# retreat or an adjustment phase, set the way the other system specs set a position.
RSpec.describe "Retreat and adjustment screens at phone width", type: :system do
  include RulesHelpers

  def tappable = "a:not(p a), button, input:not([type=hidden]), select"

  def tolerance = 0.5

  def measure_screen(label, width)
    expect(evaluate_script("window.innerWidth")).to eq(width)
    expect(page).to have_css("h1")

    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at #{width}"

    controls = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(#{tappable})")).map((el) => {
        const r = el.getBoundingClientRect();
        return { name: el.className || el.tagName, width: r.width, height: r.height };
      })
    JS
    expect(controls).not_to be_empty, "#{label} has nothing to tap"
    too_small = controls.select { |c| c["width"] < 44 - tolerance || c["height"] < 44 - tolerance }
    expect(too_small).to be_empty, "#{label} under 44 by 44 at #{width}: #{too_small.map { |c| "#{c['name']} #{c['width'].round(1)}x#{c['height'].round(1)}" }.join(', ')}"
  end

  # The sticky action area sits inside the viewport and holds the page's buttons, in words.
  def action_area
    evaluate_script(<<~JS)
      (() => {
        const area = document.querySelector(".app-actions");
        return { position: getComputedStyle(area).position, bottom: area.getBoundingClientRect().bottom, height: window.innerHeight,
                 submit_bar: !!area.querySelector(".submit-bar"),
                 buttons: Array.from(area.querySelectorAll("a, button")).map((b) => b.textContent.replace(/\s+/g, " ").trim()) };
      })()
    JS
  end

  def expect_sticky(label, buttons)
    area = action_area
    expect(area["position"]).to eq("sticky"), label
    expect(area["bottom"]).to be <= area["height"] + tolerance, label
    expect(area["buttons"]).to eq(buttons), label
    area
  end

  # A game whose open phase holds the given position, and a seat for the power under test.
  def game_in(power, **position)
    started = Game.start!(host: host_account, power: "england")
    started.game.open_phase.update_columns(position: rules_position(**position))
    token = power == "england" ? started.seat_token : started.game.take_seat!(power).last
    visit "/games/#{started.game.public_id}/seat-link?token=#{token}"
    started.game.public_id
  end

  [ 320, 390 ].each do |width|
    it "lays out a retreat order screen and its picker steps at #{width} pixels wide" do
      with_viewport(width) do
        id = game_in("austria", units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ], season: "spring", phase: "retreat")

        visit "/games/#{id}/phases/1/orders"
        expect(page).to have_css(".unit-row", count: 1)
        expect(page).to have_css(".unit-row__order", text: "disbands")
        measure_screen("the retreat order screen", width)
        expect_sticky("the retreat order screen", [ "Submit orders 0 of 1 ordered", "Back to your seat" ])
        expect(action_area["submit_bar"]).to be(true)

        click_link "Army in Vienna"
        expect(page).to have_css("h1", text: "What should it do?")
        measure_screen("the retreat action step", width)
        expect_sticky("the retreat action step", [ "Back" ])

        click_link "Retreat"
        expect(page).to have_css("h1", text: "Retreat where?")
        expect(page).to have_css(".list__row", text: "Galicia")
        measure_screen("the retreat destination step", width)
        expect_sticky("the retreat destination step", [ "Back" ])
      end
    end

    it "lays out an adjustment order screen with its count, and the build picker, at #{width} pixels wide" do
      with_viewport(width) do
        id = game_in("russia", units: [ %i[russia army mos] ], ownership: { mos: :russia, stp: :russia, war: :russia, sev: :russia },
                               season: "fall", year: 1901, phase: "adjustment")

        visit "/games/#{id}/phases/1/orders"
        expect(page).to have_css(".adjust-count .adjust-count__kind", text: "Build 3")
        expect(page).to have_css(".unit-row", count: 3)
        measure_screen("the adjustment order screen", width)
        expect_sticky("the adjustment order screen", [ "Submit orders 0 of 3 ordered", "Back to your seat" ])
        expect(action_area["submit_bar"]).to be(true)

        sizes = evaluate_script(<<~JS)
          Array.from(document.querySelectorAll(".adjust-count, .adjust-count__kind, .adjust-count__chosen")).map((el) => parseFloat(getComputedStyle(el).fontSize))
        JS
        expect(sizes.size).to eq(3)
        expect(sizes).to all(be >= 16)

        click_link "Build in St Petersburg"
        expect(page).to have_css("h1", text: "What to build?")
        expect(page).to have_css(".picker__unit", text: "Build in St Petersburg (STP)")
        measure_screen("the build picker", width)
        expect_sticky("the build picker", [ "Back" ])
      end
    end

    it "lays out the page of a seat with nothing to order, in a retreat and an adjustment phase, at #{width} pixels wide" do
      with_viewport(width) do
        id = game_in("england", units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ], season: "spring", phase: "retreat")
        visit "/games/#{id}/phases/1/orders"
        expect(page).to have_text("None of your units was dislodged.")
        expect(page).to have_no_css(".unit-row")
        measure_screen("the retreat nothing-to-order page", width)
        expect_sticky("the retreat nothing-to-order page", [ "Back to your seat" ])
        expect(action_area["submit_bar"]).to be(false)
      end

      with_viewport(width) do
        id = game_in("england", units: [ %i[england fleet lon] ], ownership: { lon: :england }, season: "fall", phase: "adjustment")
        visit "/games/#{id}/phases/1/orders"
        expect(page).to have_no_css(".unit-row")
        expect(page).to have_no_css(".adjust-count")
        measure_screen("the adjustment nothing-to-order page", width)
        expect_sticky("the adjustment nothing-to-order page", [ "Back to your seat" ])
      end
    end
  end
end
