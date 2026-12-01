require "rails_helper"

# Issue #49: the pull request's media. France checks the board and flags it, the host sees the banner and fixes the board, and France's page
# says the host changed it. Tagged media: true, so it runs only with MEDIA=1 (bin/pr-media); a normal run and CI skip it.
RSpec.describe "Pull request media: board drift", type: :system, media: true do
  let(:started) { Game.start!(power: "germany") }
  let(:game) { started.game }
  let(:id) { game.public_id }
  let!(:france) { game.take_seat!("france") }

  it "captures the list and form, the flag, the host's banner, the fix and what the seat reads after it" do
    with_viewport(360, 720) do
      visit "/games/#{id}/seat-link?token=#{france.last}"
      visit "/games/#{id}"
      find("section.board-check").scroll_to(:top)
      media.screenshot("seat-board-check")
      media.frame("flag-and-fix")

      find_field("What looks wrong? (optional)").fill_in(with: "My fleet is in Gascony, not Brest")
      media.frame("flag-and-fix")
      click_button "This doesn't match the table"
      expect(page).to have_css(".banner--info", text: "You told the host at")
      media.screenshot("seat-flag-open")
      media.frame("flag-and-fix")
    end

    using_session(:host) do
      with_viewport(360, 720) do
        visit "/games/#{id}/host-link?token=#{started.host_token}"
        visit "/games/#{id}/host"
        expect(page).to have_css(".drift-flag .banner--warning", text: "France says the board doesn't match the table")
        media.screenshot("host-banner")
        media.frame("flag-and-fix")

        within(".drift-flag") { click_on "Edit the board" }
        click_on "Add a unit"
        select "France", from: "Power"
        select "Gascony (GAS)", from: "Province"
        media.frame("flag-and-fix")
        click_button "Add unit"
        expect(page).to have_css(".banner--info", text: "Saved.")
        media.frame("flag-and-fix")
      end
    end

    with_viewport(360, 720) do
      visit "/games/#{id}"
      expect(page).to have_css(".banner--info", text: "The host changed the board at")
      media.screenshot("seat-after-fix")
      media.frame("flag-and-fix")
    end

    media.finish("flag-and-fix")
  end
end
