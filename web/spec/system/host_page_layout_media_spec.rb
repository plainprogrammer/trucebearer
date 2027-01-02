require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/results_fixtures"

# Pull request media: the host page's step-in rows, the "Game over" line on the host, seat and results pages, and a drawn game's
# history with nothing removed. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media).
RSpec.describe "Pull request media: the host page's layout", type: :system, media: true do
  include RulesHelpers
  include ResultsFixtures

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:id) { started.game.public_id }

  def sit_down_as_host
    sign_in_as_host(started)
    visit "/games/#{id}/seat-link?token=#{started.seat_token}"
  end

  it "captures the step-in rows, some held and some not" do
    %w[england france].each { |power| started.game.take_seat!(power) }
    with_viewport(390, 844) do
      sit_down_as_host
      visit "/games/#{id}/host"
      open_section("step-in")
      execute_script("document.querySelector('details#step-in').scrollIntoView({ block: 'start' })")
      media.screenshot("host-step-in")
    end
  end

  it "captures a drawn game's host, seat and results pages and its history" do
    started.game.open_phase.reveal!
    started.game.declare_draw!(1)
    with_viewport(390, 844) do
      sit_down_as_host
      { "host" => "/games/#{id}/host", "seat" => "/games/#{id}", "results" => "/games/#{id}/phases/1/results" }.each do |name, path|
        visit path
        expect(page).to have_css("[data-game-over]")
        execute_script("document.querySelector('[data-game-over]').scrollIntoView({ block: 'center' })")
        media.screenshot("#{name}-game-over")
      end

      visit "/games/#{id}/history"
      expect(page).to have_css("[data-standing-draw]")
      media.screenshot("host-history-draw")
    end
  end
end
