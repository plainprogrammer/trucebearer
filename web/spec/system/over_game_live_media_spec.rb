require "rails_helper"
require_relative "../support/results_fixtures"
require_relative "../support/cable_streams"

# Issue #360: the pull request's media. A phone is left on a finished game's seat page, the host takes the ending back on their own
# phone, and the first phone says so by itself. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: reopening a finished game", type: :system, media: true do
  include ResultsFixtures
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }

  before do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })
  end

  it "captures a finished game's seat page before and after the host reopens" do
    with_viewport(360, 720) do
      visit "/games/#{id}/seat-link?token=#{england.last}"
      visit "/games/#{id}"
      expect(page).to have_css("[data-game-over]")
      connected(1)
      mark_document
      media.screenshot("left-on-game-over")
      media.frame("reopen-a-finished-game")
    end

    using_session(:host) do
      with_viewport(360, 720) do
        sign_in_as_host(started)
        open_section("change-game")
        click_on "Reopen Fall 1901 · Retreat"
        expect(page).to have_css("h1", text: "Reopen Fall 1901 · Retreat")
        media.screenshot("host-confirms")
        media.frame("reopen-a-finished-game")

        click_button "Reopen Fall 1901 · Retreat"
        expect(page).to have_css(".banner--info", text: "is open again")
        media.frame("reopen-a-finished-game")
      end
    end

    with_viewport(360, 720) do
      expect(page).to have_css(".banner--warning", text: "The host reopened")
      expect(same_document?).to be(true) # no reload: the page heard it
      media.screenshot("same-phone-refreshed")
      media.frame("reopen-a-finished-game")
    end

    media.finish("reopen-a-finished-game")
  end
end
