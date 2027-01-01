require "rails_helper"
require_relative "../support/rules_helpers"

# Issue #47: the pull request's media. The host takes back a reveal, a player's phone says so, a player corrects an order, the host reveals
# again and the change is marked. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: reopening a phase", type: :system, media: true do
  include RulesHelpers

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }
  let!(:france) { game.take_seat!("france") }
  let(:phase1) { game.phases.find_by(number: 1) }

  before do
    england.first.save_orders!(phase1, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    france.first.save_orders!(phase1, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    phase1.reveal!
  end

  it "captures the reopening, the notice on a phone, the second reveal and the changed marker" do
    with_viewport(360, 720) do
      sign_in_as_host(started)
      visit "/games/#{id}/host"
      media.screenshot("host-page")
      media.frame("reopen-and-correct")

      open_section("change-game")
      click_on "Reopen Spring 1901 · Movement"
      expect(page).to have_css("h1", text: "Reopen Spring 1901 · Movement")
      media.screenshot("confirmation")
      media.frame("reopen-and-correct")

      click_button "Reopen Spring 1901 · Movement"
      expect(page).to have_css(".banner--info", text: "is open again")
      media.frame("reopen-and-correct")
    end

    using_session(:france) do
      with_viewport(360, 720) do
        visit "/games/#{id}/seat-link?token=#{france.last}"
        visit "/games/#{id}"
        expect(page).to have_css(".banner--warning", text: "The host reopened")
        media.screenshot("seat-notice")
        media.frame("reopen-and-correct")
      end
    end

    england.first.save_orders!(phase1.reload, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)

    with_viewport(360, 720) do
      visit "/games/#{id}/host"
      click_on "Reveal orders"
      click_button "Reveal orders"
      expect(page).to have_css(".banner--info", text: "was revealed")
      media.frame("reopen-and-correct")
    end

    using_session(:france) do
      with_viewport(360, 720) do
        visit "/games/#{id}"
        expect(page).to have_css("section[data-results] .changed-marker", text: "1 result changed")
        media.screenshot("results-changed")
        media.frame("reopen-and-correct")
      end
    end

    media.finish("reopen-and-correct")
  end
end
