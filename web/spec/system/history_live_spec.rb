require "rails_helper"
require_relative "../support/rules_helpers"

# Spec 050 AC-4.11 and AC-8.2: the host declares a draw in one browser and every phone is told in its own, without a tap or a reload. The test cable
# adapter delivers inside this process, so this exercises Turbo and the pages, not Solid Cable's own delivery (as spec 047's live spec does).
RSpec.describe "Declaring a draw on every phone", type: :system do
  include RulesHelpers

  def connected(count) = expect(page).to have_css("turbo-cable-stream-source[connected]", count: count, visible: :all, wait: 5)
  def listening = expect(page).to have_css("turbo-cable-stream-source[connected]", minimum: 1, visible: :all, wait: 5)

  let(:sentence) { "Game over: the table agreed a draw." }
  let(:started) { Game.start!(power: "germany") }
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

  def host_declares
    Capybara.using_session(:declarer) do
      with_viewport(360) do
        visit "/games/#{id}/host-link?token=#{started.host_token}"
        click_on "Declare a draw after Spring 1901 · Movement"
        expect(page).to have_css("h1", text: "Declare a draw")
        click_button "Declare a draw"
        expect(page).to have_css(".banner--info", text: "The game ended in a draw.")
      end
    end
  end

  it "moves a seat page, an order screen of the removed phase and the host's own seat page to a page that says the game is over (AC-4.11)" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}/phases/2/orders"
      expect(page).to have_css("h1")
      connected(1)
      Capybara.using_session(:england) do
        with_viewport(360) do
          visit "/games/#{id}/seat-link?token=#{england.last}"
          visit "/games/#{id}"
          listening
          expect(page).not_to have_css("[data-game-over]")
          Capybara.using_session(:host) do
            with_viewport(360) do
              visit "/games/#{id}/seat-link?token=#{started.seat_token}" # the host's own seat, then the host link, as the host's own phone holds both
              visit "/games/#{id}/host-link?token=#{started.host_token}"
              visit "/games/#{id}"
              expect(page).to have_current_path("/games/#{id}")
              listening
              expect(page).not_to have_css("[data-game-over]")

              host_declares

              expect(page).to have_css("[data-game-over]", text: sentence, wait: 5) # the host's own seat page
              expect(page).to have_current_path("/games/#{id}")
            end
          end
          expect(page).to have_css("[data-game-over]", text: sentence, wait: 5) # a seat page
        end
      end
      expect(page).to have_css("[data-game-over]", text: sentence, wait: 5) # the order screen of the removed phase
    end
  end

  it "takes a seat's phone from its results to the game-over page without a reload (AC-8.2)" do
    with_viewport(360) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      listening
      expect(page).to have_css("section[data-results]")
      evaluate_script("window.__stayed = true")

      host_declares

      expect(page).to have_css("[data-game-over]", text: sentence, wait: 5)
      expect(evaluate_script("window.__stayed")).to be(true) # one document throughout: Turbo morphed the page, nothing reloaded it
      expect(page).to have_current_path("/games/#{id}")
    end
  end
end
