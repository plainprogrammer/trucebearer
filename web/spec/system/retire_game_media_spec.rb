require "rails_helper"
require_relative "../support/rules_helpers"
require_relative "../support/cable_streams"

# Pull request media: the host retires a game on their own phone, and a seat's phone says so by itself. Tagged media: true, so it runs
# only with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: retiring a game", type: :system, media: true do
  include RulesHelpers
  include CableStreams

  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:england) { game.take_seat!("england") }

  before do
    england.first.save_orders!(game.open_phase, { "lon" => json_of(move(:england, :lon, :nth)) }, submit: true)
    game.open_phase.reveal!
  end

  it "captures the host's confirmation, the host page and a seat page of the retired game" do
    with_viewport(360, 720) do
      visit "/games/#{id}/seat-link?token=#{england.last}"
      visit "/games/#{id}"
      expect(page).to have_css("#turn a.button", text: "Enter orders")
      connected(2)
      mark_document
      media.frame("retire-a-game")
    end

    using_session(:host) do
      with_viewport(360, 720) do
        sign_in_as_host(started)
        visit "/games/#{id}/host"
        open_section("change-game")
        find("a", text: "Retire this game").execute_script("this.scrollIntoView({ block: 'center' })")
        media.screenshot("host-page-with-retire")
        media.frame("retire-a-game")

        click_on "Retire this game"
        expect(page).to have_css("h1", text: "Retire this game")
        media.screenshot("host-confirms")
        media.frame("retire-a-game")

        click_button "Retire the game"
        expect(page).to have_css("[data-retired]")
        media.screenshot("host-page-retired")
        media.frame("retire-a-game")
      end
    end

    with_viewport(360, 720) do
      expect(page).to have_css("[data-retired]", wait: 5)
      expect(same_document?).to be(true) # no reload: the page heard it
      media.screenshot("seat-page-retired")
      media.frame("retire-a-game")
    end

    media.finish("retire-a-game")
  end
end
