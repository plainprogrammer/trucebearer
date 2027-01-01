require "rails_helper"
require_relative "../support/results_fixtures"

# The host reopens in one browser and every phone is told in its own, without a reload. The test cable adapter
# delivers inside this process, so this exercises Turbo and the pages, not Solid Cable's own delivery.
RSpec.describe "Reopening a phase on every phone", type: :system do
  include ResultsFixtures
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }
  let!(:france) { game.take_seat!("france") }
  let(:phase1) { game.phases.find_by(number: 1) }

  before do
    england.first.save_orders!(phase1, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    france.first.save_orders!(phase1, { "par" => json_of(rules_order(:hold, :france, :par)) }, submit: true)
    phase1.reveal! # phase 2 is open, phase 1 revealed
  end

  def host_reopens
    Capybara.using_session(:reopener) do
      with_viewport(360) do
        sign_in_as_host(started)
        open_section("change-game")
        click_on "Reopen Spring 1901 · Movement"
        expect(page).to have_css("h1", text: "Reopen Spring 1901 · Movement")
        click_button "Reopen Spring 1901 · Movement"
        expect(page).to have_css(".banner--info", text: "Spring 1901 · Movement is open again. Fall 1901 · Movement was removed.")
      end
    end
  end

  it "moves a seat page, an order screen of the next phase and a picker step to the seat page with the notice" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{england.last}"
      visit "/games/#{id}/phases/2/orders"
      connected(1)
      Capybara.using_session(:picker) do
        with_viewport(360) do
          visit "/games/#{id}/seat-link?token=#{england.last}"
          visit "/games/#{id}/phases/2/orders/edi"
          connected(1)
          Capybara.using_session(:france) do
            with_viewport(360) do
              visit "/games/#{id}/seat-link?token=#{france.last}"
              visit "/games/#{id}"
              connected(2)
              expect(page).to have_css("section[data-results]")

              host_reopens

              expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement", wait: 5)
              expect(page).not_to have_css("section[data-results]")
              expect(page).to have_css(".phase-header", text: /spring 1901/i)
            end
          end
          expect(page).to have_current_path("/games/#{id}", wait: 5) # the picker step of the removed phase
          expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement")
        end
      end
      expect(page).to have_current_path("/games/#{id}", wait: 5) # the order screen of the removed phase
      expect(page).to have_css(".banner--warning", text: "The host reopened Spring 1901 · Movement")
    end
  end

  it "takes a phone from the results to the notice and back to the results with the change marked, without a reload" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      connected(2)
      open_section("other-powers")
      expect(page).to have_css("section[data-results] .result-row", text: "Move to North Sea (NTH)")

      host_reopens
      expect(page).to have_css(".banner--warning", text: "The host reopened", wait: 5)
      expect(page).not_to have_css("section[data-results]")

      england.first.save_orders!(phase1.reload, { "lon" => json_of(rules_order(:hold, :england, :lon)) }, submit: true)
      phase1.reload.reveal!

      expect(page).to have_css("section[data-results] .changed-marker", text: "1 result changed", wait: 5)
      open_section("other-powers") # a new section: the one opened before left the page with the reopening
      expect(page).to have_css(".result-row .changed-marker", text: "Changed", count: 1)
      expect(page).not_to have_css(".banner--warning", text: "The host reopened")
    end
  end

  # Turbo restores a snapshot on Back without asking the server. Every hop after the first load is a link, because a full load
  # would empty Turbo's cache. A restored page of an over game would also be caught up by its results stream, so this example
  # passes without the no-cache tag too: the request specs in back_after_reopening_spec.rb are what pin the tag.
  it "fetches every page it goes Back to after the phase that ended the game is reopened" do
    centers = RulesEngine.supply_centers.first(RulesEngine.victory_centers).map(&:to_sym)
    reveal_position!(game, units: [], orders: [], season: "fall", phase: "retreat", ownership: centers.to_h { |center| [ center, :germany ] })

    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{started.seat_token}"
      expect(page).to have_css("[data-game-over]")
      mark_document
      click_link "Game history"
      expect(page).to have_css("[data-timeline] > li", count: 2)
      first("[data-timeline] a").click # the newest phase: the one that ended the game
      expect(page).to have_css("h1", text: "Results")
      expect(page).to have_css("[data-game-over]")
      click_link "Your seat"
      expect(page).to have_css("h1", text: "You hold Germany")
      expect(page).to have_css("[data-game-over]")

      game.reload.reopen_latest!(2)

      # Each step waits for something only the reopened game's page has, before it says what is gone.
      page.go_back # the results page of a phase that is open again, which sends the seat to its own page
      expect(page).to have_css(".banner--warning", text: "The host reopened")
      expect(page).to have_current_path("/games/#{id}")
      expect(page).to have_no_css("[data-game-over]")

      page.go_back # the history, which no longer lists that phase
      expect(page).to have_css("[data-timeline] > li", count: 1)
      expect(page).to have_no_css("[data-game-over], .sc-table")

      page.go_back # the seat page as it was first drawn
      expect(page).to have_css("#seat-status")
      expect(page).to have_css(".banner--warning", text: "The host reopened")
      expect(page).to have_no_css("[data-game-over]")
      expect(same_document?).to be(true)
    end
  end
end
