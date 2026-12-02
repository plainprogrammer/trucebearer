require "rails_helper"

# Issue #171: the pull request's media. The host opens the reveal screen with two flags open, dismisses them one by one without leaving
# it, and reveals. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: the reveal screen's flag warning", type: :system, media: true do
  let(:started) { Game.start!(host: host_account, power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }
  let!(:england) { game.take_seat!("england") }

  it "captures the warning with one flag and with two, and the dismiss and reveal loop" do
    with_viewport(360, 720) do
      sign_in_as_host(started)
      game.flag_board!(france.first, 1, "My fleet is in Gascony, not Brest")
      visit "/games/#{id}/host/phases/1/reveal"
      expect(page).to have_css(".drift-flag", count: 1)
      media.screenshot("reveal-one-flag")

      game.flag_board!(england.first, 1, nil)
      visit "/games/#{id}/host/phases/1/reveal"
      expect(page).to have_css(".drift-flag", count: 2)
      media.screenshot("reveal-two-flags")
      media.frame("reveal-flag-dismiss")

      within(first(".drift-flag")) { click_button "Dismiss" }
      expect(page).to have_css(".banner--info", text: "Dismissed England's flag")
      media.frame("reveal-flag-dismiss")

      within(".drift-flag") { click_button "Dismiss" }
      expect(page).to have_no_css(".drift-flag")
      media.frame("reveal-flag-dismiss")

      click_button "Reveal orders"
      expect(page).to have_css(".banner--info", text: "was revealed")
      media.frame("reveal-flag-dismiss")
    end

    media.finish("reveal-flag-dismiss")
  end
end
