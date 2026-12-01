require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 026 Story 9: the step-in screens at 360 pixels, with no sideways scroll, controls of at least 44 by 44, and the way back in view.
RSpec.describe "The step-in screens", type: :system do
  include RulesHelpers

  def screenshot(name)
    dir = ENV["SCREENSHOTS"]
    page.save_screenshot(File.join(dir, "#{name}.png")) if dir
  end

  def measure(label, width = 360)
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at #{width}"
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, input:not([type=hidden]))")).filter((el) => {
        const r = el.getBoundingClientRect(); return r.width < 43.5 || r.height < 43.5;
      }).map((el) => el.className || el.tagName)
    JS
    expect(small).to be_empty, "#{label}: controls under 44 by 44: #{small.join(', ')}"
  end

  it "walks the host into France's seat and out again, and shows France its notice (AC-9.1, AC-9.2)" do
    started = Game.start!(power: "germany")
    game = started.game
    id = game.public_id
    france, france_token = game.take_seat!("france")
    france.save_orders!(game.current_phase, { "par" => json_of(rules_order(:hold, :france, :par)) })

    with_viewport(360) do
      visit "/games/#{id}/host-link?token=#{started.host_token}"
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"
      visit "/games/#{id}/host"
      expect(page).to have_css("[data-step-in-entry] li", count: 6) # every power but the host's own; five of them nobody holds (spec 048 D7)
      expect(page).to have_css("[data-step-in-entry] .text-muted", text: "nobody holds it", count: 5)
      measure("the host page")
      execute_script("document.querySelector('[data-step-in-entry]').scrollIntoView({ block: 'center' })")
      screenshot("01-host-step-in-list")

      find("[data-step-in-entry] a[href$='/seats/france/phases/1/step-in']").click
      expect(page).to have_css("h1", text: "Step into France's seat")
      expect(page).to have_css(".confirm .button--danger", text: "Step into France")
      measure("the confirmation")
      screenshot("02-confirmation")

      click_on "Step into France"
      expect(page).to have_css("h1", text: "France's orders")
      expect(page).to have_css(".banner--warning", text: "Acting as France")
      expect(page).to have_css(".unit-row", count: 3)
      measure("the stepped-in order screen")
      leave = evaluate_script("(() => { const r = document.querySelector('form[action$=\"/step-in\"] button').getBoundingClientRect(); return { bottom: r.bottom, height: window.innerHeight }; })()")
      expect(leave["bottom"]).to be <= leave["height"], "Leave is below the first screen"
      screenshot("03-stepped-in-orders")

      visit "/games/#{id}"
      expect(page).to have_css("h1", text: "You hold Germany")
      expect(page).to have_css(".banner--warning", text: "Still stepped into France's seat.")
      measure("the host's own seat page while stepped in")
      screenshot("04-still-stepped-in")

      click_on "Leave France's seat"
      expect(page).to have_css("h1", text: "You hold Germany")
      expect(page).to have_no_css(".banner--warning")
    end

    Capybara.using_session("france") do
      with_viewport(360) do
        visit "/games/#{id}/seat-link?token=#{france_token}"
        expect(page).to have_css("h1", text: "You hold France")
        expect(page).to have_css(".banner--warning", text: /The host entered your orders at \d{1,2}:\d{2} (AM|PM) [A-Z]+/)
        measure("France's seat page with the notice")
        screenshot("05-owner-notice")
      end
    end
  end

  it "shows the history page with a step-in, a reissue, board changes and a reveal at 360 pixels, and no History on the host page (AC-9.1, spec 026 AC-11.8, spec 050 AC-1.7)" do
    started = Game.start!(power: "germany")
    game = started.game
    id = game.public_id
    france, = game.take_seat!("france")
    StepIn.record!(phase: game.current_phase, seat: france)
    game.reissue_seat!(france)
    # Two long board-change rows, to see that a row wraps and does not push the page sideways.
    game.edit_position!(1, { "action" => "unit_added", "power" => "france", "type" => "fleet", "province" => "spa", "coast" => "nc" })
    game.edit_position!(1, { "action" => "unit_moved", "from" => "spa", "to" => "spa", "to_coast" => "sc" })
    game.current_phase.reveal!

    with_viewport(360) do
      visit "/games/#{id}/host-link?token=#{started.host_token}"
      visit "/games/#{id}/host"
      expect(page).to have_css("h1", text: "Your game")
      expect(page).not_to have_css("[data-seat-history]")
      click_on "Game history"
      expect(page).to have_css("[data-history] h1", text: "Game history")
      expect(page).to have_css("[data-history] li", count: 5)
      expect(page).to have_css("[data-history]", text: "The host reissued")
      expect(page).to have_css("[data-history]", text: "The host stepped in for")
      expect(page).to have_css("[data-history]", text: "The host changed the board: France's fleet moved from SPA (north coast) to SPA (south coast)")
      expect(page).to have_css("[data-timeline] a", text: /revealed/)
      measure("the history page")
      execute_script("document.querySelector('[data-event-log]').scrollIntoView({ block: 'center' })")
      screenshot("06-seat-history")
    end
  end
end
