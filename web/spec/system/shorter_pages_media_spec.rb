require "rails_helper"
require "support/rules_helpers"
require "support/whole_game"
require_relative "../support/cable_streams"

# Pull request media for the shorter seat and host pages: the pages whole, closed and opened, and a section that stays open
# through a reveal. Captured only with MEDIA=1.
RSpec.describe "Pull request media: shorter seat and host pages", type: :system, media: true do
  include WholeGame
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: WholeGame::HOST) }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let(:tokens) { { WholeGame::HOST => started.seat_token } }

  before do
    WholeGame::POWERS.each { |power| tokens[power] ||= game.take_seat!(power).last }
    game.close_joining!
  end

  # Saves the step's orders through each seat (every unit with no line holds) and reveals.
  def reveal(step)
    phase = game.open_phase
    position = phase.position
    WholeGame::POWERS.each do |power|
      next if Duties.for(position, power).idle?

      entries = step[:orders].fetch(power, []).to_h do |line|
        hash = resolve_order(position, power, line)
        [ hash["at"] || hash.dig("unit", "location", "province") || hash.dig("location", "province"), hash.to_json ]
      end
      if position.phase == :movement
        position.units.select { |unit| unit.power.to_s == power }.each do |unit|
          entries[unit.location.province.to_s] ||= RulesEngine.legal_orders(position, unit).map(&:to_h).find { |hash| hash["type"] == "hold" }.to_json
        end
      end
      game.seats.find_by(power: power).save_orders!(phase, entries, submit: true)
    end
    phase.reveal!
  end

  def metrics(height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: height, deviceScaleFactor: 1, mobile: false)
  end

  # The whole page in one picture.
  def whole(name)
    metrics([ evaluate_script("document.documentElement.scrollHeight"), 844 ].max)
    media.screenshot(name)
    metrics(844)
  end

  def as_seat(power)
    using_session(power) do
      with_viewport(390, 844) do
        visit "/games/#{id}/seat-link?token=#{tokens.fetch(power)}"
        visit "/games/#{id}"
        expect(page).to have_css("h1", text: "You hold")
        yield
      end
    end
  end

  def as_host
    using_session(:host) do
      with_viewport(390, 844) do
        sign_in_browser(host_account)
        visit "/games/#{id}/seat-link?token=#{started.seat_token}"
        visit "/games/#{id}/host"
        expect(page).to have_css("h1", text: "Your game")
        yield
      end
    end
  end

  it "captures a movement turn" do
    reveal(WholeGame::DRAW_GAME[0])

    as_seat("france") do
      whole("seat-closed")
      open_section("other-powers")
      whole("seat-other-powers")
      visit "/games/#{id}/phases/1/results"
      expect(page).to have_css("h1", text: "Results")
      whole("seat-results-own-first")
    end

    as_host do
      whole("host-folded")
      open_section("results-austria")
      whole("host-one-power-open")
      open_section("seats")
      open_section("change-game")
      whole("host-controls-open")
    end
  end

  it "captures a retreat turn, where a unit was dislodged" do
    reveal(WholeGame::DRAW_GAME[0])
    reveal(WholeGame::DRAW_GAME[1])

    as_seat("turkey") { whole("retreat-seat-dislodged") }
    as_host { whole("retreat-host") }
  end

  it "captures a section staying open through a reveal" do
    reveal(WholeGame::DRAW_GAME[0])

    as_seat("france") do
      server_holds(id, "Results", "SeatStatus")
      confirmed
      scroll = -> { execute_script("document.querySelector('[data-results]').scrollIntoView()") }
      scroll.()
      media.frame("stays-open")
      open_section("other-powers")
      scroll.()
      2.times { media.frame("stays-open") }

      reveal(WholeGame::DRAW_GAME[1])
      expect(page).to have_css("#results-heading", text: "Fall 1901")
      expect(page).to have_css("details#other-powers[open]")
      scroll.()
      3.times { media.frame("stays-open") }
    end
    media.finish("stays-open")
  end
end
