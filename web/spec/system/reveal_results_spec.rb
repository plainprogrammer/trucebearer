require "rails_helper"
require_relative "../support/results_fixtures"

# Two real browsers at 360 pixels. The test cable adapter delivers inside this process, so a message sent by the
# revealing session's request reaches the other sessions' open pages. It exercises Turbo and the pages, not Solid Cable's own delivery.
RSpec.describe "Revealing results to every phone", type: :system do
  include ResultsFixtures

  def screenshot(name)
    dir = ENV["SCREENSHOTS"]
    page.save_screenshot(File.join(dir, "#{name}.png")) if dir
  end

  # Waits for every stream source this page has to be subscribed: Turbo sets [connected] once the socket confirms.
  def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)

  def measure(label) # as live_status_spec does: nothing scrolls sideways, no control under 44 by 44
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways at 360"
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, input:not([type=hidden]))")).filter((el) => {
        const r = el.getBoundingClientRect(); return r.width < 43.5 || r.height < 43.5;
      }).map((el) => el.className || el.tagName)
    JS
    expect(small).to be_empty, "#{label}: controls under 44 by 44: #{small.join(', ')}"
  end

  def font_px(selector) = evaluate_script("parseFloat(getComputedStyle(document.querySelector('#{selector}')).fontSize)")

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }
  let!(:france) { game.take_seat!("france") }

  before { england.first.save_orders!(game.current_phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true) }

  # The host's own phone, a session with no stream to wait on, reveals through the real confirmation page.
  def host_reveals
    Capybara.using_session(:revealer) do
      with_viewport(360) do
        sign_in_as_host(started)
        click_on "Reveal orders"
        click_button "Reveal orders"
        expect(page).to have_css(".banner--info", text: "was revealed")
      end
    end
  end

  it "moves a second phone, an order screen, a picker step and the host's other tab when the host reveals" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{england.last}"
      visit "/games/#{id}/phases/1/orders"
      connected(1) # the order screen holds the results source only
      Capybara.using_session(:host_tab) do
        with_viewport(360) do
          sign_in_as_host(started)
          visit "/games/#{id}/host"
          connected(3) # status, results and host flags
          Capybara.using_session(:picker) do
            with_viewport(360) do
              visit "/games/#{id}/seat-link?token=#{england.last}"
              visit "/games/#{id}/phases/1/orders/lon"
              connected(1)
              Capybara.using_session(:france) do
                with_viewport(360) do
                  visit "/games/#{id}/seat-link?token=#{france.last}"
                  visit "/games/#{id}"
                  connected(2) # the status source and the results source
                  expect(page).not_to have_css("section[data-results]")
                  host_reveals

                  expect(page).to have_css("details#other-powers", wait: 5)
                  open_section("other-powers")
                  expect(page).to have_css("section[data-results] .result-row", text: "Move to North Sea (NTH)")
                  expect(page).to have_css(".phase-header", text: /fall 1901/i) # the header shows the new phase
                  expect(page).to have_css("#turn h2", text: "Your turn to order")
                  expect(font_px(".result-group")).to be <= 16.5
                  measure("France's seat page after the reveal")
                  screenshot("01-seat-page-after-reveal")
                end
              end
              expect(page).to have_current_path("/games/#{id}/phases/1/results", wait: 5) # the picker step's refresh met the 303
            end
          end
          expect(page).to have_css("section[data-results] .result-group--reading", wait: 5) # the host's other tab shows the reading view
          expect(font_px(".result-group--reading")).to be >= 19
          measure("the host's other tab after the reveal")
        end
      end
      expect(page).to have_current_path("/games/#{id}/phases/1/results", wait: 5) # the order screen's refresh met the 303
      expect(page).to have_css("section[data-results] .result-row", text: "Move to North Sea (NTH)")
      measure("England's results page")
      screenshot("02-results-page")
    end
  end

  it "still measures the refusal page a stale write meets, at 360 pixels" do
    allow_any_instance_of(Game).to receive(:broadcast_results_refresh) # so the open order screen stays put and its stale write is sent
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}/phases/1/orders"
      connected(1) # subscribed before the reveal: a subscription that landed after it would be sent a catch-up refresh
      Phase.find_by(game: game, number: 1).reveal!
      click_on "Submit orders"
      expect(page).to have_css(".banner--danger", text: "The host has already revealed this phase")
      measure("the refusal page")
    end
  end

  it "keeps the revealing browser's banner and shows the host the reading view" do
    with_viewport(360) do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      connected(3)
      click_on "Reveal orders"
      click_button "Reveal orders"
      expect(page).to have_css(".banner--info", text: "was revealed")
      sleep 2 # a real wait: a refresh, had one reached this page, would have landed within it
      expect(page).to have_css(".banner--info", text: "was revealed")
      expect(page).to have_current_path("/games/#{id}/host")
      expect(page).to have_css("section[data-results] .result-group--reading")
      expect(font_px(".result-group--reading")).to be >= 19
      measure("the host page after the reveal")
      screenshot("03-host-page-after-reveal")
    end
  end

  it "lands at the top of the seat page after a submit from an order screen that morphs on refresh" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}/phases/1/orders"
      click_on "Submit orders"
      expect(page).to have_css("h1", text: "You hold France")
      expect(page).to have_css("#turn a.button", text: "Change orders")
      expect(page).to have_no_css(".banner")
      expect(evaluate_script("document.getElementById('turn').getBoundingClientRect().top >= 0")).to be(true)
    end
  end

  it "writes 360-pixel screenshots of a reveal with a mix of outcomes and a dislodged row, only when SCREENSHOTS is set" do
    other = Game.start!(host: make_account(email: unique_email), power: "england") # its own host: the browser signs in as that account
    hold = ->(power, at) { { "format" => 1, "type" => "hold", "power" => power, "at" => at } }
    mover = ->(power, at, to) { { "format" => 1, "type" => "move", "power" => power, "at" => at, "destination" => { "province" => to, "coast" => nil } } }
    revealed_phase_with(other.game, dislodged: [ %w[england fleet lon] ], outcomes: [
      [ mover.call("england", "edi", "nth"), :succeeded, true, false ], [ mover.call("england", "lvp", "yor"), :bounced, true, false ],
      [ hold.call("england", "lon"), :held, true, true ], [ mover.call("france", "par", "bur"), :succeeded, true, false ],
      [ hold.call("france", "bre"), :held, false, false ] ])
    with_viewport(360) do
      sign_in_as_host(other)
      visit "/games/#{other.game.public_id}/host"
      expect(page).to have_css("[data-dislodged]", count: 1)
      measure("the host reading view")
      screenshot("04-host-reading-view-mix")
      visit "/games/#{other.game.public_id}/seat-link?token=#{other.seat_token}" # the host's own seat
      visit "/games/#{other.game.public_id}"
      expect(page).to have_css(".outcome-tag--dislodged")
      expect(page).to have_no_css(".practice-note")
      measure("the seat page with a mix of outcomes")
      screenshot("05-seat-page-mix")
      visit "/games/#{other.game.public_id}/phases/1/results"
      measure("a results page with a dislodged row")
      screenshot("06-results-page-mix")
    end
  end
end

# In a browser: a retreat phase played on a phone, from the picker to the next phase. The host's own phone is a
# second session, as in the examples above, and the engine adjudicates for real, so nothing here is made up in the results.
RSpec.describe "Playing a retreat phase on a phone", type: :system do
  include ResultsFixtures

  def measure(label) # nothing scrolls sideways, no control under 44 by 44, as the examples above
    widths = evaluate_script("({ scroll: document.documentElement.scrollWidth, client: document.documentElement.clientWidth })")
    expect(widths["scroll"]).to be <= widths["client"], "#{label} scrolls sideways"
    small = evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(":is(main, .app-actions) :is(a:not(p a), button, input:not([type=hidden]))")).filter((el) => {
        const r = el.getBoundingClientRect(); return r.width < 43.5 || r.height < 43.5;
      }).map((el) => el.className || el.tagName)
    JS
    expect(small).to be_empty, "#{label}: controls under 44 by 44: #{small.join(', ')}"
  end

  it "retreats a dislodged army, reveals, shows the retreat in the results and opens the next phase" do
    started = Game.start!(host: host_account, power: "england")
    game = started.game
    id = game.public_id
    game.open_phase.update_columns(position: rules_position(units: [ %i[germany army vie] ], dislodged: [ %i[austria army vie boh] ],
                                                            ownership: { vie: :germany }, phase: "retreat"))
    austria = game.take_seat!("austria").last

    with_viewport(390) do
      visit "/games/#{id}/seat-link?token=#{austria}"
      visit "/games/#{id}"
      expect(page).to have_css(".phase-header__title", text: /spring 1901 · retreat/i)
      click_link "Enter orders"
      expect(page).to have_css(".unit-row__order", text: "disbands")
      measure("the retreat order screen")

      click_link "Army in Vienna"
      click_link "Retreat"
      expect(page).to have_css("h1", text: "Retreat where?")
      measure("the retreat destinations")
      click_button "Galicia"
      expect(page).to have_css("h1", text: "Your orders")
      expect(page).to have_css(".unit-row__order", text: "Retreat to Galicia (GAL)")
      click_button "Submit orders"
      expect(page).to have_css("#turn a.button", text: "Change orders")
      measure("the seat page after submitting a retreat")
    end

    Capybara.using_session(:host) do
      with_viewport(390) do
        sign_in_as_host(started)
        click_on "Reveal orders"
        click_button "Reveal orders"
        expect(page).to have_css(".banner--info", text: "Spring 1901 · Retreat was revealed. It is now Fall 1901 · Movement.")
      end
    end

    with_viewport(390) do
      visit "/games/#{id}/phases/1/results"
      expect(page).to have_css("section[data-results] .result-row__order", text: "Retreat to Galicia (GAL)")
      expect(page).to have_css("section[data-results] .outcome-tag", text: "Succeeded")
      measure("the retreat results page")

      visit "/games/#{id}"
      expect(page).to have_css(".phase-header__title", text: /fall 1901 · movement/i)
      expect(page).to have_link("Enter orders")
    end
    expect(game.reload.open_phase.number).to eq(2)
  end
end
